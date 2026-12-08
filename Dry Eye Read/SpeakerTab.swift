//
//  SpeakerTab.swift
//  Just Tell Me
//
//  Tab 1: a little radio you work with one thumb. Tap the speaker to play or
//  pause; keys for Paste, Play, Stop and Loop; 1, 2 and 3 ask Claude; the knob
//  sets the speed. On iPad the text sits next to it.
//

import SwiftUI

struct SpeakerTab: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var speech: SpeechReader
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var lastWord = Date.distantPast

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        let style = model.style
        GeometryReader { geometry in
            Group {
                if sizeClass == .regular && geometry.size.width > 700 {
                    HStack(spacing: 24) {
                        radio(style, width: min(geometry.size.width * 0.42, 440))
                        textPanel(style)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    .padding(24)
                } else if verticalSizeClass == .compact {
                    // iPhone on its side: speaker left, keys right, so it all fits.
                    ScrollView {
                        wideRadio(style, size: geometry.size)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    ScrollView {
                        radio(style, width: min(geometry.size.width - 32, 440))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .onChange(of: speech.spokenRange?.location) { lastWord = .now }
    }

    // MARK: The radio

    private func radio(_ style: ReadingStyle, width: CGFloat) -> some View {
        VStack(spacing: 18) {
            face(style, speakerSize: min(width * 0.58, 250), knobSize: min(64, width * 0.17))

            nowReading(style)

            CabinetGroove(dark: dark)
                .padding(.horizontal, 6)

            keys
        }
        .padding(20)
        .background(Cabinet(dark: dark))
        .frame(maxWidth: width)
    }

    /// The radio turned on its side for a phone in landscape.
    private func wideRadio(_ style: ReadingStyle, size: CGSize) -> some View {
        let width = min(size.width - 32, 760)
        let speakerSize = min(size.height - 120, width * 0.28, 220)
        return HStack(alignment: .center, spacing: 20) {
            VStack(spacing: 12) {
                face(style, speakerSize: max(speakerSize, 90), knobSize: 56)
                nowReading(style)
            }
            .frame(maxWidth: .infinity)
            keys
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .background(Cabinet(dark: dark))
        .frame(maxWidth: width)
    }

    /// The speaker, the name and the speed knob.
    private func face(_ style: ReadingStyle, speakerSize: CGFloat, knobSize: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 8) {
            speaker(style, diameter: speakerSize)
            VStack(spacing: 14) {
                EtchedName(dark: dark)
                    .minimumScaleFactor(0.6)
                SpeedKnob(speed: $model.speed, dark: dark, size: knobSize)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Paste, Play, Stop, Loop, then 1, 2 and 3.
    private var keys: some View {
            VStack(spacing: 10) {
                KeyTray {
                    PasteKey { text in model.readNewText(text, from: "paste") }
                    TrayKey(systemImage: speech.state == .speaking ? "pause.fill" : "play.fill",
                            latched: speech.state == .speaking,
                            label: speech.state == .speaking ? "Pause" : "Play") {
                        playPause()
                    }
                    TrayKey(systemImage: "stop.fill", label: "Stop") { model.stop() }
                        .disabled(speech.state == .idle)
                    TrayKey(systemImage: "repeat", latched: model.loopActive,
                            label: model.isSupporter ? (model.loopEnabled ? "Loop on" : "Loop off") : "Loop, for Supporters") {
                        if model.isSupporter { model.loopEnabled.toggle() } else { model.showingSupporter = true }
                    }
                    .overlay(alignment: .topTrailing) { if !model.isSupporter { lockBadge } }
                }
                KeyTray {
                    ForEach(AIPreset.allCases) { preset in
                        TrayKey(number: preset.number, locked: !model.isSupporter,
                                working: model.aiWorking == preset,
                                label: model.isSupporter ? "\(preset.number), \(preset.title)" : "\(preset.number), \(preset.title), for Supporters") {
                            model.press(preset)
                        }
                        .disabled(model.aiWorking != nil && model.aiWorking != preset)
                    }
                }
                Text("1 Summary · 2 Explain simply · 3 Help me learn")
                    .font(.footnote.weight(.medium))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
    }

    private var lockBadge: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color(white: 0.4))
            .padding(5)
            .allowsHitTesting(false)
    }

    private func speaker(_ style: ReadingStyle, diameter: CGFloat) -> some View {
        ZStack {
            SpeakerBody(face: style.backgroundColor, dark: dark)
            SpeakerGrille(mode: model.bigLight ? grilleMode : .idle, lastWord: lastWord,
                          hole: dark ? .black : style.textColor,
                          active: activeColor(style), dark: dark,
                          rings: diameter > 200 ? 7 : 6)
                .padding(diameter * 0.09)
            StatusLED(mode: grilleMode, lastWord: lastWord)
                .offset(y: diameter / 2 - 8)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .modifier(Shake(amount: CGFloat(model.nothingToReadCount)))
        .animation(.linear(duration: 0.4), value: model.nothingToReadCount)
        .onTapGesture {
            KeyClick.shared.play(down: true)
            playPause()
        }
        .contextMenu {
            if speech.state != .idle {
                Button("Stop", systemImage: "stop.fill", action: model.stop)
            }
            Button(model.bigLight ? "Turn Off the Speaker Light" : "Light Up the Speaker While Reading",
                   systemImage: "lightbulb") { model.bigLight.toggle() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speaker")
        .accessibilityValue(accessibilityState)
        .accessibilityHint(model.hasReadingText ? "Plays or pauses the reading" : "Copy some text, then use Paste")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { playPause() }
    }

    /// One line under the speaker: the words being read, or what to do next.
    @ViewBuilder private func nowReading(_ style: ReadingStyle) -> some View {
        Group {
            if model.aiWorking != nil {
                Text("Claude is thinking…")
            } else if let answer = model.answer {
                HStack(spacing: 8) {
                    Text("\(answer.preset.answerTitle) by Claude")
                    Button("Back to My Text") { model.closeAnswer() }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            } else if let snippet = currentSnippet {
                Text(snippet)
            } else if model.hasText {
                Text(model.nowPlayingTitle + "…")
            } else {
                Text("Copy text in any app, then press Paste")
            }
        }
        .font(.callout)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .foregroundStyle(dark ? Color.white.opacity(0.75) : Color.black.opacity(0.6))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 44)
        .animation(nil, value: speech.spokenRange?.location)
    }

    /// A few words around the one being spoken.
    private var currentSnippet: AttributedString? {
        guard let range = speech.spokenRange else { return nil }
        let ns = model.readingText as NSString
        guard NSMaxRange(range) <= ns.length else { return nil }
        let start = max(0, range.location - 28), end = min(ns.length, NSMaxRange(range) + 28)
        let before = ns.substring(with: NSRange(location: start, length: range.location - start))
        let word = ns.substring(with: range)
        let after = ns.substring(with: NSRange(location: NSMaxRange(range), length: end - NSMaxRange(range)))
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ") }
        var result = AttributedString((start > 0 ? "…" : "") + clean(before))
        var spoken = AttributedString(clean(word))
        spoken.foregroundColor = dark ? .white : .black
        spoken.font = .callout.weight(.bold)
        result += spoken
        result += AttributedString(clean(after) + (end < ns.length ? "…" : ""))
        return result
    }

    private func textPanel(_ style: ReadingStyle) -> some View {
        Group {
            if model.hasReadingText {
                ReadAlongText(paragraphs: model.shownParagraphs, spokenRange: speech.spokenRange, style: style) {
                    model.read(from: $0)
                }
            } else {
                ContentUnavailableView("Nothing to read yet", systemImage: "doc.on.clipboard",
                                       description: Text("Copy text in any app, then press Paste."))
                    .foregroundStyle(style.textColor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(style.backgroundColor)
    }

    private var grilleMode: SpeakerGrille.Mode {
        if model.aiWorking != nil { return .thinking }
        switch speech.state {
        case .speaking: return .speaking
        case .paused: return .paused
        case .idle: return .idle
        }
    }

    private func activeColor(_ style: ReadingStyle) -> Color {
        switch model.effectiveTheme {
        case .highContrast, .yellowOnBlack: style.textColor
        default: .accentColor
        }
    }

    private var accessibilityState: String {
        if model.aiWorking != nil { return "Claude is thinking" }
        switch speech.state {
        case .speaking: return "Reading"
        case .paused: return "Paused"
        case .idle: return model.hasReadingText ? "Ready" : "Nothing to read yet"
        }
    }

    private func playPause() {
        model.playPause()
    }
}

/// The Paste key: Apple's own paste button (so iOS doesn't ask "Allow Paste?"
/// every time), set into a key cap so it sits in the tray with the others.
struct PasteKey: View {
    let paste: (String) -> Void

    var body: some View {
        ZStack {
            KeyCap(down: false)
            PasteButton(payloadType: String.self) { strings in
                let text = strings.joined(separator: "\n\n")
                Task { @MainActor in paste(text) }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.roundedRectangle(radius: 6))
            .tint(Color(white: 0.86))
            // An icon in a fixed-size key: it mustn't grow out of the tray with
            // large text sizes (the other keys' icons don't either).
            .dynamicTypeSize(.large)
        }
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
        .accessibilityElement(children: .contain)
    }
}
