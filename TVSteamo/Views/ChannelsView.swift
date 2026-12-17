//
//  ChannelsView.swift
//  TVSteamo
//

import SwiftUI

struct ChannelsView: View {
    let onPlay: (Channel) -> Void

    @EnvironmentObject private var store: AppStore
    @State private var searchText = ""
    @State private var selectedGroup: String?
    @State private var showImport = false

    private var visibleChannels: [Channel] {
        store.channels(matching: searchText, group: selectedGroup)
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.channels.isEmpty {
                    EmptyLibraryView(onImport: { showImport = true })
                } else {
                    channelList
                }
            }
            .background(AppBackground())
            .navigationTitle("TVSteamo")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImport = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline)
                    }
                    .tint(Theme.violet)
                }
            }
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search channels"
            )
            .sheet(isPresented: $showImport) {
                ImportView()
                    .environmentObject(store)
            }
        }
    }

    private var channelList: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !store.groups.isEmpty {
                    groupPicker
                }

                LazyVStack(spacing: 8) {
                    ForEach(visibleChannels) { channel in
                        Button {
                            onPlay(channel)
                        } label: {
                            ChannelRow(
                                channel: channel,
                                isFavorite: store.isFavorite(channel),
                                showsPlaylist: true
                            )
                            .card(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                store.toggleFavorite(channel)
                            } label: {
                                Label(
                                    store.isFavorite(channel) ? "Remove Favorite" : "Add Favorite",
                                    systemImage: store.isFavorite(channel) ? "star.slash" : "star"
                                )
                            }
                            if let url = URL(string: channel.streamURL) {
                                ShareLink(item: url) {
                                    Label("Copy stream link", systemImage: "link")
                                }
                            }
                        }
                    }
                }

                if visibleChannels.isEmpty {
                    Text("No channels match “\(searchText)”.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private var groupPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                GroupChip(title: "All", count: store.channels.count, isSelected: selectedGroup == nil) {
                    selectedGroup = nil
                }
                ForEach(store.groups, id: \.self) { group in
                    GroupChip(
                        title: group,
                        count: store.channels(inGroup: group).count,
                        isSelected: selectedGroup == group
                    ) {
                        selectedGroup = (selectedGroup == group) ? nil : group
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

struct GroupChip: View {
    let title: String
    let count: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Text("\(count)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isSelected ? .white.opacity(0.75) : .secondary)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(isSelected ? Theme.purple : Theme.surfaceElevated)
            )
            .overlay(
                Capsule().strokeBorder(Theme.separator, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct EmptyLibraryView: View {
    let onImport: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(systemName: "tv.badge.wifi")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Theme.lilac)
                .padding(.bottom, 22)

            Text("No channels yet")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)

            Text("Import an M3U playlist, a whole folder of them, or paste a link to start watching.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.top, 8)

            Button("Add playlist", action: onImport)
                .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                .padding(.top, 26)

            Spacer()
        }
        .padding(.bottom, 60)
    }
}
