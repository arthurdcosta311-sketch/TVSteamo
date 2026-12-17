//
//  PlaylistsView.swift
//  TVSteamo
//

import SwiftUI

struct PlaylistsView: View {
    @EnvironmentObject private var store: AppStore

    @State private var showImport = false
    @State private var pendingDelete: Playlist?
    @State private var renaming: Playlist?
    @State private var renameText = ""
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            Group {
                if store.playlists.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(AppBackground())
            .navigationTitle("Playlists")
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
            .sheet(isPresented: $showImport) {
                ImportView()
                    .environmentObject(store)
            }
            .alert("Rename playlist", isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let renaming { store.renamePlaylist(renaming, to: renameText) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .confirmationDialog(
                "Remove \(pendingDelete?.name ?? "this playlist")?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Remove playlist", role: .destructive) {
                    if let pendingDelete { store.deletePlaylist(pendingDelete) }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            }
            .confirmationDialog(
                "Remove every playlist and channel?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Clear everything", role: .destructive) {
                    store.clearAll()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 10) {
                summaryCard

                ForEach(store.playlists) { playlist in
                    playlistRow(playlist)
                }

                Button {
                    showClearConfirm = true
                } label: {
                    Text("Clear all playlists")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.record.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private var summaryCard: some View {
        HStack(spacing: 14) {
            stat(value: "\(store.playlists.count)", label: "Playlists")
            divider
            stat(value: "\(store.channels.count)", label: "Channels")
            divider
            stat(value: "\(store.groups.count)", label: "Groups")
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .card()
        .padding(.bottom, 4)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(width: 1, height: 26)
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func playlistRow(_ playlist: Playlist) -> some View {
        HStack(spacing: 12) {
            Image(systemName: playlist.isRemote ? "antenna.radiowaves.left.and.right" : "doc.text")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.lilac)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.surfaceElevated))

            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(playlist.channelCount) channels · \(playlist.sourceLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Menu {
                if playlist.isRemote {
                    Button {
                        store.refreshPlaylist(playlist)
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
                Button {
                    renaming = playlist
                    renameText = playlist.name
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    pendingDelete = playlist
                } label: {
                    Label("Remove", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.surfaceElevated))
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .card(cornerRadius: 14)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Theme.lilac)
            Text("No playlists")
                .font(.title3.weight(.semibold))
            Text("Add a playlist file, a folder of them, or a link.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            Button("Add playlist") { showImport = true }
                .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                .padding(.top, 14)
            Spacer()
        }
        .padding(.bottom, 60)
    }
}
