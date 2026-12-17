//
//  M3UParserTests.swift
//  TVSteamoTests
//

import Foundation
import Testing
@testable import TVSteamo

struct M3UParserTests {

    @Test func parsesExtendedPlaylist() throws {
        let text = """
        #EXTM3U url-tvg="https://example.com/guide.xml"
        #EXTINF:-1 tvg-id="bbc1" tvg-logo="https://example.com/bbc1.png" group-title="News",BBC One
        https://example.com/bbc1.m3u8
        #EXTINF:-1 group-title="Sports",Sky Sports
        https://example.com/sky.m3u8
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Test",
            fallbackName: "Fallback"
        )

        #expect(parsed.channels.count == 2)
        #expect(parsed.epgURL == "https://example.com/guide.xml")
        #expect(parsed.channels[0].name == "BBC One")
        #expect(parsed.channels[0].group == "News")
        #expect(parsed.channels[0].logoURL == "https://example.com/bbc1.png")
        #expect(parsed.channels[0].tvgID == "bbc1")
        #expect(parsed.channels[1].group == "Sports")
    }

    @Test func keepsCommaInsideQuotedAttribute() throws {
        let text = """
        #EXTINF:-1 tvg-logo="https://example.com/a,b.png" group-title="Movies",Film, Four
        https://example.com/film.m3u8
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Test",
            fallbackName: "Fallback"
        )

        #expect(parsed.channels[0].name == "Film, Four")
        #expect(parsed.channels[0].logoURL == "https://example.com/a,b.png")
    }

    @Test func parsesPlainURLList() throws {
        let text = """
        https://example.com/one.m3u8
        https://example.com/two.m3u8
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Plain",
            fallbackName: "Plain"
        )

        #expect(parsed.channels.count == 2)
        #expect(parsed.channels[0].name == "one")
        #expect(parsed.channels[1].name == "two")
        #expect(parsed.channels[0].group == "Ungrouped")
    }

    @Test func parsesPipeStyleLines() throws {
        let text = """
        #EXTM3U
        https://example.com/a.m3u8|Channel A
        https://example.com/b.m3u8|Channel B
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Pipes",
            fallbackName: "Pipes"
        )

        #expect(parsed.channels.count == 2)
        #expect(parsed.channels[0].name == "Channel A")
        #expect(parsed.channels[0].streamURL == "https://example.com/a.m3u8")
    }

    @Test func usesPlaylistDirectiveName() throws {
        let text = """
        #EXTM3U
        #PLAYLIST:My Channels
        #EXTINF:-1,One
        https://example.com/one.m3u8
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Provisional",
            fallbackName: "Fallback"
        )

        #expect(parsed.name == "My Channels")
    }

    @Test func skipsDuplicateStreamsAndJunk() throws {
        let text = """
        #EXTM3U
        # a comment
        #EXTINF:-1,Same
        https://example.com/same.m3u8
        #EXTINF:-1,Same
        https://example.com/same.m3u8
        not-a-url
        """

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "Dupes",
            fallbackName: "Dupes"
        )

        #expect(parsed.channels.count == 1)
    }

    @Test func throwsWhenNothingPlayable() {
        #expect(throws: M3UParserError.self) {
            try M3UParser.parse(
                "#EXTM3U\n#EXTINF:-1,Empty\n",
                playlistID: UUID(),
                playlistName: "Empty",
                fallbackName: "Empty"
            )
        }
    }

    @Test func handlesCRLFLineEndings() throws {
        let text = "#EXTM3U\r\n#EXTINF:-1,Windows\r\nhttps://example.com/w.m3u8\r\n"

        let parsed = try M3UParser.parse(
            text,
            playlistID: UUID(),
            playlistName: "CRLF",
            fallbackName: "CRLF"
        )

        #expect(parsed.channels.count == 1)
        #expect(parsed.channels[0].name == "Windows")
    }
}
