//
//  PlayerEngine.swift
//  TVSteamo
//
//  AVPlayer wrapper: playback state, live HLS playback and recording.
//

import AVFoundation
import Combine
import Foundation

@MainActor
final class PlayerEngine: NSObject, ObservableObject {

    // MARK: - Published state

    @Published private(set) var channel: Channel?
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var duration: Double = 0
    @Published private(set) var isLive = true

    let player = AVPlayer()
    let recorder = StreamRecorder()

    // MARK: - Internals

    private var itemStatusObservation: NSKeyValueObservation?
    private var rateObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var currentItem: AVPlayerItem?
    private var recorderCancellable: AnyCancellable?

    var isRecording: Bool { recorder.isRecording }

    // MARK: - Lifecycle

    override init() {
        super.init()
        player.actionAtItemEnd = .pause
        observePlayer()
        recorderCancellable = recorder.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        configureAudioSession()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
        } catch {
            // Playback still works; audio may follow the silent switch.
        }
    }

    private func observePlayer() {
        rateObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor in
                guard let self else { return }
                switch player.timeControlStatus {
                case .playing:
                    self.isPlaying = true
                case .paused, .waitingToPlayAtSpecifiedRate:
                    self.isPlaying = false
                @unknown default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = false
                if let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                    self.errorMessage = self.describe(error)
                } else {
                    self.errorMessage = "Playback stopped unexpectedly."
                }
                self.stopRecordingIfNeeded()
            }
        }
    }

    // MARK: - Loading

    func load(_ channel: Channel, autoplay: Bool = true) {
        guard let url = URL(string: channel.streamURL.trimmingCharacters(in: .whitespaces)) else {
            errorMessage = "This channel has an invalid stream address."
            return
        }

        stopRecordingIfNeeded()

        self.channel = channel
        errorMessage = nil
        isLoading = true
        duration = 0
        isLive = true

        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 4
        itemStatusObservation = nil
        currentItem = item
        player.replaceCurrentItem(with: item)

        itemStatusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                switch item.status {
                case .readyToPlay:
                    self.isLoading = false
                    self.errorMessage = nil
                    let itemDuration = item.duration.seconds
                    if itemDuration.isFinite, itemDuration > 0, itemDuration < 3600 {
                        self.duration = itemDuration
                        self.isLive = itemDuration < 300
                    } else {
                        self.duration = 0
                        self.isLive = true
                    }
                    if autoplay { self.play() }
                case .failed:
                    self.isLoading = false
                    self.isPlaying = false
                    self.errorMessage = self.describe(item.error)
                default:
                    break
                }
            }
        }

        if autoplay { play() }
    }

    private func describe(_ error: Error?) -> String {
        guard let error else { return "This channel could not be played." }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet:
                return "No internet connection."
            case NSURLErrorTimedOut:
                return "The stream took too long to answer."
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
                return "The stream server could not be reached."
            case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted:
                return "The stream server's certificate was rejected."
            default:
                break
            }
        }
        return "This channel could not be played. It may be offline or unsupported."
    }

    // MARK: - Transport

    func play() {
        player.play()
        isPlaying = true
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func stop() {
        stopRecordingIfNeeded()
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentItem = nil
        isPlaying = false
        isLoading = false
        channel = nil
        duration = 0
    }

    func retry() {
        guard let channel else { return }
        stop()
        load(channel)
    }

    // MARK: - Recording

    var canRecord: Bool {
        guard isPlaying, let item = currentItem else { return false }
        return item.status == .readyToPlay
    }

    func startRecording() {
        guard !recorder.isRecording else { return }
        guard let item = currentItem, let channel else {
            errorMessage = "Play a channel before recording."
            return
        }
        let title = channel.name
        Task {
            do {
                try await recorder.start(player: player, item: item, title: title)
            } catch {
                errorMessage = "Recording could not start: \(error.localizedDescription)"
            }
        }
    }

    @discardableResult
    func stopRecording() -> Recording? {
        recorder.stop()
    }

    private func stopRecordingIfNeeded() {
        if recorder.isRecording {
            recorder.cancel()
        }
    }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }
}
