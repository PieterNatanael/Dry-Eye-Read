//
//  SpeakerTab.swift
//  Just Tell Me
//
//  Tab 1: a little radio you work with one thumb. Tap the speaker to play or
//  pause; keys for Paste, Play, Stop and Loop; 1, 2 and 3 ask Claude; two
//  knobs beside the speaker set the volume and the speed. An amber
//  display above the keys, as on the Mac, says what's happening and names a
//  key as you press it. Under the keys, the switch to the other tabs, then
//  the name. On iPad the text sits
//  next to it. On an open iPhone Duo the radio and the text each take one
//  half, split at the fold.
//

import SwiftUI
import AVFoundation

struct SpeakerTab: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var speech: SpeechReader
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var lastWord = Date.distantPast
    /// The key or knob the display names for a moment, after it's pressed or turned.
    @State private var named: Named?
    @State private var clearNamed: Task<Void, Never>?
    /// True on a foldable iPhone (iPhone Duo), where the inner screen folds down the middle.
    @State private var hasHinge = false

    enum Named: Equatable {
        case play, pause, stop, loop, back, ai(AIPreset), volume, speed
    }

    /// The radio's own color (Settings › Speaker color), not the system's light or dark.
    private var color: SpeakerColor { model.effectiveSpeakerColor }
    private var dark: Bool { color.isDark }

    var body: some View {
        let style = model.style
        GeometryReader { geometry in
            // Radio and text side by side need room both ways: a big iPhone on
            // its side (Plus, Pro Max) is wide but too short for the radio.
            let roomy = sizeClass == .regular && verticalSizeClass != .compact
                && geometry.size.width > 700
            Group {
                if roomy && hasHinge && geometry.size.width > geometry.size.height {
                    foldSplit(style, geometry: geometry)
                } else if roomy {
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
        .background(HingeReader(hasHinge: $hasHinge))
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)     // TabSwitch, in the radio, instead
        .onChange(of: speech.spokenRange?.location) { lastWord = .now }
        .environment(\.keyPressReport) { keyPressed($0) }
        .onChange(of: model.volume) { name(.volume, for: 1.5) }
        .onChange(of: model.speed) { name(.speed, for: 1.5) }
    }

    /// iPhone Duo open: the radio on the left half, the text on the right half,
    /// so nothing sits across the fold down the middle of the screen. The fold is
    /// the middle of the whole screen, so the safe areas (the status bar's strip
    /// at one side) are added back before halving.
    private func foldSplit(_ style: ReadingStyle, geometry: GeometryProxy) -> some View {
        let insets = geometry.safeAreaInsets
        let fold = (insets.leading + geometry.size.width + insets.trailing) / 2 - insets.leading
        let margin: CGFloat = 24
        return HStack(spacing: 0) {
            radio(style, width: min(fold - margin * 2, 440))
                .padding(.horizontal, margin)
                .frame(width: fold)
            textPanel(style)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, margin)
                .frame(width: geometry.size.width - fold)
        }
        .padding(.vertical, margin)
    }

    // MARK: The radio

    private func radio(_ style: ReadingStyle, width: CGFloat) -> some View {
        VStack(spacing: 18) {
            face(style, speakerSize: min(width * 0.58, 250), knobSize: min(56, width * 0.15))

            CabinetGroove(dark: dark)
                .padding(.horizontal, 6)

            keys
        }
        .padding(20)
        .background(Cabinet(color: color))
        .environment(\.colorScheme, color.colorScheme)
        .frame(maxWidth: width)
    }

    /// The radio turned on its side for a phone in landscape.
    private func wideRadio(_ style: ReadingStyle, size: CGSize) -> some View {
        let width = min(size.width - 32, 760)
        let speakerSize = min(size.height - 120, width * 0.28, 220)
        return HStack(alignment: .center, spacing: 20) {
            face(style, speakerSize: max(speakerSize, 90), knobSize: 50)
                .frame(maxWidth: .infinity)
            keys
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .background(Cabinet(color: color))
        .environment(\.colorScheme, color.colorScheme)
        .frame(maxWidth: width)
    }

    /// The speaker, with the volume knob over the speed knob beside it.
    private func face(_ style: ReadingStyle, speakerSize: CGFloat, knobSize: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 8) {
            speaker(style, diameter: speakerSize)
            VStack(spacing: 10) {
                VolumeKnob(volume: $model.volume, dark: dark, size: knobSize)
                speedKnob(size: knobSize)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Speed from 0.5× to 2×, in 0.1× steps, with a long mark at 1×.
    private func speedKnob(size: CGFloat) -> some View {
        let range = ReaderModel.speedRange
        let span = range.upperBound - range.lowerBound
        let steps = Int((span / 0.1).rounded())
        let position = Binding(
            get: { (model.speed - range.lowerBound) / span },
            set: { model.speed = ((range.lowerBound + $0 * span) * 10).rounded() / 10 }
        )
        return VolumeKnob(volume: position, dark: dark, size: size, title: "SPEED", steps: steps,
                          markedStep: Int(((1 - range.lowerBound) / 0.1).rounded())) { _ in
            String(format: "%.1f times", model.speed)
        }
    }

    /// Paste, Play, Stop, Loop, then 1, 2 and 3.
    private var keys: some View {
            VStack(spacing: 10) {
                SpeakerDisplay(line: displayLine)
                    .animation(nil, value: displayLine)
                    .padding(.bottom, 2)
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
                // While Claude's answer is showing, its key stays down (like a
                // radio's preset) and a Back key joins the tray, as on the Mac.
                // Pressing the lit key again also goes back, instead of asking again.
                KeyTray {
                    ForEach(AIPreset.allCases) { preset in
                        let showing = model.answer?.preset == preset
                        TrayKey(number: preset.number, locked: !model.isSupporter,
                                working: model.aiWorking == preset, latched: showing,
                                label: model.isSupporter ? "\(preset.number), \(preset.title)" : "\(preset.number), \(preset.title), for Supporters") {
                            if showing { model.closeAnswer() } else { model.press(preset) }
                        }
                        .disabled(model.aiWorking != nil && model.aiWorking != preset)
                        .contextMenu { ClaudeButtonSetupMenuItem(preset: preset) }
                    }
                    if model.answer != nil {
                        TrayKey(systemImage: "arrow.uturn.backward", label: "Back to My Text") {
                            model.closeAnswer()
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: model.answer != nil)
                TabSwitch()
                    .padding(.top, 4)
                EtchedName(dark: dark)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 4)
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
            SpeakerBody(color: color)
            SpeakerGrille(mode: model.bigLight ? grilleMode : .idle, lastWord: lastWord,
                          hole: color.holeColor,
                          active: activeColor, dark: dark,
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
            if model.answer != nil {
                Button("Back to My Text", systemImage: "arrow.uturn.backward") { model.closeAnswer() }
            }
            if speech.state != .idle {
                Button("Stop", systemImage: "stop.fill", action: model.stop)
            }
            Button(model.bigLight ? "Turn Off the Speaker Light" : "Light Up the Speaker While Reading",
                   systemImage: "lightbulb") { model.bigLight.toggle() }
            Menu("Speaker Color", systemImage: "paintpalette") {
                ForEach(SpeakerColor.allCases) { option in
                    let locked = !option.isFree && !model.isSupporter
                    Button {
                        if locked { model.showingSupporter = true } else { model.speakerColor = option }
                    } label: {
                        if option == color {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(locked ? "\(option.title) (Supporter)" : option.title)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speaker")
        .accessibilityValue(accessibilityState)
        .accessibilityHint(model.hasReadingText ? "Plays or pauses the reading" : "Copy some text, then use Paste")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { playPause() }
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

    /// The ripple: the accent on Black and White, the words' color on LBC's colors.
    private var activeColor: Color {
        color.kind == .original ? .accentColor : color.textColor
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

    // MARK: Display

    private func keyPressed(_ press: KeyPress) {
        let item: Named?
        if let number = press.number {
            item = AIPreset.allCases.first { $0.number == number }.map(Named.ai)
        } else {
            switch press.systemImage {
            case "play.fill": item = .play
            case "pause.fill": item = .pause
            case "stop.fill": item = .stop
            case "repeat": item = .loop
            case "arrow.uturn.backward": item = .back
            default: item = nil
            }
        }
        guard let item else { return }
        if press.pressed {
            clearNamed?.cancel()
            named = item
        } else {
            name(item, for: 2.5)
        }
    }

    /// Shows a name for a while, then goes back to what's happening.
    private func name(_ item: Named, for seconds: Double) {
        named = item
        clearNamed?.cancel()
        clearNamed = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            named = nil
        }
    }

    /// The pressed key, named and explained; otherwise what's happening,
    /// the speed and the voice, as on the Mac.
    private var displayLine: SpeakerDisplay.Line {
        if let named {
            switch named {
            case .play: return .init(symbol: "play.fill", title: "Play", detail: "Read the text aloud")
            case .pause: return .init(symbol: "pause.fill", title: "Pause", detail: "Pause, and carry on later")
            case .stop: return .init(symbol: "stop.fill", title: "Stop", detail: "Stop reading")
            case .loop:
                let state = model.loopEnabled ? "On: reads it again and again" : "Off: reads it once"
                return .init(symbol: "repeat", title: "Loop",
                             detail: model.isSupporter ? state : "Read it again and again · Supporter")
            case .back:
                return .init(symbol: "arrow.uturn.backward", title: "Back", detail: "Leave the answer, back to your text")
            case .ai(let preset):
                var detail = preset.setup.usesCustom ? "Your own key" : preset.meaning
                if !model.isSupporter { detail += " · Supporter" }
                return .init(symbol: "\(preset.number).circle", title: preset.title, detail: detail)
            case .volume:
                return .init(symbol: "speaker.wave.2.fill", title: "Volume  \(Int((model.volume * 100).rounded()))%",
                             detail: "Turn the knob for louder or softer")
            case .speed:
                return .init(symbol: "hare.fill", title: String(format: "Speed  %.1f×", model.speed),
                             detail: "Turn for slower or faster · 1.0× is the long mark")
            }
        }
        let symbol: String, title: String
        if let working = model.aiWorking {
            (symbol, title) = ("\(working.number).circle", working.title + "…")
        } else {
            switch speech.state {
            case .speaking: (symbol, title) = ("play.fill", "Reading")
            case .paused: (symbol, title) = ("pause.fill", "Paused")
            case .idle: (symbol, title) = model.hasReadingText ? ("play", "Ready")
                                                               : ("doc.on.clipboard", "Copy text, then Paste")
            }
        }
        let detail: String
        if model.aiWorking != nil {
            detail = "Claude is working on it"
        } else if let answer = model.answer {
            if let code = answer.language, let voice = model.matchedVoice {
                // Asked in another language: say which, and whose voice reads it.
                let base = code.split(separator: "-").first.map(String.init) ?? code
                let name = Locale.current.localizedString(forLanguageCode: base) ?? code
                detail = "\(answer.preset.answerTitle) in \(name) · \(voice.name)"
            } else {
                detail = "\(answer.preset.answerTitle) from Claude · Back for your text"
            }
        } else {
            // Text in another language names the voice that reads it, and the language.
            let voice = model.matchedVoice.map { SpeechReader.label(for: $0) + " · " + SpeechReader.shortLanguageName($0.language) }
                ?? model.voices.first { $0.identifier == model.effectiveVoiceID }.map(SpeechReader.label(for:))
            detail = [String(format: "%.1f×", model.speed), voice ?? SpeechReader.languageName(model.language)]
                .joined(separator: "  ·  ")
        }
        return .init(symbol: symbol, title: title, detail: detail)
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
            // A dark pill with a white icon, like the black Paste button on the
            // Read tab. (A light tint drew the icon white on the light key, where
            // it vanished once there was something to paste.)
            .tint(Color(white: 0.22))
            .environment(\.colorScheme, .light)
            // An icon in a fixed-size key: it mustn't grow out of the tray with
            // large text sizes (the other keys' icons don't either).
            .dynamicTypeSize(.large)
        }
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
        .accessibilityElement(children: .contain)
    }
}

/// Says whether the screen has a hinge (iPhone Duo), using UIKit's hinge
/// interaction from iOS 27.1. On every other device, and before 27.1, it stays false.
private struct HingeReader: UIViewRepresentable {
    @Binding var hasHinge: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let binding = $hasHinge
            view.addInteraction(UIHingeInteraction { _, update in
                let present = update.hinge != nil
                if binding.wrappedValue != present { binding.wrappedValue = present }
            })
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
