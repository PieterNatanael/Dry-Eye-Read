//
//  AudioExporter.swift
//  Just Tell Me
//
//  Save as audio file (a Supporter feature): renders the text with the chosen
//  voice and speed into an .m4a file, faster than real time and without
//  playing anything, so people can listen later, on a walk or in the car.
//  Uses the device's own voices, so it costs nothing to run.
//

import AVFoundation
import os

@MainActor
final class AudioExporter: ObservableObject {
    enum State: Equatable {
        case idle
        /// Seconds of audio written so far.
        case working(seconds: Double)
        case done(URL, seconds: Double)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    private var synthesizer: AVSpeechSynthesizer?
    private var writer: Writer?

    var isWorking: Bool {
        if case .working = state { return true }
        return false
    }

    /// Writes `text` to `url` (AAC in an .m4a file).
    func export(text: String, voiceID: String?, speed: Double, to url: URL) {
        cancel()
        try? FileManager.default.removeItem(at: url)

        let utterance = AVSpeechUtterance(string: TextTidy.spoken(text))
        utterance.rate = SpeechReader.rate(forSpeed: speed)
        if let voiceID, let voice = AVSpeechSynthesisVoice(identifier: voiceID) {
            utterance.voice = voice
        }

        let writer = Writer(url: url)
        writer.onProgress = { [weak self] seconds in
            Task { @MainActor in
                guard let self, self.writer === writer, self.isWorking else { return }
                self.state = .working(seconds: seconds)
            }
        }
        writer.onFinish = { [weak self] result in
            Task { @MainActor in
                guard let self, self.writer === writer else { return }
                self.synthesizer = nil
                self.writer = nil
                switch result {
                case .success(let seconds):
                    inputLog.notice("saved \(Int(seconds)) s of audio")
                    self.state = .done(url, seconds: seconds)
                case .failure(let message):
                    try? FileManager.default.removeItem(at: url)
                    self.state = .failed(message)
                }
            }
        }

        let synthesizer = AVSpeechSynthesizer()
        self.synthesizer = synthesizer
        self.writer = writer
        state = .working(seconds: 0)
        // Buffers arrive on the main thread, tens of thousands of tiny ones. The
        // writer gathers them into 2-second chunks there (a quick memory copy) and
        // encodes and writes each chunk on a background queue, so the window
        // stays responsive and Cancel works.
        synthesizer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            writer.receive(pcm)
        }
    }

    func cancel() {
        guard let synthesizer, let writer else { return }
        self.synthesizer = nil
        self.writer = nil
        synthesizer.stopSpeaking(at: .immediate)
        writer.discard()
        state = .idle
    }

    func reset() {
        if !isWorking { state = .idle }
    }
}

/// Turns AVSpeechSynthesizer's stream of small buffers into an .m4a file.
///
/// Threads: `receive` and `discard` run on the main thread (where the synthesizer
/// delivers buffers) and own `chunk`, `framesReceived` and `stopped`. The file
/// is only touched on `queue`. An empty buffer marks the end.
private final class Writer: @unchecked Sendable {
    enum Result { case success(Double), failure(String) }

    let url: URL
    var onProgress: ((Double) -> Void)?
    var onFinish: ((Result) -> Void)?

    private let queue = DispatchQueue(label: "JustTellMe.audio-export")

    // Main thread
    private var chunk: AVAudioPCMBuffer?
    private var framesReceived: AVAudioFramePosition = 0
    private var sampleRate: Double = 22_050
    private var stopped = false

    // Queue
    private var file: AVAudioFile?
    private var failed = false

    init(url: URL) { self.url = url }

    func receive(_ pcm: AVAudioPCMBuffer) {
        guard !stopped else { return }
        if pcm.frameLength == 0 {
            stopped = true
            flush()
            let total = framesReceived, rate = sampleRate
            queue.async { self.close(totalFrames: total, sampleRate: rate) }
            return
        }
        sampleRate = pcm.format.sampleRate
        if let current = chunk,
           current.format != pcm.format || current.frameLength + pcm.frameLength > current.frameCapacity {
            flush()
        }
        if chunk == nil {
            let capacity = max(AVAudioFrameCount(pcm.format.sampleRate * 2), pcm.frameLength)
            chunk = AVAudioPCMBuffer(pcmFormat: pcm.format, frameCapacity: capacity)
        }
        guard let chunk, chunk.append(pcm) else { return }
        framesReceived += AVAudioFramePosition(pcm.frameLength)
    }

    /// Stops without reporting (the person cancelled) and removes the partial file.
    func discard() {
        stopped = true
        chunk = nil
        queue.async {
            self.file = nil
            self.failed = true
            try? FileManager.default.removeItem(at: self.url)
        }
    }

    // MARK: Main thread → queue

    private func flush() {
        guard let full = chunk, full.frameLength > 0 else { return }
        chunk = nil
        let seconds = Double(framesReceived) / sampleRate
        onProgress?(seconds)
        queue.async { self.write(full) }
    }

    // MARK: Queue

    private func write(_ buffer: AVAudioPCMBuffer) {
        guard !failed else { return }
        do {
            if file == nil {
                let format = buffer.format
                // No fixed bit rate: AAC allows only some rates at each sample rate,
                // and 64 kbps is refused at 16 kHz and below (all Eloquence voices
                // are 16 kHz). Letting the encoder pick works for every voice.
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: format.sampleRate,
                    AVNumberOfChannelsKey: format.channelCount,
                    AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                ]
                file = try AVAudioFile(forWriting: url, settings: settings,
                                       commonFormat: format.commonFormat,
                                       interleaved: format.isInterleaved)
            }
            try file?.write(from: buffer)
        } catch {
            failed = true
            file = nil
            onFinish?(.failure("The audio file couldn't be written. \(error.localizedDescription)"))
        }
    }

    private func close(totalFrames: AVAudioFramePosition, sampleRate: Double) {
        guard !failed else { return }
        file = nil   // closing the AVAudioFile finalizes the .m4a
        if totalFrames == 0 {
            onFinish?(.failure("This voice didn't produce any audio. Try another voice."))
        } else {
            onFinish?(.success(Double(totalFrames) / sampleRate))
        }
    }
}

private extension AVAudioPCMBuffer {
    /// Copies `other` (same format) onto the end of this buffer. False if it doesn't fit.
    func append(_ other: AVAudioPCMBuffer) -> Bool {
        guard format == other.format, frameLength + other.frameLength <= frameCapacity else { return false }
        let bytesPerFrame = Int(format.streamDescription.pointee.mBytesPerFrame)
        let offset = Int(frameLength) * bytesPerFrame
        let byteCount = Int(other.frameLength) * bytesPerFrame
        let destination = UnsafeMutableAudioBufferListPointer(mutableAudioBufferList)
        let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: other.audioBufferList))
        for (to, from) in zip(destination, source) {
            guard let toData = to.mData, let fromData = from.mData else { continue }
            memcpy(toData.advanced(by: offset), fromData, byteCount)
        }
        frameLength += other.frameLength
        return true
    }
}
