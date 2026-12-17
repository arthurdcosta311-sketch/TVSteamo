//
//  ChannelRow.swift
//  TVSteamo
//

import SwiftUI

struct ChannelRow: View {
    let channel: Channel
    let isFavorite: Bool
    var showsPlaylist = true

    var body: some View {
        HStack(spacing: 12) {
            ChannelLogoView(channel: channel, size: 46, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 3) {
                Text(channel.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(channel.group)
                        .lineLimit(1)
                    if showsPlaylist {
                        Text("·")
                        Text(channel.playlistName)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if isFavorite {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.lilac)
            }

            Image(systemName: "play.fill")
                .font(.caption2)
                .foregroundStyle(Theme.lilac)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.surfaceElevated))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }
}
