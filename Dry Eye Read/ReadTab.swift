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
                    VStack(spacing: 6) {
                        sizeBar
                        TabSwitch()
                    }
                        .frame(maxWidth: 640)
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity)
                        .background { ControlsBackdrop(color: model.effectiveSpeakerColor).ignoresSafeArea(edges: .bottom) }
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

    /// A knob like the Speaker tab's volume, turned for text size, with
    /// a small and a big A either side, cut in like "JUST TELL ME" on the
    /// Speaker tab, for bigger steps.
    private var sizeBar: some View {
        let range = ReaderModel.fontSizeRange
        let span = range.upperBound - range.lowerBound
        // On Black and White the bar is the system's; otherwise the speaker color.
        // Glass and Ice are mostly see-through, so they look dark in dark mode.
        let color = model.effectiveSpeakerColor
        let dark = color.kind == .original || color.liquid ? colorScheme == .dark : color.isDark
        let position = Binding(
            get: { (model.fontSize - range.lowerBound) / span },
            set: { model.fontSize = range.lowerBound + ($0 * span / 2).rounded() * 2 }
        )
        return HStack(spacing: 28) {
            Button {
                model.fontSize = max(model.fontSize - 4, range.lowerBound)
            } label: {
                EtchedText(text: "A", size: 17, dark: dark).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Smaller text")
            VolumeKnob(volume: position, dark: dark, size: 52, title: "TEXT SIZE",
                       steps: Int(span / 2)) { _ in "\(Int(model.fontSize)) points" }
            Button {
                model.fontSize = min(model.fontSize + 4, range.upperBound)
            } label: {
                EtchedText(text: "A", size: 30, dark: dark).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Bigger text")
        }
        .buttonStyle(.plain)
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
