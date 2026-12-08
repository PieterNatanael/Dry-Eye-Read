//
//  ListenTab.swift
//  Just Tell Me
//
//  Tab 2: the whole text, read aloud with the spoken word highlighted, plus
//  every control: Play, Stop, Loop, Save Audio, the Claude buttons and speed.
//  Language, voice and looks are in Settings (the slider button).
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
                        // The keys sit in one row; past this size they'd run off the screen.
                        // (The text above has its own size setting.)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(maxWidth: 640)       // iPad: not a screen-wide Play button
                        .padding(.horizontal, 16)
                        .padding(.vertical, verticalSizeClass == .compact ? 8 : 12)
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                }
            }
            .navigationTitle("Listen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.joined(separator: "\n\n")
                        Task { @MainActor in model.readNewText(text, from: "paste") }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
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

    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            // iPhone on its side: two rows, so the text keeps most of the screen.
            VStack(spacing: 8) {
                HStack(spacing: 16) {
                    playbackRow.controlSize(.regular)
                    speedRow.frame(maxWidth: 280)
                }
                ViewThatFits(in: .horizontal) {
                    aiRow(.subheadline.weight(.medium))
                    aiRow(.footnote.weight(.medium))
                }
                .controlSize(.small)
            }
        } else {
            VStack(spacing: 12) {
                playbackRow.controlSize(.large)
                ViewThatFits(in: .horizontal) {
                    aiRow(.subheadline.weight(.medium))
                    aiRow(.footnote.weight(.medium))
                }
                .controlSize(.regular)
                speedRow
            }
        }
    }

    /// Play, Stop, Loop and Save Audio.
    private var playbackRow: some View {
            HStack(spacing: 10) {
                Button(action: model.playPause) {
                    Label(speech.state == .speaking ? "Pause" : (speech.state == .paused ? "Resume" : "Play"),
                          systemImage: speech.state == .speaking ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.hasReadingText)

                Button("Stop", systemImage: "stop.fill", action: model.stop)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .disabled(speech.state == .idle)

                Button {
                    if model.isSupporter { model.loopEnabled.toggle() } else { model.showingSupporter = true }
                } label: {
                    Label(model.isSupporter ? "Loop" : "Loop, for Supporters",
                          systemImage: "repeat")
                }
                .labelStyle(.iconOnly)
                .overlay(alignment: .topTrailing) {
                    if !model.isSupporter {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .padding(5)
                            .allowsHitTesting(false)
                    }
                }
                .buttonStyle(.bordered)
                .tint(model.loopActive ? .accentColor : nil)
                .accessibilityValue(model.loopActive ? "On" : "Off")

                Button {
                    if model.isSupporter { model.saveAudio() } else { model.showingSupporter = true }
                } label: {
                    Label(model.isSupporter ? "Save Audio" : "Save Audio, for Supporters",
                          systemImage: "square.and.arrow.down")
                }
                .labelStyle(.iconOnly)
                .overlay(alignment: .topTrailing) {
                    if !model.isSupporter {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .padding(5)
                            .allowsHitTesting(false)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!model.hasReadingText || model.exporter.isWorking)
            }
    }

    /// Tortoise, slider, hare and the speed.
    private var speedRow: some View {
            HStack(spacing: 10) {
                Image(systemName: "tortoise")
                    .foregroundStyle(.secondary)
                Slider(value: $model.speed, in: ReaderModel.speedRange, step: 0.1)
                    .accessibilityLabel("Speed")
                    .accessibilityValue(String(format: "%.1f times", model.speed))
                Image(systemName: "hare")
                    .foregroundStyle(.secondary)
                Text(String(format: "%.1f×", model.speed))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 40, alignment: .trailing)
                    .accessibilityHidden(true)
            }
    }

    /// 1, 2 and 3. All three labels share one size: smaller together on narrow phones.
    private func aiRow(_ font: Font) -> some View {
        EqualWidthRow(spacing: 8) {
            ForEach(AIPreset.allCases) { preset in
                Button { model.press(preset) } label: {
                    HStack(spacing: 4) {
                        if model.aiWorking == preset {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: preset.systemImage)
                        }
                        Text(preset.shortTitle)
                            .lineLimit(1)
                    }
                    .font(font)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(maxWidth: .infinity)
                }
                .overlay(alignment: .topTrailing) {
                    if !model.isSupporter {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .padding(5)
                            .allowsHitTesting(false)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!model.hasText || model.aiWorking != nil)
                .accessibilityLabel(model.isSupporter ? "\(preset.number), \(preset.title)" : "\(preset.number), \(preset.title), for Supporters")
            }
        }
    }
}

/// Buttons side by side, all as wide as the widest one needs, so ViewThatFits
/// can tell when a label would be cut off.
struct EqualWidthRow: Layout {
    var spacing: CGFloat = 8

    private func widest(_ subviews: Subviews) -> CGSize {
        subviews.reduce(.zero) { size, view in
            let ideal = view.sizeThatFits(.unspecified)
            return CGSize(width: max(size.width, ideal.width), height: max(size.height, ideal.height))
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let cell = widest(subviews)
        let needed = cell.width * CGFloat(subviews.count) + gaps
        return CGSize(width: max(needed, proposal.width ?? needed), height: cell.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let width = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        let height = widest(subviews).height
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (width + spacing), y: bounds.minY),
                       proposal: ProposedViewSize(width: width, height: height))
        }
    }
}

extension AIPreset {
    /// Fits three across an iPhone.
    var shortTitle: String {
        switch self {
        case .summary: "Summary"
        case .simple: "Simply"
        case .crucial: "Matters"
        }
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
