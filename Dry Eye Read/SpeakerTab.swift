//
//  SpeakerTab.swift
//  Just Tell Me
//
//  Tab 1: a little radio you work with one thumb. Tap the speaker to play or
//  pause; keys for Paste, Play, Stop and Loop; 1, 2 and 3 ask Claude; the knob
//  sets the volume (speed is in Settings and on the Listen tab). The name sits
//  at the bottom. On iPad the text sits next to it.
//

import SwiftUI

struct SpeakerTab: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var speech: SpeechReader
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var lastWord = Date.distantPast

    /// The radio's own color (Settings › Speaker color), not the system's light or dark.
    private var color: SpeakerColor { model.effectiveSpeakerColor }
    private var dark: Bool { color.isDark }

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
            face(style, speakerSize: max(speakerSize, 90), knobSize: 56)
                .frame(maxWidth: .infinity)
            keys
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .background(Cabinet(color: color))
        .environment(\.colorScheme, color.colorScheme)
        .frame(maxWidth: width)
    }

    /// The speaker and the volume knob.
    private func face(_ style: ReadingStyle, speakerSize: CGFloat, knobSize: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 8) {
            speaker(style, diameter: speakerSize)
            VolumeKnob(volume: $model.volume, dark: dark, size: knobSize)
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
