//
//  ListenTab.swift
//  Just Tell Me
//
//  Tab 2: the whole text, read aloud with the spoken word highlighted, with
//  the radio's keys below: Paste, Play, Stop, Loop, Save Audio, Share, and 1, 2, 3
//  for Claude. Speed, language, voice and looks are in Settings (the slider
//  button), which also explains 1, 2 and 3.
//

import SwiftUI

struct ListenTab: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var speech: SpeechReader
    @State private var showingSettings = false
    @FocusState private var editing: Bool
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        let style = model.style
        NavigationStack {
            VStack(spacing: 0) {
                if let answer = model.answer {
                    AnswerHeader(answer: answer, style: style, copy: model.copyAnswer, close: model.closeAnswer)
                    Divider()
                }
                Group {
                    if model.answer != nil || speech.state != .idle {
                        ReadAlongText(paragraphs: model.shownParagraphs, spokenRange: speech.spokenRange, style: style) {
                            model.read(from: $0)
                        }
                    } else {
                        ComfortTextEditor(text: $model.text, style: style, tidyPastes: model.autoTidy)
                            .focused($editing)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(style.backgroundColor)

                if !editing {
                    Divider()
                    controls
                        .frame(maxWidth: 640)       // iPad: not screen-wide keys
                        .padding(.horizontal, 16)
                        .padding(.vertical, verticalSizeClass == .compact ? 8 : 12)
                        .frame(maxWidth: .infinity)
                        .background { ControlsBackdrop(color: model.effectiveSpeakerColor) }
                }
            }
            .navigationTitle("Listen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if editing {
                        Button("Done") { editing = false }
                            .fontWeight(.semibold)
                    } else {
                        TidyButton()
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

    /// The radio's keys, as on the Speaker tab, plus Save Audio and Share.
    /// Speed is in Settings.
    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            // iPhone on its side: one row, so the text keeps most of the screen.
            HStack(spacing: 10) {
                playbackKeys
                aiKeys
            }
        } else {
            VStack(spacing: 10) {
                playbackKeys
                aiKeys
            }
        }
    }

    /// Paste, Play, Stop, Loop, Save Audio and Share.
    private var playbackKeys: some View {
        KeyTray {
            PasteKey { text in model.readNewText(text, from: "paste") }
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
            }
        }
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
