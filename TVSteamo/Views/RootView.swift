//
//  RootView.swift
//  TVSteamo
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var engine = PlayerEngine()
    @State private var selectedTab: Tab = .channels
    @State private var showPlayer = false

    enum Tab: Hashable {
        case channels, favorites, recordings, playlists
    }

    var body: some View {
        ZStack {
            AppBackground()

            TabView(selection: $selectedTab) {
                ChannelsView(onPlay: play)
                    .tabItem { Label("Channels", systemImage: "tv") }
                    .tag(Tab.channels)

                FavoritesView(onPlay: play)
                    .tabItem { Label("Favorites", systemImage: "star") }
                    .tag(Tab.favorites)

                RecordingsView()
                    .tabItem { Label("Recordings", systemImage: "record.circle") }
                    .tag(Tab.recordings)

                PlaylistsView()
                    .tabItem { Label("Playlists", systemImage: "list.bullet.rectangle") }
                    .tag(Tab.playlists)
            }
            .tint(Theme.violet)
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showPlayer) {
            PlayerView(engine: engine)
                .environmentObject(store)
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .overlay(alignment: .top) {
            if let message = store.statusMessage {
                StatusToast(message: message) {
                    store.statusMessage = nil
                }
                .padding(.top, 8)
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task {
                    try? await Task.sleep(nanoseconds: 3_200_000_000)
                    store.statusMessage = nil
                }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.statusMessage)
    }

    private func play(_ channel: Channel) {
        engine.load(channel)
        showPlayer = true
    }
}

struct StatusToast: View {
    let message: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.live)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.lilac.opacity(0.20), lineWidth: 1)
        )
    }
}
