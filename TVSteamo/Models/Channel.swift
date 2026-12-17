//
//  Channel.swift
//  TVSteamo
//

import Foundation

/// A single live channel parsed from an M3U playlist.
struct Channel: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var streamURL: String
    var logoURL: String?
    var group: String
    var tvgID: String?
    var playlistID: UUID
    var playlistName: String

    /// Stable across re-imports of the same playlist, so favourites survive an update.
    var favoriteKey: String {
        "\(playlistID.uuidString)|\(name)|\(streamURL)"
    }

    var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(1)).uppercased()
    }

    var isPlayable: Bool {
        URL(string: streamURL.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
    }
}
