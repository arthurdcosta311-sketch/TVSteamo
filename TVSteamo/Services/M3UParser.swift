//
//  M3UParser.swift
//  TVSteamo
//
//  Parses playlists. Handles plain M3U, extended M3U (#EXTM3U / #EXTINF),
//  and the `url|Name` lines some Xtream exports use.
//

import Foundation

struct ParsedPlaylist {
    var name: String
    var channels: [Channel]
    var epgURL: String?
}

enum M3UParserError: LocalizedError {
    case unreadable
    case noChannels

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "That file could not be read as text."
        case .noChannels:
            return "No channels were found. The file needs stream links, one per line."
        }
    }
}

enum M3UParser {

    /// Parses playlist text into channels.
    /// - Parameters:
    ///   - text: The raw file or response text.
    ///   - playlistID: Identifier stamped on every channel.
    ///   - playlistName: Display name stamped on every channel.
    ///   - fallbackName: Used when the playlist has no #PLAYLIST directive.
    static func parse(
        _ text: String,
        playlistID: UUID,
        playlistName: String,
        fallbackName: String
    ) throws -> ParsedPlaylist {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var channels: [Channel] = []
        var seen = Set<String>()

        var pendingName: String?
        var pendingLogo: String?
        var pendingGroup: String?
        var pendingTVGID: String?
        var declaredName: String?
        var epgURL: String?

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            let upper = line.uppercased()

            if upper.hasPrefix("#EXTM3U") {
                // #EXTM3U url-tvg="..." / x-tvg-url="..." carries the EPG address.
                if let epg = attribute(in: line, keys: ["url-tvg", "x-tvg-url", "tvg-url"]) {
                    epgURL = epg
                }
                continue
            }

            if upper.hasPrefix("#PLAYLIST:") {
                let value = String(line.dropFirst("#PLAYLIST:".count))
                    .trimmingCharacters(in: .whitespaces)
                if !value.isEmpty { declaredName = value }
                continue
            }

            if upper.hasPrefix("#EXTINF") {
                let body = String(line.dropFirst("#EXTINF".count))
                // The display title follows the first comma that is not inside
                // a quoted attribute value, e.g. tvg-logo="http://h/a,b.png".
                let title = titleAfterAttributes(in: body)
                pendingName = title.isEmpty ? nil : title
                pendingLogo = attribute(in: line, keys: ["tvg-logo", "logo"])
                pendingGroup = attribute(in: line, keys: ["group-title", "group"])
                pendingTVGID = attribute(in: line, keys: ["tvg-id", "tvg-name"])
                continue
            }

            // Skip any other directive or comment.
            if upper.hasPrefix("#") { continue }

            // A stream line. It may be "url|Name" or just "url".
            var streamURL = line
            var inlineName: String?
            if let pipeIndex = line.firstIndex(of: "|") {
                let left = String(line[line.startIndex..<pipeIndex]).trimmingCharacters(in: .whitespaces)
                let right = String(line[line.index(after: pipeIndex)...]).trimmingCharacters(in: .whitespaces)
                if left.lowercased().hasPrefix("http") || left.lowercased().hasPrefix("rtmp") || left.lowercased().hasPrefix("rtsp") {
                    streamURL = left
                    inlineName = right.isEmpty ? nil : right
                }
            }

            guard streamURL.lowercased().hasPrefix("http")
                    || streamURL.lowercased().hasPrefix("rtmp")
                    || streamURL.lowercased().hasPrefix("rtsp")
                    || streamURL.lowercased().hasPrefix("udp")
                    || streamURL.lowercased().hasPrefix("mms") else {
                pendingName = nil
                pendingLogo = nil
                pendingGroup = nil
                pendingTVGID = nil
                continue
            }

            let name = (pendingName ?? inlineName ?? channelNameFromURL(streamURL))
                .trimmingCharacters(in: .whitespaces)
            let finalName = name.isEmpty ? "Unnamed channel" : name

            let logo = pendingLogo
            let group = (pendingGroup?.isEmpty == false) ? pendingGroup! : "Ungrouped"
            let tvgID = pendingTVGID

            pendingName = nil
            pendingLogo = nil
            pendingGroup = nil
            pendingTVGID = nil

            let key = "\(finalName.lowercased())|\(streamURL)"
            if seen.contains(key) { continue }
            seen.insert(key)

            channels.append(
                Channel(
                    name: finalName,
                    streamURL: streamURL,
                    logoURL: logo,
                    group: group,
                    tvgID: tvgID,
                    playlistID: playlistID,
                    playlistName: playlistName
                )
            )
        }

        guard !channels.isEmpty else { throw M3UParserError.noChannels }

        let resolvedName = declaredName ?? fallbackName
        return ParsedPlaylist(name: resolvedName, channels: channels, epgURL: epgURL)
    }

    // MARK: - Helpers

    /// Returns the channel title from an #EXTINF body, skipping commas that
    /// appear inside quoted attribute values.
    private static func titleAfterAttributes(in body: String) -> String {
        var inQuote: Character?
        for index in body.indices {
            let character = body[index]
            if let quote = inQuote {
                if character == quote { inQuote = nil }
            } else if character == "\"" || character == "'" {
                inQuote = character
            } else if character == "," {
                return String(body[body.index(after: index)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    /// Reads `key="value"` or `key='value'` out of an #EXTINF line.
    private static func attribute(in line: String, keys: [String]) -> String? {
        for key in keys {
            // Match key="value"
            let patterns = ["\(key)=\"", "\(key)='"]
            for pattern in patterns {
                if let range = line.range(of: pattern, options: .caseInsensitive) {
                    let rest = line[range.upperBound...]
                    let closing: Character = pattern.hasSuffix("\"") ? "\"" : "'"
                    if let end = rest.firstIndex(of: closing) {
                        let value = String(rest[rest.startIndex..<end])
                            .trimmingCharacters(in: .whitespaces)
                        if !value.isEmpty { return value }
                    }
                }
            }
        }
        return nil
    }

    static func channelNameFromURL(_ urlString: String) -> String {
        guard let url = URL(string: urlString) else { return "" }
        let last = url.lastPathComponent
        let base = (last as NSString).deletingPathExtension
        return base.isEmpty ? (url.host ?? "") : base
    }

    /// Recursively finds every .m3u/.m3u8 file in a folder the user imported.
    static func playlistFiles(in folder: URL) -> [URL] {
        var results: [URL] = []
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard let enumerator = manager.enumerator(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        // Sorted so that sub-folder order is stable between imports.
        var all: [URL] = []
        for case let url as URL in enumerator {
            all.append(url)
        }
        all.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }

        for url in all {
            let ext = url.pathExtension.lowercased()
            if ext == "m3u" || ext == "m3u8" {
                results.append(url)
            }
        }
        return results
    }
}
