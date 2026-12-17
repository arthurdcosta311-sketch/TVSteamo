//
//  RecordingPaths.swift
//  TVSteamo
//

import Foundation

/// Where recordings live on disk.
enum RecordingPaths {
    static var folder: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = documents.appendingPathComponent("Recordings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    static func newRecordingURL(title: String) throws -> URL {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let safeTitle = sanitize(title)
        let name = "\(safeTitle) \(stamp.string(from: Date())).mp4"
        let url = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        return url
    }

    static func sanitize(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.map { character -> Character in
            if character.isLetter || character.isNumber || character == " " || character == "-" || character == "_" {
                return character
            }
            return "-"
        }
        var result = String(cleaned)
        while result.contains("--") {
            result = result.replacingOccurrences(of: "--", with: "-")
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: " -"))
        if result.isEmpty { return "Recording" }
        return String(result.prefix(48))
    }
}
