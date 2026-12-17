//
//  AppStore.swift
//  TVSteamo
//
//  Owns the library: playlists, channels, favourites and recordings.
//  Everything is persisted as JSON in Application Support.
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppStore: ObservableObject {

    // MARK: - Published state

    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var channels: [Channel] = []
    @Published private(set) var recordings: [Recording] = []
    @Published private(set) var favorites: Set<String> = []

    @Published var isWorking = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    // MARK: - Storage

    private let storeFolder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("TVSteamo", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }()

    private var playlistsURL: URL { storeFolder.appendingPathComponent("playlists.json") }
    private var channelsURL: URL { storeFolder.appendingPathComponent("channels.json") }
    private var recordingsURL: URL { storeFolder.appendingPathComponent("recordings.json") }
    private var favoritesURL: URL { storeFolder.appendingPathComponent("favorites.json") }

    init() {
        load()
        reconcileRecordings()
    }

    // MARK: - Derived data

    var isEmpty: Bool { channels.isEmpty }

    var groups: [String] {
        Array(Set(channels.map(\.group))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func channels(inGroup group: String?) -> [Channel] {
        guard let group else { return channels }
        return channels.filter { $0.group == group }
    }

    func channels(matching query: String, group: String?) -> [Channel] {
        var result = channels(inGroup: group)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return result }
        result = result.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.group.localizedCaseInsensitiveContains(trimmed)
        }
        return result
    }

    var favoriteChannels: [Channel] {
        channels.filter { favorites.contains($0.favoriteKey) }
    }

    func isFavorite(_ channel: Channel) -> Bool {
        favorites.contains(channel.favoriteKey)
    }

    func toggleFavorite(_ channel: Channel) {
        if favorites.contains(channel.favoriteKey) {
            favorites.remove(channel.favoriteKey)
        } else {
            favorites.insert(channel.favoriteKey)
        }
        saveFavorites()
    }

    func playlist(withID id: UUID) -> Playlist? {
        playlists.first { $0.id == id }
    }

    // MARK: - Import

    /// Imports one or more picked files, or a folder of playlists.
    func importPicked(urls: [URL]) {
        guard !urls.isEmpty else { return }
        isWorking = true
        errorMessage = nil

        Task {
            var imported: [Playlist] = []
            var failures: [String] = []
            var collected: [(text: String, source: String, fallbackName: String)] = []

            // Read the files off the main thread first; large folders are slow to parse.
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }

                var isDirectory: ObjCBool = false
                FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)

                if isDirectory.boolValue {
                    let files = M3UParser.playlistFiles(in: url)
                    if files.isEmpty {
                        failures.append("\(url.lastPathComponent) has no .m3u files")
                    }
                    for file in files {
                        do {
                            collected.append(try readPlaylist(at: file))
                        } catch {
                            failures.append("\(file.lastPathComponent): \(error.localizedDescription)")
                        }
                    }
                } else {
                    do {
                        collected.append(try readPlaylist(at: url))
                    } catch {
                        failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                    }
                }
            }

            for entry in collected {
                do {
                    let playlist = try store(
                        text: entry.text,
                        source: entry.source,
                        fallbackName: entry.fallbackName
                    )
                    imported.append(playlist)
                } catch {
                    failures.append("\(entry.source): \(error.localizedDescription)")
                }
            }

            finishImport(imported: imported, failures: failures)
        }
    }

    /// Imports a playlist from a remote address.
    func importRemote(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased().hasPrefix("http") == true else {
            errorMessage = "That does not look like a valid playlist link."
            return
        }
        isWorking = true
        errorMessage = nil

        Task {
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 30
                request.setValue("VLC/3.0.20 LibVLC/3.0.20", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw ImportError.badResponse(http.statusCode)
                }
                guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    throw M3UParserError.unreadable
                }
                let playlist = try store(
                    text: text,
                    source: url.absoluteString,
                    fallbackName: url.deletingPathExtension().lastPathComponent
                )
                finishImport(imported: [playlist], failures: [])
            } catch {
                isWorking = false
                errorMessage = "Could not load that playlist: \(error.localizedDescription)"
            }
        }
    }

    private func readPlaylist(at url: URL) throws -> (text: String, source: String, fallbackName: String) {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw M3UParserError.unreadable
        }
        return (text, url.lastPathComponent, url.deletingPathExtension().lastPathComponent)
    }

    /// Parses and merges a playlist into the library. Re-importing the same
    /// source replaces its channels but keeps its identity, so favourites stick.
    private func store(text: String, source: String, fallbackName: String) throws -> Playlist {
        let existing = playlists.first { $0.source == source }
        let id = existing?.id ?? UUID()
        let provisionalName = existing?.name ?? fallbackName

        let parsed = try M3UParser.parse(
            text,
            playlistID: id,
            playlistName: provisionalName,
            fallbackName: fallbackName
        )

        let finalName = parsed.name.isEmpty ? fallbackName : parsed.name
        let playlist = Playlist(
            id: id,
            name: finalName,
            source: source,
            channelCount: parsed.channels.count,
            addedAt: existing?.addedAt ?? Date(),
            epgURL: parsed.epgURL
        )

        // Stamp the resolved name onto the channels.
        let stamped = parsed.channels.map { channel -> Channel in
            var copy = channel
            copy.playlistName = finalName
            return copy
        }

        if let existing {
            channels.removeAll { $0.playlistID == existing.id }
            if let index = playlists.firstIndex(where: { $0.id == existing.id }) {
                playlists[index] = playlist
            }
        } else {
            playlists.append(playlist)
        }
        channels.append(contentsOf: stamped)
        saveLibrary()
        return playlist
    }

    private func finishImport(imported: [Playlist], failures: [String]) {
        isWorking = false
        let totalChannels = imported.reduce(0) { $0 + $1.channelCount }
        if imported.isEmpty {
            errorMessage = failures.first ?? "Nothing was imported."
            return
        }
        var message = imported.count == 1
            ? "Added \(imported[0].name) with \(totalChannels) channels"
            : "Added \(imported.count) playlists with \(totalChannels) channels"
        if !failures.isEmpty {
            message += " · \(failures.count) skipped"
        }
        statusMessage = message
        if !failures.isEmpty {
            errorMessage = failures.prefix(3).joined(separator: "\n")
        }
    }

    // MARK: - Playlist management

    func deletePlaylist(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        channels.removeAll { $0.playlistID == playlist.id }
        saveLibrary()
    }

    func renamePlaylist(_ playlist: Playlist, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        playlists[index].name = trimmed
        for channelIndex in channels.indices where channels[channelIndex].playlistID == playlist.id {
            channels[channelIndex].playlistName = trimmed
        }
        saveLibrary()
    }

    func refreshPlaylist(_ playlist: Playlist) {
        guard playlist.isRemote else { return }
        importRemote(playlist.source)
    }

    func clearAll() {
        playlists = []
        channels = []
        favorites = []
        saveLibrary()
        saveFavorites()
    }

    // MARK: - Recordings

    func addRecording(_ recording: Recording) {
        recordings.insert(recording, at: 0)
        saveRecordings()
    }

    func deleteRecording(_ recording: Recording) {
        try? FileManager.default.removeItem(at: recording.url)
        recordings.removeAll { $0.id == recording.id }
        saveRecordings()
    }

    /// Drops entries whose file vanished and adopts files that were added outside the app.
    private func reconcileRecordings() {
        let manager = FileManager.default
        var kept: [Recording] = []
        for recording in recordings where manager.fileExists(atPath: recording.url.path) {
            kept.append(recording)
        }

        let known = Set(kept.map(\.fileName))
        if let files = try? manager.contentsOfDirectory(
            at: RecordingPaths.folder,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for file in files where !known.contains(file.lastPathComponent) {
                let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                kept.append(
                    Recording(
                        title: file.deletingPathExtension().lastPathComponent,
                        fileName: file.lastPathComponent,
                        createdAt: values?.contentModificationDate ?? Date(),
                        duration: 0,
                        sizeBytes: Int64(values?.fileSize ?? 0)
                    )
                )
            }
        }

        recordings = kept.sorted { $0.createdAt > $1.createdAt }
        saveRecordings()
    }

    // MARK: - Persistence

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: playlistsURL),
           let decoded = try? decoder.decode([Playlist].self, from: data) {
            playlists = decoded
        }
        if let data = try? Data(contentsOf: channelsURL),
           let decoded = try? decoder.decode([Channel].self, from: data) {
            channels = decoded
        }
        if let data = try? Data(contentsOf: recordingsURL),
           let decoded = try? decoder.decode([Recording].self, from: data) {
            recordings = decoded
        }
        if let data = try? Data(contentsOf: favoritesURL),
           let decoded = try? decoder.decode([String].self, from: data) {
            favorites = Set(decoded)
        }
    }

    private func saveLibrary() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(playlists) {
            try? data.write(to: playlistsURL, options: .atomic)
        }
        if let data = try? encoder.encode(channels) {
            try? data.write(to: channelsURL, options: .atomic)
        }
    }

    private func saveRecordings() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(recordings) {
            try? data.write(to: recordingsURL, options: .atomic)
        }
    }

    private func saveFavorites() {
        if let data = try? JSONEncoder().encode(Array(favorites)) {
            try? data.write(to: favoritesURL, options: .atomic)
        }
    }
}

enum ImportError: LocalizedError {
    case badResponse(Int)

    var errorDescription: String? {
        switch self {
        case .badResponse(let code):
            return "The server answered with status \(code)."
        }
    }
}

extension UTType {
    static var m3u: UTType {
        UTType(filenameExtension: "m3u") ?? .plainText
    }
    static var m3u8: UTType {
        UTType(filenameExtension: "m3u8") ?? .plainText
    }
}
