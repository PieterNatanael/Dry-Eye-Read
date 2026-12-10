//
//  ReadTab.swift
//  Just Tell Me
//
//  Tab 3: reading with your eyes, no sound at all. Big, comfortable text, as
//  in the original Dry Eye Read: paste or type, then make it as large as you
//  like (turn the knob, or pinch). An optional reading line keeps your place.
//

import SwiftUI

struct ReadTab: View {
    @EnvironmentObject private var model: ReaderModel
    @State private var showingLooks = false
    @State private var pinchStart: Double?
    @FocusState private var editing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        let style = model.style
        NavigationStack {
            VStack(spacing: 0) {
                ComfortTextEditor(text: $model.text, style: style, placeholder: "Paste or type text here to read it in big, comfortable letters",
                                  snapLineAt: model.readingLine && !editing ? ReadingLine.position : nil,
                                  tidyPastes: model.autoTidy)
                    .focused($editing)
                    .overlay(alignment: .top) {
                        if model.readingLine && model.hasText && !editing {
                            ReadingLine(style: style)
                        }
                    }
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let start = pinchStart ?? model.fontSize
                                pinchStart = start
                                let size = (start * value.magnification / 2).rounded() * 2
                                model.fontSize = min(max(size, ReaderModel.fontSizeRange.lowerBound),
                                                     ReaderModel.fontSizeRange.upperBound)
                            }
                            .onEnded { _ in pinchStart = nil }
                    )

                if !editing {
                    Divider()
                    controls
                        .frame(maxWidth: verticalSizeClass == .compact ? 900 : 640)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity)
                        .background { ControlsBackdrop(color: model.effectiveSpeakerColor).ignoresSafeArea(edges: [.bottom, .horizontal]) }
                }
            }
            .background(style.backgroundColor)
            .toolbar(.hidden, for: .tabBar)     // TabSwitch, under the size knob, instead
            .navigationTitle("Read")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Paste here only shows the text: this tab never makes a sound.
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.joined(separator: "\n\n")
                        Task { @MainActor in model.replaceText(text) }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .tint(.black)                   // black, with white words
                    .background(Capsule().strokeBorder(Color.white.opacity(0.35)).padding(-1))  // seen on a dark bar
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
                        Button("Text and Colors", systemImage: "textformat.size") { showingLooks = true }
                    }
                }
            }
            .sheet(isPresented: $showingLooks) {
                NavigationStack {
                    Form {
                        Section {
                            Toggle("Reading line", isOn: $model.readingLine)
                        } footer: {
                            Text("A soft band across the screen. Scroll the text through it to keep your place.")
                        }
                        AppearanceSettings()
                    }
                    .navigationTitle("Text and Colors")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingLooks = false }
                        }
                    }
                }
                .supporterSheet(.looks)
                // At the accessibility text sizes half a screen shows one row: open it full.
                .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
            }
        }
    }

    /// The knobs over the tab switch; an iPhone on its side puts them in one
    /// row, so the text keeps most of the screen.
    @ViewBuilder
    private var controls: some View {
        if verticalSizeClass == .compact {
            HStack(spacing: 24) {
                sizeBar
                TabSwitch()
                    .frame(maxWidth: 340)
            }
        } else {
            VStack(spacing: 6) {
                sizeBar
                TabSwitch()
            }
        }
    }

    /// Three knobs like the Speaker tab's: line spacing, text size in the
    /// middle (the main one, a little bigger), and the page's colors.
    private var sizeBar: some View {
        // On Black and White the bar is the system's; otherwise the speaker color.
        // Glass and Ice are mostly see-through, so they look dark in dark mode.
        let color = model.effectiveSpeakerColor
        let dark = color.kind == .original || color.liquid ? colorScheme == .dark : color.isDark
        return HStack(alignment: .top, spacing: 18) {
            spacingKnob(dark: dark)
                .padding(.top, 8)               // the titles line up with the bigger knob's
                .frame(maxWidth: .infinity)
            sizeKnob(dark: dark)
            pageKnob(dark: dark)
                .padding(.top, 8)
                .frame(maxWidth: .infinity)
        }
    }

    private func sizeKnob(dark: Bool) -> some View {
        let range = ReaderModel.fontSizeRange
        let span = range.upperBound - range.lowerBound
        let position = Binding(
            get: { (model.fontSize - range.lowerBound) / span },
            set: { model.fontSize = range.lowerBound + ($0 * span / 2).rounded() * 2 }
        )
        return VolumeKnob(volume: position, dark: dark, size: 52, title: "TEXT SIZE",
                          steps: Int(span / 2), spoken: { _ in "\(Int(model.fontSize)) points" })
    }

    /// Normal, Relaxed, Extra: the same setting as in Text and Colors.
    private func spacingKnob(dark: Bool) -> some View {
        let options = LineSpacing.allCases
        let last = Double(options.count - 1)
        let position = Binding(
            get: { Double(options.firstIndex(of: model.lineSpacing) ?? 0) / last },
            set: { model.lineSpacing = options[Int(($0 * last).rounded())] }
        )
        return VolumeKnob(volume: position, dark: dark, size: 44, title: "SPACING",
                          steps: options.count - 1, markedStep: -1,
                          spoken: { _ in "\(model.lineSpacing.title) line spacing" })
    }

    /// The reading themes. Without Supporter it only clicks through the free
    /// ones, so it never lands on a locked page; the rest are in Text and Colors.
    private func pageKnob(dark: Bool) -> some View {
        let options = ReadingTheme.allCases.filter { model.isSupporter || $0.isFree }
        let last = Double(max(options.count - 1, 1))
        let current = model.effectiveTheme
        let position = Binding(
            get: { Double(options.firstIndex(of: current) ?? 0) / last },
            set: { model.theme = options[Int(($0 * last).rounded())] }
        )
        return VolumeKnob(volume: position, dark: dark, size: 44, title: "PAGE",
                          steps: options.count - 1, markedStep: -1,
                          spoken: { _ in "\(current.title) page" })
    }
}

/// A soft band a third of the way down the screen, one line tall, to read
/// through as the text scrolls under it. It doesn't take touches.
private struct ReadingLine: View {
    static let position = 0.3
    let style: ReadingStyle

    var body: some View {
        GeometryReader { geometry in
            let height = style.uiFont.lineHeight + style.lineGap + 8
            Rectangle()
                .fill(style.highlightColor.opacity(0.45))
                .frame(height: height)
                .overlay(alignment: .top) { Rectangle().fill(style.textColor.opacity(0.25)).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(style.textColor.opacity(0.25)).frame(height: 1) }
                .offset(y: geometry.size.height * Self.position)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Tidy Up in the Listen and Read toolbars: shows up only when the text has
/// Bible footnotes and verse numbers or ChatGPT's ** and # signs. After a tap
/// it turns into Original, which puts the pasted text back. Hold it for the
/// Auto Tidy switch. On the Listen tab, while Claude's answer is showing, this
/// spot is Back instead (Tidy has nothing to do then).
struct TidyButton: View {
    @EnvironmentObject private var model: ReaderModel
    /// The Listen tab, where Claude's answer shows.
    var backDuringAnswer = false

    var body: some View {
        if backDuringAnswer, model.answer != nil {
            Button("Back to My Text", systemImage: "arrow.uturn.backward") { model.closeAnswer() }
                .accessibilityHint("Closes Claude's answer and shows your own text")
        } else if model.answer == nil, model.untidiedText != nil || model.canTidy {
            let showingTidied = model.untidiedText != nil
            Menu {
                Toggle("Tidy Pasted Text Automatically", isOn: $model.autoTidy)
            } label: {
                Label(showingTidied ? "Original" : "Tidy Up",
                      systemImage: showingTidied ? "doc.plaintext" : "wand.and.stars")
            } primaryAction: {
                model.toggleTidy()
            }
            .accessibilityHint(showingTidied ? "Puts back the text as you pasted it"
                                             : "Removes footnote letters and formatting signs")
        }
    }
}
