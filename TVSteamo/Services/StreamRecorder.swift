//
//  StreamRecorder.swift
//  TVSteamo
//
//  Records the live stream that is currently playing.
//
//  Video comes from an AVPlayerItemVideoOutput on the playing item, audio from
//  an MTAudioProcessingTap on its audio mix. Both are written into one MP4 with
//  AVAssetWriter, so the file is exactly what the viewer saw and heard.
//

import AVFoundation
import CoreImage
import CoreMedia
import Foundation

// MARK: - Audio tap storage

/// Lives on the audio render thread. It owns its own writer input and counters,
/// guarded by a lock, so nothing here touches the main actor.
final class AudioTapContext {

    private let lock = NSLock()
    private var input: AVAssetWriterInput?
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?
    private var targetFormat: AVAudioFormat?
    private var framesWritten: Int64 = 0
    private var active = false

    func attach(input: AVAssetWriterInput) {
        lock.lock()
        self.input = input
        active = true
        lock.unlock()
    }

    func deactivate() {
        lock.lock()
        active = false
        input = nil
        lock.unlock()
    }

    /// A writer input that never received a sample makes `finishWriting` fail.
    /// If the stream turned out to carry no usable audio, push one short block
    /// of silence so the file closes cleanly.
    func flushSilenceIfEmpty() {
        lock.lock()
        defer { lock.unlock() }

        guard framesWritten == 0,
              let input,
              let targetFormat,
              input.isReadyForMoreMediaData,
              let silence = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: 1024)
        else { return }

        silence.frameLength = 1024
        let buffers = UnsafeMutableAudioBufferListPointer(silence.mutableAudioBufferList)
        for buffer in buffers {
            if let data = buffer.mData {
                memset(data, 0, Int(buffer.mDataByteSize))
            }
        }
        guard let sampleBuffer = makeSampleBuffer(from: silence, format: targetFormat) else { return }
        input.append(sampleBuffer)
    }

    // MARK: Tap callbacks

    func prepare(format asbd: AudioStreamBasicDescription) {
        lock.lock()
        defer { lock.unlock() }

        var description = asbd
        guard let source = AVAudioFormat(streamDescription: &description) else { return }
        guard let target = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 44_100,
            channels: 2,
            interleaved: true
        ) else { return }

        sourceFormat = source
        targetFormat = target
        converter = AVAudioConverter(from: source, to: target)
        converter?.primeMethod = .none
    }

    func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frames: CMItemCount) {
        lock.lock()
        defer { lock.unlock() }

        guard active,
              let input,
              input.isReadyForMoreMediaData,
              let sourceFormat,
              let targetFormat,
              let converter,
              frames > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: AVAudioFrameCount(frames))
        else { return }

        pcm.frameLength = AVAudioFrameCount(frames)

        let destination = UnsafeMutableAudioBufferListPointer(pcm.mutableAudioBufferList)
        let source = UnsafeMutableAudioBufferListPointer(bufferList)
        for index in 0..<min(destination.count, source.count) {
            guard let from = source[index].mData, let to = destination[index].mData else { continue }
            let size = Int(min(source[index].mDataByteSize, destination[index].mDataByteSize))
            memcpy(to, from, size)
            destination[index].mDataByteSize = UInt32(size)
        }

        let ratio = targetFormat.sampleRate / max(sourceFormat.sampleRate, 1)
        let capacity = AVAudioFrameCount(Double(frames) * ratio) + 64
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var conversionError: NSError?
        converter.convert(to: converted, error: &conversionError) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return pcm
        }

        guard conversionError == nil, converted.frameLength > 0 else { return }
        guard let sampleBuffer = makeSampleBuffer(from: converted, format: targetFormat) else { return }

        input.append(sampleBuffer)
    }

    private func makeSampleBuffer(from buffer: AVAudioPCMBuffer, format: AVAudioFormat) -> CMSampleBuffer? {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return nil }

        let buffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        guard let first = buffers.first, let data = first.mData else { return nil }
        let byteCount = Int(first.mDataByteSize)
        guard byteCount > 0 else { return nil }

        var blockBuffer: CMBlockBuffer?
        let createStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: byteCount,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: byteCount,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard createStatus == kCMBlockBufferNoErr, let blockBuffer else { return nil }
        let copyStatus = CMBlockBufferReplaceDataBytes(
            with: data,
            blockBuffer: blockBuffer,
            offsetIntoDestination: 0,
            dataLength: byteCount
        )
        guard copyStatus == kCMBlockBufferNoErr else { return nil }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(format.sampleRate)),
            presentationTimeStamp: CMTime(value: framesWritten, timescale: CMTimeScale(format.sampleRate)),
            decodeTimeStamp: .invalid
        )
        var sampleSize = MemoryLayout<Int16>.size * Int(format.channelCount)
        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreate(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: format.formatDescription,
            sampleCount: frameCount,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSize,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr, let sampleBuffer else { return nil }

        framesWritten += Int64(frameCount)
        return sampleBuffer
    }
}

// MARK: - C callbacks

private func tapInit(
    tap: MTAudioProcessingTap,
    clientInfo: UnsafeMutableRawPointer?,
    tapStorageOut: UnsafeMutablePointer<UnsafeMutableRawPointer?>
) {
    tapStorageOut.pointee = clientInfo
}

private func tapFinalize(tap: MTAudioProcessingTap) {
    // The context is released by the recorder after the tap is torn down.
}

private func tapPrepare(
    tap: MTAudioProcessingTap,
    maxFrames: Int,
    processingFormat: UnsafePointer<AudioStreamBasicDescription>
) {
    let storage = MTAudioProcessingTapGetStorage(tap)
    let context = Unmanaged<AudioTapContext>.fromOpaque(storage).takeUnretainedValue()
    context.prepare(format: processingFormat.pointee)
}

private func tapUnprepare(tap: MTAudioProcessingTap) {}

private func tapProcess(
    tap: MTAudioProcessingTap,
    numberFrames: CMItemCount,
    flags: MTAudioProcessingTapFlags,
    bufferListInOut: UnsafeMutablePointer<AudioBufferList>,
    numberFramesOut: UnsafeMutablePointer<CMItemCount>,
    flagsOut: UnsafeMutablePointer<MTAudioProcessingTapFlags>
) {
    let status = MTAudioProcessingTapGetSourceAudio(
        tap,
        numberFrames,
        bufferListInOut,
        flagsOut,
        nil,
        numberFramesOut
    )
    guard status == noErr else { return }
    let storage = MTAudioProcessingTapGetStorage(tap)
    let context = Unmanaged<AudioTapContext>.fromOpaque(storage).takeUnretainedValue()
    context.process(bufferList: bufferListInOut, frames: numberFramesOut.pointee)
}

// MARK: - Recorder

enum RecorderError: LocalizedError {
    case noVideoTrack
    case writerUnavailable
    case alreadyRecording

    var errorDescription: String? {
        switch self {
        case .noVideoTrack:
            return "This stream has no video track to record."
        case .writerUnavailable:
            return "The recording file could not be created."
        case .alreadyRecording:
            return "A recording is already running."
        }
    }
}

@MainActor
final class StreamRecorder: ObservableObject {

    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var audioEnabled = false

    private(set) var startedAt: Date?

    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var audioInput: AVAssetWriterInput?
    private var videoOutput: AVPlayerItemVideoOutput?
    private var tapContext: AudioTapContext?
    private var fileURL: URL?
    private var title = ""
    private var timer: Timer?
    private var startHostTime: CFTimeInterval = 0
    private var weakItem: AVPlayerItem?
    private var frameSize: CGSize = .zero
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    var elapsedText: String {
        Recording.formatDuration(elapsed)
    }

    // MARK: Start

    func start(item: AVPlayerItem, title: String) async throws {
        guard !isRecording else { throw RecorderError.alreadyRecording }

        let asset = item.asset
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else { throw RecorderError.noVideoTrack }

        // An audio input that never receives a sample makes finishWriting fail,
        // so only add one when the stream actually carries audio.
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        let hasAudioTrack = audioTracks.first != nil

        var size = CGSize(width: 1280, height: 720)
        if let natural = try? await videoTrack.load(.naturalSize),
           natural.width >= 2, natural.height >= 2 {
            size = CGSize(width: natural.width.rounded(), height: natural.height.rounded())
        }
        // Keep the file a sane size on very large streams.
        let maxDimension: CGFloat = 1920
        if max(size.width, size.height) > maxDimension {
            let scale = maxDimension / max(size.width, size.height)
            size = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        }
        // H.264 needs even dimensions.
        size = CGSize(
            width: max(2, (size.width / 2).rounded() * 2),
            height: max(2, (size.height / 2).rounded() * 2)
        )

        let url = try RecordingPaths.newRecordingURL(title: title)
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        } catch {
            throw RecorderError.writerUnavailable
        }

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 3_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 60
            ]
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height)
            ]
        )

        let audioSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVNumberOfChannelsKey: 2,
            AVSampleRateKey: 44_100,
            AVEncoderBitRateKey: 128_000
        ]
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInput.expectsMediaDataInRealTime = true

        guard writer.canAdd(videoInput) else { throw RecorderError.writerUnavailable }
        writer.add(videoInput)
        let hasAudio = hasAudioTrack && writer.canAdd(audioInput)
        if hasAudio {
            writer.add(audioInput)
        }

        guard writer.startWriting() else {
            throw writer.error ?? RecorderError.writerUnavailable
        }
        writer.startSession(atSourceTime: .zero)

        // Video frames come from the playing item.
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ])
        item.add(output)

        self.writer = writer
        self.videoInput = videoInput
        self.adaptor = adaptor
        self.audioInput = hasAudio ? audioInput : nil
        self.videoOutput = output
        self.fileURL = url
        self.title = title
        self.frameSize = size
        self.weakItem = item

        attachAudioTap(to: item)

        startHostTime = CACurrentMediaTime()
        startedAt = Date()
        elapsed = 0
        isRecording = true
        startTimer()
    }

    private func attachAudioTap(to item: AVPlayerItem) {
        guard let audioInput else {
            audioEnabled = false
            return
        }

        let context = AudioTapContext()
        context.attach(input: audioInput)
        tapContext = context

        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passUnretained(context).toOpaque(),
            init: tapInit,
            finalize: tapFinalize,
            prepare: tapPrepare,
            unprepare: tapUnprepare,
            process: tapProcess
        )

        var tapOut: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects,
            &tapOut
        )
        guard status == noErr, let tap = tapOut else {
            audioEnabled = false
            return
        }

        Task { @MainActor in
            guard let asset = item.asset as AVAsset?,
                  let tracks = try? await asset.loadTracks(withMediaType: .audio),
                  let track = tracks.first else { return }

            let parameters = AVMutableAudioMixInputParameters(track: track)
            parameters.audioTapProcessor = tap
            let mix = AVMutableAudioMix()
            mix.inputParameters = [parameters]
            item.audioMix = mix
            self.audioEnabled = true
        }
    }

    // MARK: Frame pump

    private func startTimer() {
        timer?.invalidate()
        var tick = 0
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.captureFrame()
                tick += 1
                if tick % 15 == 0 {
                    self.elapsed = CACurrentMediaTime() - self.startHostTime
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func captureFrame() {
        guard isRecording,
              let writer,
              writer.status == .writing,
              let videoOutput,
              let videoInput,
              videoInput.isReadyForMoreMediaData,
              let adaptor,
              let pool = adaptor.pixelBufferPool
        else { return }

        let hostTime = CACurrentMediaTime()
        let itemTime = videoOutput.itemTime(forHostTime: hostTime)
        guard itemTime.isValid, videoOutput.hasNewPixelBuffer(forItemTime: itemTime) else { return }
        guard let pixelBuffer = videoOutput.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) else { return }

        var scaled: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &scaled) == kCVReturnSuccess,
              let destination = scaled else { return }

        // Streams often deliver a size other than the one the writer was set up
        // for, so scale into the pool buffer instead of copying raw rows.
        // Rendering onto black also fills any letterbox bars rather than
        // leaving them as undefined memory.
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        let target = CGRect(x: 0, y: 0, width: frameSize.width, height: frameSize.height)
        let scale = min(target.width / image.extent.width, target.height / image.extent.height)
        let scaledWidth = image.extent.width * scale
        let scaledHeight = image.extent.height * scale
        let positioned = image
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(
                by: CGAffineTransform(
                    translationX: (target.width - scaledWidth) / 2,
                    y: (target.height - scaledHeight) / 2
                )
            )

        let canvas = CIImage(color: .black).cropped(to: target)
        let composite = positioned.composited(over: canvas)

        ciContext.render(
            composite,
            to: destination,
            bounds: target,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        let presentationTime = CMTime(seconds: hostTime - startHostTime, preferredTimescale: 600)
        adaptor.append(destination, withPresentationTime: presentationTime)
    }

    // MARK: Stop

    func stop() -> Recording? {
        guard isRecording, let url = fileURL else { return nil }

        isRecording = false
        timer?.invalidate()
        timer = nil
        elapsed = CACurrentMediaTime() - startHostTime

        if let weakItem, let videoOutput {
            weakItem.remove(videoOutput)
            weakItem.audioMix = nil
        }

        tapContext?.flushSilenceIfEmpty()
        tapContext?.deactivate()
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()

        let writer = self.writer
        let duration = elapsed
        let title = self.title

        let finished: Recording? = {
            guard let writer, writer.status == .writing else { return nil }
            let semaphore = DispatchSemaphore(value: 0)
            writer.finishWriting { semaphore.signal() }
            _ = semaphore.wait(timeout: .now() + 15)
            guard writer.status == .completed else { return nil }
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
            return Recording(
                title: title,
                fileName: url.lastPathComponent,
                duration: duration,
                sizeBytes: size
            )
        }()

        if finished == nil {
            writer?.cancelWriting()
            try? FileManager.default.removeItem(at: url)
        }

        cleanup()
        return finished
    }

    func cancel() {
        guard isRecording, let url = fileURL else { return }
        isRecording = false
        timer?.invalidate()
        timer = nil
        if let weakItem, let videoOutput {
            weakItem.remove(videoOutput)
            weakItem.audioMix = nil
        }
        tapContext?.deactivate()
        writer?.cancelWriting()
        try? FileManager.default.removeItem(at: url)
        cleanup()
    }

    private func cleanup() {
        writer = nil
        videoInput = nil
        adaptor = nil
        audioInput = nil
        videoOutput = nil
        tapContext = nil
        fileURL = nil
        weakItem = nil
        startedAt = nil
        elapsed = 0
        audioEnabled = false
    }
}
