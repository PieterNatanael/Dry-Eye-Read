//
//  ListenTab.swift
//  Just Tell Me
//
//  Tab 2: the whole text, read aloud with the spoken word highlighted, with
//  the radio's keys below: Paste, Play, Stop, Loop, Save Audio, Share, and 1, 2, 3
//  for Claude. Speed, language, voice and looks are in Settings (the slider
//  button), which also explains 1, 2 and 3.
//  A few seconds into reading, the keys, the top bar and the tab bar slide
//  away so more of the text shows; a tap anywhere brings them back.
//

import SwiftUI

struct ListenTab: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var speech: SpeechReader
    @State private var showingSettings = false
    @FocusState private var editing: Bool
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The keys and bars are away while reading (`hideControlsSoon`).
    @State private var controlsHidden = false
    /// Bumped by each tap, to restart the wait before they go again.
    @State private var wakeCount = 0

    /// How long reading runs before the keys and bars go.
    private static let hideAfter: Duration = .seconds(4.5)

    var body: some View {
        let style = model.style
        NavigationStack {
            VStack(spacing: 0) {
                if let answer = model.answer {
                    AnswerHeader(answer: answer, style: style, copy: model.copyAnswer, close: model.closeAnswer)
                        .simultaneousGesture(wakeTap)
                    Divider()
                }
                Group {
                    if model.answer != nil || speech.state != .idle {
                        // While the keys are away, a tap only brings them back
                        // (it doesn't jump the reading to the tapped paragraph).
                        ReadAlongText(paragraphs: model.shownParagraphs, spokenRange: speech.spokenRange, style: style,
                                      jump: controlsHidden ? nil : { model.read(from: $0) })
                    } else {
                        ComfortTextEditor(text: $model.text, style: style, tidyPastes: model.autoTidy)
                            .focused($editing)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(style.backgroundColor)
                .simultaneousGesture(wakeTap)

                if !editing && !controlsHidden {
                    Divider()
                    controls
                        .frame(maxWidth: 640)       // iPad: not screen-wide keys
                        .padding(.horizontal, 16)
                        .padding(.vertical, verticalSizeClass == .compact ? 8 : 12)
                        .frame(maxWidth: .infinity)
                        .background { ControlsBackdrop(color: model.effectiveSpeakerColor).ignoresSafeArea(edges: [.bottom, .horizontal]) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // Any tap, on the text or on a key, brings the keys back or restarts
            // the wait, so they never slide away under a finger. Not over the
            // Paste key: iOS ignores taps on Apple's Paste button when another
            // gesture covers it, so wakeTap sits on the text and each other key.
            .toolbar(controlsHidden ? .hidden : .automatic, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)     // TabSwitch, under the keys, instead
            .task(id: HideTimer(speaking: speech.state == .speaking, wake: wakeCount)) { await hideControlsSoon() }
            .onChange(of: speech.state) { _, state in
                if state != .speaking { showControls() }
            }
            // A sheet or alert over the screen: keep the keys there for after,
            // and start the wait again once it's gone.
            .onChange(of: somethingOnTop) { showControls() }
            .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
                showControls()
            }
            .onDisappear { controlsHidden = false }
            .navigationTitle("Listen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if editing {
                        Button("Done") { editing = false }
                            .fontWeight(.semibold)
                    } else {
                        TidyButton(backDuringAnswer: true)
                        if model.hasText {
                            Button("Clear", systemImage: "trash") { model.clearText() }
                        }
                        Button("Settings", systemImage: "slider.horizontal.3") { showingSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    private struct HideTimer: Equatable {
        let speaking: Bool
        let wake: Int
    }

    /// While reading, waits a few seconds, then lets the keys and bars go.
    /// Not with VoiceOver, which needs the keys where they are.
    private func hideControlsSoon() async {
        guard speech.state == .speaking, !controlsHidden, !UIAccessibility.isVoiceOverRunning else { return }
        try? await Task.sleep(for: Self.hideAfter)
        guard !Task.isCancelled, speech.state == .speaking, model.aiWorking == nil, !somethingOnTop,
              !UIAccessibility.isVoiceOverRunning else { return }
        withAnimation(.easeInOut(duration: 0.35)) { controlsHidden = true }
    }

    /// Settings, the Supporter screen, Save as Audio or the voice alert is up.
    private var somethingOnTop: Bool {
        showingSettings || model.showingSupporter || model.exporter.state != .idle || speech.voiceFailed
            || model.editingClaudeButton != nil
    }

    /// A tap that wakes the keys, for everything but the Paste key (see body).
    private var wakeTap: some Gesture {
        TapGesture().onEnded { showControls() }
    }

    /// Brings the keys and bars back; while reading they go again later.
    private func showControls() {
        if controlsHidden {
            withAnimation(.easeInOut(duration: 0.25)) { controlsHidden = false }
        }
        wakeCount += 1
    }

    /// The radio's keys, as on the Speaker tab, plus Save Audio and Share.
    /// Speed is in Settings.
    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            // iPhone on its side: one row of keys, so the text keeps most of the screen.
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    playbackKeys
                    aiKeys
                }
                TabSwitch()
            }
        } else {
            VStack(spacing: 10) {
                playbackKeys
                aiKeys
                TabSwitch()
            }
        }
    }

    /// Paste, Play, Stop, Loop, Save Audio and Share.
    private var playbackKeys: some View {
        KeyTray {
            PasteKey { text in
                showControls()
                model.readNewText(text, from: "paste")
            }
            Group {
                TrayKey(systemImage: speech.state == .speaking ? "pause.fill" : "play.fill",
                        latched: speech.state == .speaking,
                        label: speech.state == .speaking ? "Pause" : (speech.state == .paused ? "Resume" : "Play")) {
                    model.playPause()
                }
                TrayKey(systemImage: "stop.fill", label: "Stop") { model.stop() }
                    .disabled(speech.state == .idle)
                TrayKey(systemImage: "repeat", latched: model.loopActive,
                        label: model.isSupporter ? (model.loopEnabled ? "Loop on" : "Loop off") : "Loop, for Supporters") {
                    if model.isSupporter { model.loopEnabled.toggle() } else { model.showingSupporter = true }
                }
                .overlay(alignment: .topTrailing) { if !model.isSupporter { lockBadge } }
                TrayKey(systemImage: "square.and.arrow.down",
                        label: model.isSupporter ? "Save as audio" : "Save as audio, for Supporters") {
                    if model.isSupporter { model.saveAudio() } else { model.showingSupporter = true }
                }
                .overlay(alignment: .topTrailing) { if !model.isSupporter { lockBadge } }
                .disabled(!model.hasReadingText || model.exporter.isWorking)
                ShareKey(text: model.readingText)
                    .disabled(!model.hasReadingText)
            }
            .simultaneousGesture(wakeTap)
        }
    }

    /// 1, 2 and 3 ask Claude (Settings explains them).
    private var aiKeys: some View {
        KeyTray {
            ForEach(AIPreset.allCases) { preset in
                TrayKey(number: preset.number, locked: !model.isSupporter,
                        working: model.aiWorking == preset,
                        label: model.isSupporter ? "\(preset.number), \(preset.title)" : "\(preset.number), \(preset.title), for Supporters") {
                    model.press(preset)
                }
                .disabled(model.aiWorking != nil && model.aiWorking != preset)
                .contextMenu { ClaudeButtonSetupMenuItem(preset: preset) }
            }
        }
        .simultaneousGesture(wakeTap)
    }

    private var lockBadge: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color(white: 0.4))
            .padding(5)
            .allowsHitTesting(false)
    }
}

/// The Share key: the text being read (or Claude's answer), to Messages, Mail,
/// Notes and the rest, set into a key cap like the others.
struct ShareKey: View {
    let text: String
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ShareLink(item: text) {
            ZStack {
                KeyCap(down: false)
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(white: 0.22))
                    .opacity(isEnabled ? 1 : 0.3)
                    .offset(y: -1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { KeyClick.shared.play(down: true) })
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
        .accessibilityLabel("Share the text")
    }
}

/// Above Claude's answer: what it is, a reminder that it can be wrong, and
/// the way back to the person's own text.
struct AnswerHeader: View {
    let answer: AIAnswer
    let style: ReadingStyle
    let copy: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: answer.preset.systemImage)
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(answer.preset.answerTitle)
                        .font(.headline)
                        .foregroundStyle(style.textColor)
                    Text("Made by Claude from your text. It can make mistakes.")
                        .font(.footnote)
                        .foregroundStyle(style.textColor.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button("Back to My Text", systemImage: "arrow.uturn.backward", action: close)
                    .buttonStyle(.borderedProminent)
                Button("Copy", systemImage: "doc.on.doc", action: copy)
                    .buttonStyle(.bordered)
                Spacer(minLength: 0)
                if let remaining = answer.remaining, remaining <= 30 {
                    Text("\(remaining) left this month")
                        .font(.footnote)
                        .foregroundStyle(style.textColor.opacity(0.7))
                }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background { ZStack { style.backgroundColor; Color.accentColor.opacity(0.1) } }
    }
}
