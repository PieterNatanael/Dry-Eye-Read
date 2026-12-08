//
//  ReadTab.swift
//  Just Tell Me
//
//  Tab 3: reading with your eyes, no sound at all. Big, comfortable text, as
//  in the original Dry Eye Read: paste or type, then make it as large as you
//  like (slider or pinch). An optional reading line keeps your place.
//

import SwiftUI

struct ReadTab: View {
    @EnvironmentObject private var model: ReaderModel
    @State private var showingLooks = false
    @State private var pinchStart: Double?
    @FocusState private var editing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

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
                    sizeBar
                        .frame(maxWidth: 640)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                }
            }
            .background(style.backgroundColor)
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

    private var sizeBar: some View {
        HStack(spacing: 14) {
            Button {
                model.fontSize = max(model.fontSize - 4, ReaderModel.fontSizeRange.lowerBound)
            } label: {
                Image(systemName: "textformat.size.smaller").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Smaller text")
            Slider(value: $model.fontSize, in: ReaderModel.fontSizeRange, step: 2)
                .accessibilityLabel("Text size")
                .accessibilityValue("\(Int(model.fontSize)) points")
            Button {
                model.fontSize = min(model.fontSize + 4, ReaderModel.fontSizeRange.upperBound)
            } label: {
                Image(systemName: "textformat.size.larger").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Bigger text")
        }
        .font(.title3)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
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
/// Auto Tidy switch.
struct TidyButton: View {
    @EnvironmentObject private var model: ReaderModel

    var body: some View {
        if model.answer == nil, model.untidiedText != nil || model.canTidy {
            let showingTidied = model.untidiedText != nil
            Menu {
                Toggle("Tidy Pasted Text Automatically", isOn: $model.autoTidy)
            } label: {
                Label(showingTidied ? "Original" : "Tidy Up",
                      systemImage: showingTidied ? "arrow.uturn.backward" : "wand.and.stars")
            } primaryAction: {
                model.toggleTidy()
            }
            .accessibilityHint(showingTidied ? "Puts back the text as you pasted it"
                                             : "Removes footnote letters and formatting signs")
        }
    }
}
