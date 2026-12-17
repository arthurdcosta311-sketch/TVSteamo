//
//  Playlist.swift
//  TVSteamo
//

import Foundation

/// An imported M3U playlist. `source` identifies where it came from so that
/// re-importing the same file or link updates it instead of duplicating it.
struct Playlist: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var source: String
    var channelCount: Int
    var addedAt: Date = Date()
    var epgURL: String?

    var isRemote: Bool {
        source.lowercased().hasPrefix("http")
    }

    var sourceLabel: String {
        if isRemote, let host = URL(string: source)?.host {
            return host
        }
        return source
    }
}
