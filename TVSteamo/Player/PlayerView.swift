//
//  PlayerView.swift
//  TVSteamo
//
//  Full screen live player with transport controls and recording.
//

import SwiftUI

struct PlayerView: View {
    @ObservedObject var engine: PlayerEngine
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var showRecordToast = false
    @State private var recordToastText = ""

    private var channel: Channel? { engine.channel }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if engine.channel != nil {
                PlayerSurface(player: engine.player)
                    .ignoresSafeArea()
                    .onTapGesture { toggleControls() }
            }

            if engine.isLoading {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }

            if let error = engine.errorMessage, engine.channel != nil {
                errorOverlay(error)
            }

            if controlsVisible {
                controls
                    .transition(.opacity)
            }

            if showRecordToast {
                VStack {
                    Spacer()
                    recordToast
                        .padding(.bottom, 120)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .statusBarHidden(true)
        .animation(.easeInOut(duration: 0.2), value: controlsVisible)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showRecordToast)
        .onAppear { scheduleHide() }
        .onDisappear {
            hideTask?.cancel()
            if engine.isRecording {
                endRecording()
            }
            engine.stop()
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack {
            topBar
            Spacer()
            centerPlayButton
            Spacer()
            bottomBar
        }
        .background(
            LinearGradient(
                colors: [.black.opacity(0.65), .black.opacity(0.05), .black.opacity(0.80)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        )
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(.white.opacity(0.14)))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(channel?.name ?? "")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if engine.isLive {
                        LiveBadge()
                    }
                    Text(channel?.group ?? "")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }

            Spacer()

            if let channel {
                Button {
                    store.toggleFavorite(channel)
                } label: {
                    Image(systemName: store.isFavorite(channel) ? "star.fill" : "star")
                        .font(.subheadline)
                        .foregroundStyle(store.isFavorite(channel) ? Theme.lilac : .white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(.white.opacity(0.14)))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var centerPlayButton: some View {
        Button {
            engine.togglePlayPause()
            scheduleHide()
        } label: {
            Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 78, height: 78)
                .background(Circle().fill(.black.opacity(0.45)))
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            if engine.isRecording {
                recordingBanner
            } else if engine.errorMessage != nil {
                Text(engine.errorMessage ?? "")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            HStack(spacing: 12) {
                recordButton
                Spacer()
                if engine.errorMessage != nil {
                    Button {
                        engine.retry()
                        scheduleHide()
                    } label: {
                        Label("Retry", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 18)
                            .background(Capsule().fill(.white.opacity(0.16)))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
    }

    private var recordButton: some View {
        Button {
            engine.isRecording ? endRecording() : beginRecording()
            scheduleHide()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: engine.isRecording ? "stop.fill" : "record.circle")
                    .font(.subheadline.weight(.bold))
                Text(engine.isRecording ? "Stop · \(engine.recorder.elapsedText)" : "Record")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.vertical, 12)
            .padding(.horizontal, 20)
            .background(
                Capsule().fill(engine.isRecording ? Theme.record : .white.opacity(0.16))
            )
            .overlay(
                Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1)
            )
        }
        .disabled(!engine.isRecording && !engine.canRecord)
        .opacity(!engine.isRecording && !engine.canRecord ? 0.45 : 1)
        .buttonStyle(.plain)
    }

    private var recordingBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Theme.record)
                .frame(width: 9, height: 9)
                .opacity(engine.isRecording ? 1 : 0)

            Text("Recording \(engine.recorder.elapsedText)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .monospacedDigit()

            if !engine.recorder.audioEnabled {
                Text("video only")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.white.opacity(0.12)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Capsule().fill(.black.opacity(0.55)))
    }

    private var recordToast: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.live)
            Text(recordToastText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Capsule().fill(.black.opacity(0.7)))
    }

    private func errorOverlay(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 34))
                .foregroundStyle(.white.opacity(0.8))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                engine.retry()
            } label: {
                Text("Try again")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 24)
                    .background(Capsule().fill(Theme.purple))
            }
        }
    }

    // MARK: - Actions

    private func toggleControls() {
        if controlsVisible {
            controlsVisible = false
            hideTask?.cancel()
        } else {
            controlsVisible = true
            scheduleHide()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                if engine.isPlaying && !engine.isRecording {
                    controlsVisible = false
                }
            }
        }
    }

    private func beginRecording() {
        engine.startRecording()
        controlsVisible = true
    }

    private func endRecording() {
        if let recording = engine.stopRecording() {
            store.addRecording(recording)
            recordToastText = "Saved to Recordings · \(recording.formattedDuration)"
        } else {
            recordToastText = "Recording discarded"
        }
        showRecordToast = true
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            await MainActor.run { showRecordToast = false }
        }
    }
}

struct LiveBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Theme.live)
                .frame(width: 5, height: 5)
            Text("LIVE")
                .font(.system(size: 9, weight: .heavy))
                .tracking(0.6)
                .foregroundStyle(Theme.live)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Capsule().fill(Theme.live.opacity(0.14)))
    }
}
