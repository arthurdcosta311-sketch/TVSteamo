//
//  FavoritesView.swift
//  TVSteamo
//

import SwiftUI

struct FavoritesView: View {
    let onPlay: (Channel) -> Void

    @EnvironmentObject private var store: AppStore

    var body: some View {
        NavigationStack {
            Group {
                if store.favoriteChannels.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(store.favoriteChannels) { channel in
                                Button {
                                    onPlay(channel)
                                } label: {
                                    ChannelRow(
                                        channel: channel,
                                        isFavorite: true,
                                        showsPlaylist: true
                                    )
                                    .card(cornerRadius: 14)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        store.toggleFavorite(channel)
                                    } label: {
                                        Label("Remove Favorite", systemImage: "star.slash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .background(AppBackground())
            .navigationTitle("Favorites")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "star")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Theme.lilac)
            Text("No favorites")
                .font(.title3.weight(.semibold))
            Text("Long press any channel in Channels to keep it here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            Spacer()
        }
        .padding(.bottom, 60)
    }
}
