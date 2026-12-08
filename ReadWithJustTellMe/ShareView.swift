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
    /// The text in paragraphs (UTF-16 ranges), so a long page draws quickly
    /// and only the paragraph being read changes as words go by.
    private(set) var paragraphs: [(id: Int, range: NSRange, text: String)] = []
    let speech = SpeechReader()
    let settings = SharedInbox.loadSettings()

    func show(_ text: String?) {
        let text = settings.autoTidy ? text.map(TextTidy.tidy) : text
        self.text = text
        if let text {
            let ns = text as NSString
            ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byParagraphs) { sub, range, _, _ in
                guard let sub, !sub.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                self.paragraphs.append((self.paragraphs.count, range, sub))
            }
        }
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
                if reader.text != nil {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: fontSize * 0.8) {
                                ForEach(reader.paragraphs, id: \.id) { paragraph in
                                    Text(highlighted(paragraph.text, at: paragraph.range))
                                        .font(.system(size: fontSize))
                                        .lineSpacing(fontSize * 0.3)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(paragraph.id)
                                }
                            }
                            .padding(20)
                            .textSelection(.enabled)
                        }
                        .onChange(of: currentParagraph) { _, id in
                            if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                        }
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

    private var fontSize: Double { min(max(reader.settings.fontSize, 18), 48) }

    private var currentParagraph: Int? {
        guard let spoken = speech.spokenRange else { return nil }
        return reader.paragraphs.first { NSLocationInRange(spoken.location, $0.range) }?.id
    }

    /// The word being spoken, marked, if it's in this paragraph.
    private func highlighted(_ text: String, at paragraphRange: NSRange) -> AttributedString {
        var result = AttributedString(text)
        if let spoken = speech.spokenRange, NSLocationInRange(spoken.location, paragraphRange),
           case let range = NSRange(location: spoken.location - paragraphRange.location, length: spoken.length),
           let swiftRange = Range(range, in: text),
           let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
           let upper = AttributedString.Index(swiftRange.upperBound, within: result) {
            result[lower..<upper].backgroundColor = .yellow.opacity(0.5)
        }
        return result
    }
}
