//
//  Recording.swift
//  TVSteamo
//

import Foundation

/// A finished recording stored in the app's Documents/Recordings folder.
struct Recording: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var fileName: String
    var createdAt: Date = Date()
    var duration: TimeInterval
    var sizeBytes: Int64

    var url: URL {
        RecordingPaths.folder.appendingPathComponent(fileName)
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }

    var formattedDuration: String {
        Recording.formatDuration(duration)
    }

    static func formatDuration(_ interval: TimeInterval) -> String {
        guard interval.isFinite, interval > 0 else { return "0:00" }
        let total = Int(interval.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}
