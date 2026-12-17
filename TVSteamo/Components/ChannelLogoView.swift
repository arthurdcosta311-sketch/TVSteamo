//
//  ChannelLogoView.swift
//  TVSteamo
//
//  Channel artwork with a graceful initial-letter fallback.
//

import SwiftUI

struct ChannelLogoView: View {
    let channel: Channel
    var size: CGFloat = 52
    var cornerRadius: CGFloat = 14

    var body: some View {
        Group {
            if let logoURL = channel.logoURL,
               let url = URL(string: logoURL),
               !logoURL.isEmpty {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(size * 0.12)
                    default:
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var fallback: some View {
        Text(channel.initial)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.lilac)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
