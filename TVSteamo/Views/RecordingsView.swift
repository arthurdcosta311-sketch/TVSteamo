//
//  RecordingsView.swift
//  TVSteamo
//

import AVKit
import SwiftUI

struct RecordingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var playing: Recording?
    @State private var pendingDelete: Recording?

    var body: some View {
        NavigationStack {
            Group {
                if store.recordings.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(AppBackground())
            .navigationTitle("Recordings")
            .navigationBarTitleDisplayMode(.large)
            .fullScreenCover(item: $playing) { recording in
                RecordingPlayerView(url: recording.url)
            }
            .confirmationDialog(
                "Delete this recording?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete { store.deleteRecording(pendingDelete) }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(store.recordings) { recording in
                    Button {
                        playing = recording
                    } label: {
                        recordingRow(recording)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            playing = recording
                        } label: {
                            Label("Play", systemImage: "play.fill")
                        }
                        ShareLink(item: recording.url) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            pendingDelete = recording
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func recordingRow(_ recording: Recording) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surfaceElevated)
                Image(systemName: "record.circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.lilac)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(recording.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(recording.formattedDuration) · \(recording.formattedSize) · \(recording.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Image(systemName: "play.fill")
                .font(.caption2)
                .foregroundStyle(Theme.lilac)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.surfaceElevated))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .card(cornerRadius: 14)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "record.circle")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Theme.lilac)
            Text("No recordings")
                .font(.title3.weight(.semibold))
            Text("Tap Record while watching a channel and the stream is saved here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            Spacer()
        }
        .padding(.bottom, 60)
    }
}

/// Simple full screen recorder playback.
struct RecordingPlayerView: View {
    let url: URL

    @Environment(\.dismiss) private var dismiss
    @StateObject private var holder = PlayerHolder()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerSurface(player: holder.player)
                .ignoresSafeArea()
            VStack {
                HStack {
                    Button {
                        holder.player.pause()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(0.16)))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
            }
        }
        .statusBarHidden(true)
        .onAppear {
            let item = AVPlayerItem(url: url)
            holder.player.replaceCurrentItem(with: item)
            holder.player.play()
        }
        .onDisappear {
            holder.player.pause()
        }
    }
}

@MainActor
final class PlayerHolder: ObservableObject {
    let player = AVPlayer()
}
