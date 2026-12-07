//
//  ShareView.swift
//  Read with Just Tell Me (Share extension)
//
//  The sheet: the text in big letters, one Listen button, and Done.
//

import SwiftUI
import AVFoundation

@MainActor
final class ShareReader: ObservableObject {
    @Published private(set) var text: String?
    @Published private(set) var loaded = false
    let speech = SpeechReader()
    let settings = SharedInbox.loadSettings()

    func show(_ text: String?) {
        self.text = text
        loaded = true
    }

    func playPause() {
        guard let text else { return }
        switch speech.state {
        case .speaking: speech.pause()
        case .paused: speech.resume()
        case .idle:
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            speech.speak(text, voiceID: settings.voiceID, speed: settings.speed)
        }
    }

    func stop() {
        speech.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct ShareView: View {
    @ObservedObject var reader: ShareReader
    @ObservedObject private var speech: SpeechReader
    let done: () -> Void

    init(reader: ShareReader, done: @escaping () -> Void) {
        self.reader = reader
        self.speech = reader.speech
        self.done = done
    }

    var body: some View {
        NavigationStack {
            Group {
                if let text = reader.text {
                    ScrollView {
                        Text(highlighted(text))
                            .font(.system(size: min(max(reader.settings.fontSize, 18), 48)))
                            .lineSpacing(reader.settings.fontSize * 0.3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                            .textSelection(.enabled)
                    }
                    .safeAreaInset(edge: .bottom) { controls }
                } else if reader.loaded {
                    ContentUnavailableView("No text to read", systemImage: "text.badge.xmark",
                                           description: Text("Select some text first, then share it to Just Tell Me."))
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Just Tell Me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Button(action: reader.playPause) {
                Label(speech.state == .speaking ? "Pause" : "Listen",
                      systemImage: speech.state == .speaking ? "pause.fill" : "play.fill")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Text("It also waits for you in Just Tell Me.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if speech.voiceFailed {
                Text("This voice didn't start. Choose another one in Just Tell Me.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    /// The word being spoken, marked.
    private func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        if let range = speech.spokenRange, let swiftRange = Range(range, in: text),
           let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
           let upper = AttributedString.Index(swiftRange.upperBound, within: result) {
            result[lower..<upper].backgroundColor = .yellow.opacity(0.5)
        }
        return result
    }
}
