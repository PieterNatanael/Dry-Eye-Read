//
//  ReadingStyle.swift
//  Just Tell Me
//
//  Reading comfort (always free): color themes for dry, tired or low-vision
//  eyes, font, boldness, line and letter spacing. One ReadingStyle value drives
//  the editor and the read-along views so they always look the same.
//

import SwiftUI
import UIKit

// MARK: - Options

enum ReadingTheme: String, CaseIterable, Identifiable {
    case system, soft, warm, night, highContrast, yellowOnBlack
    var id: String { rawValue }

    /// Standard and Soft (the original Dry Eye Mode) are free; the rest are for Supporters.
    var isFree: Bool { self == .system || self == .soft }

    var title: String {
        switch self {
        case .system: "Standard"
        case .soft: "Soft"
        case .warm: "Warm"
        case .night: "Night"
        case .highContrast: "High Contrast"
        case .yellowOnBlack: "Yellow on Black"
        }
    }

    var help: String {
        switch self {
        case .system: "Follows your iPhone's light or dark mode"
        case .soft: "Gray text, gentle on dry eyes (the original Dry Eye Mode)"
        case .warm: "Paper colors with less blue light"
        case .night: "Dim and warm for reading in the dark"
        case .highContrast: "White on black for low vision"
        case .yellowOnBlack: "Yellow on black, preferred by many low-vision readers"
        }
    }

    var background: UIColor {
        switch self {
        case .system, .soft: .systemBackground
        case .warm: UIColor(red: 0.96, green: 0.93, blue: 0.85, alpha: 1)
        case .night: UIColor(red: 0.11, green: 0.10, blue: 0.09, alpha: 1)
        case .highContrast, .yellowOnBlack: .black
        }
    }

    var text: UIColor {
        switch self {
        case .system: .label
        case .soft: UIColor(white: 0.57, alpha: 1)
        case .warm: UIColor(red: 0.29, green: 0.23, blue: 0.16, alpha: 1)
        case .night: UIColor(red: 0.85, green: 0.80, blue: 0.71, alpha: 1)
        case .highContrast: .white
        case .yellowOnBlack: UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1)
        }
    }

    /// Background of the word being spoken, and of the Read tab's reading line.
    var highlight: UIColor {
        switch self {
        case .system, .soft: UIColor.systemYellow.withAlphaComponent(0.45)
        case .warm: UIColor(red: 0.95, green: 0.76, blue: 0.31, alpha: 0.6)
        case .night: UIColor(red: 0.54, green: 0.43, blue: 0.12, alpha: 1)
        case .highContrast: UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1)
        case .yellowOnBlack: .white
        }
    }

    /// Text color of the word being spoken.
    var highlightText: UIColor {
        switch self {
        case .system, .soft: .label
        case .warm: text
        case .night: .white
        case .highContrast, .yellowOnBlack: .black
        }
    }

    /// Forces light or dark controls so the whole screen matches the page.
    var colorScheme: ColorScheme? {
        switch self {
        case .system, .soft: nil
        case .warm: .light
        case .night, .highContrast, .yellowOnBlack: .dark
        }
    }
}

enum ReadingFont: String, CaseIterable, Identifiable {
    case system, rounded, serif
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Standard"
        case .rounded: "Rounded"
        case .serif: "Serif"
        }
    }
    var design: UIFontDescriptor.SystemDesign {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        }
    }
}

enum LineSpacing: String, CaseIterable, Identifiable {
    case normal, relaxed, extra
    var id: String { rawValue }
    var title: String {
        switch self {
        case .normal: "Normal"
        case .relaxed: "Relaxed"
        case .extra: "Extra"
        }
    }
    /// Extra space between lines, as a fraction of the font size.
    var factor: Double {
        switch self {
        case .normal: 0.25
        case .relaxed: 0.6
        case .extra: 1.0
        }
    }
}

enum LetterSpacing: String, CaseIterable, Identifiable {
    case normal, wide, extra
    var id: String { rawValue }
    var title: String {
        switch self {
        case .normal: "Normal"
        case .wide: "Wide"
        case .extra: "Extra"
        }
    }
    /// Extra space between letters, as a fraction of the font size.
    var factor: Double {
        switch self {
        case .normal: 0
        case .wide: 0.05
        case .extra: 0.12
        }
    }
}

// MARK: - Resolved style

struct ReadingStyle: Equatable {
    var theme: ReadingTheme
    var font: ReadingFont
    var bold: Bool
    var size: Double
    var lineSpacing: LineSpacing
    var letterSpacing: LetterSpacing

    var uiFont: UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        guard let descriptor = base.fontDescriptor.withDesign(font.design) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    var swiftUIFont: Font { Font(uiFont as CTFont) }
    var lineGap: Double { size * lineSpacing.factor }
    var kern: Double { size * letterSpacing.factor }
    /// Space between paragraphs in the read-along views, about one blank line.
    var paragraphGap: Double { size * 0.9 + lineGap }

    var textColor: Color { Color(uiColor: theme.text) }
    var backgroundColor: Color { Color(uiColor: theme.background) }
    var highlightColor: Color { Color(uiColor: theme.highlight) }

    /// Attributes for the editor (UITextView).
    var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineGap
        return [.font: uiFont, .foregroundColor: theme.text, .kern: kern, .paragraphStyle: paragraph]
    }
}

// MARK: - Editor

/// A plain-text editor that honors the reading style (colors, spacing, letter
/// spacing), which SwiftUI's TextEditor can't do.
struct ComfortTextEditor: UIViewRepresentable {
    @Binding var text: String
    let style: ReadingStyle
    var placeholder = "Type or paste text here"
    /// With the reading line on: where its band is (0...1 of the height), so
    /// scrolling comes to rest with a whole line inside it.
    var snapLineAt: Double? = nil
    /// Auto Tidy: pasting a block of text into the box tidies it (TextTidy).
    var tidyPastes = false

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UITextView {
        let textView = ColumnTextView()
        textView.delegate = context.coordinator
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 40, right: 16)
        textView.text = text
        textView.accessibilityHint = placeholder
        let label = UILabel()
        label.text = placeholder
        label.numberOfLines = 0
        label.tag = 99
        label.translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(label)
        let leading = label.leadingAnchor.constraint(equalTo: textView.leadingAnchor, constant: 21)
        let width = label.widthAnchor.constraint(equalTo: textView.widthAnchor, constant: -42)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: textView.topAnchor, constant: 20),
            leading, width,
        ])
        textView.placeholderLeading = leading
        textView.placeholderWidth = width
        apply(style, to: textView)
        context.coordinator.appliedStyle = style
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.text = $text
        context.coordinator.snapLineAt = snapLineAt
        context.coordinator.tidyPastes = tidyPastes
        context.coordinator.bandHeight = style.uiFont.lineHeight + style.lineGap + 8
        if textView.text != text {
            textView.text = text
            apply(style, to: textView)
        } else if context.coordinator.appliedStyle != style {
            apply(style, to: textView)
        }
        context.coordinator.appliedStyle = style
        (textView.viewWithTag(99) as? UILabel)?.isHidden = !text.isEmpty
    }

    private func apply(_ style: ReadingStyle, to textView: UITextView) {
        textView.backgroundColor = style.theme.background
        textView.tintColor = style.theme.text
        textView.typingAttributes = style.attributes
        let selected = textView.selectedRange
        textView.textStorage.setAttributes(style.attributes, range: NSRange(location: 0, length: textView.textStorage.length))
        textView.selectedRange = selected
        if let label = textView.viewWithTag(99) as? UILabel {
            label.font = style.uiFont
            label.textColor = style.theme.text.withAlphaComponent(0.45)
            label.isHidden = !textView.text.isEmpty
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        var appliedStyle: ReadingStyle?
        var snapLineAt: Double?
        var bandHeight: CGFloat = 0
        var tidyPastes = false
        init(text: Binding<String>) { self.text = text }

        /// Typing brings a letter at a time; a paste brings a block, which is
        /// tidied on the way in. Shake to Undo puts it back as pasted.
        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText: String) -> Bool {
            guard tidyPastes, replacementText.count > 20 else { return true }
            let tidied = TextTidy.tidy(replacementText)
            guard tidied != replacementText,
                  let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else { return true }
            textView.replace(textRange, withText: tidied)
            textViewDidChange(textView)
            return false
        }

        /// Lets the scroll settle with the nearest line centered in the reading band.
        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                       targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            guard let fraction = snapLineAt, let textView = scrollView as? UITextView,
                  !textView.text.isEmpty, !textView.isFirstResponder else { return }
            let bandCenter = scrollView.bounds.height * fraction + bandHeight / 2
            let target = targetContentOffset.pointee
            guard let position = textView.closestPosition(to: CGPoint(x: textView.bounds.width / 2,
                                                                       y: target.y + bandCenter)) else { return }
            let line = textView.caretRect(for: position)
            guard line.height > 0, !line.isInfinite else { return }
            let inset = scrollView.adjustedContentInset
            let lowest = -inset.top
            let highest = max(lowest, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
            let y = min(max(line.midY - bandCenter, lowest), highest)
            targetContentOffset.pointee = CGPoint(x: target.x, y: y)
        }

        func textViewDidChange(_ textView: UITextView) {
            text.wrappedValue = textView.text
            (textView.viewWithTag(99) as? UILabel)?.isHidden = !textView.text.isEmpty
        }
    }
}

/// A text view whose lines stop at a comfortable length on wide screens (iPad):
/// past `ReadingColumn.maxWidth` the text sits in a centered column.
final class ColumnTextView: UITextView {
    var placeholderLeading: NSLayoutConstraint?
    var placeholderWidth: NSLayoutConstraint?
    private var laidOutWidth: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        let padding = textContainer.lineFragmentPadding
        let side = max(16, (bounds.width - ReadingColumn.maxWidth) / 2 - padding)
        textContainerInset = UIEdgeInsets(top: 20, left: side, bottom: 40, right: side)
        placeholderLeading?.constant = side + padding
        placeholderWidth?.constant = -2 * (side + padding)
    }
}

enum ReadingColumn {
    /// The longest a line of text gets, in points. On iPhone the screen is narrower.
    static let maxWidth: CGFloat = 720
}

// MARK: - Read-along text

/// The text while it's being read (Speaker and Listen tabs): paragraphs in the
/// reading style, with the spoken word highlighted and its LINE kept in view.
/// Tap a paragraph to read from there.
///
/// A UITextView rather than SwiftUI Text, because it can say where the spoken
/// word is on screen (as on the Mac). The SwiftUI version could only scroll to
/// the start of a paragraph, so with big text a long paragraph read on below
/// the bottom of the screen while the page stood still.
struct ReadAlongText: UIViewRepresentable {
    let paragraphs: [ReaderModel.Paragraph]
    let spokenRange: NSRange?
    let style: ReadingStyle
    var jump: ((Int) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ReadAlongTextView {
        // TextKit 1, for the line rectangles used to follow the spoken word.
        let textView = ReadAlongTextView(usingTextLayoutManager: false)
        textView.isEditable = false
        textView.isSelectable = false
        textView.alwaysBounceVertical = true
        textView.textContainer.lineFragmentPadding = 0
        // Lay out the whole text, not just what's on screen: with lazy layout
        // the content height kept changing while reading, which threw the
        // page off its glide and left it behind the voice.
        textView.layoutManager.allowsNonContiguousLayout = false
        textView.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        textView.addGestureRecognizer(tap)
        textView.onResize = { [weak coordinator = context.coordinator] in coordinator?.sizeChanged() }
        context.coordinator.textView = textView
        return textView
    }

    func updateUIView(_ textView: ReadAlongTextView, context: Context) {
        context.coordinator.jump = jump
        context.coordinator.update(paragraphs: paragraphs, style: style, spokenRange: spokenRange)
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        weak var textView: ReadAlongTextView?
        var jump: ((Int) -> Void)?

        private var paragraphs: [ReaderModel.Paragraph] = []
        /// Where each paragraph starts in the text view's string (paragraphs are
        /// joined by one newline, so these differ from the paragraphs' own ranges).
        private var displayStarts: [Int] = []
        private var style: ReadingStyle?
        private var highlighted: NSRange?
        /// Scrolling by hand pauses following for a moment, so the reader can look back.
        private var manualScrollUntil = Date.distantPast
        /// The view had no size yet when it should have jumped to the spoken line.
        private var followPending = false
        /// Where the page is gliding to, and until when. Mid-glide the page is
        /// judged from where it is going, so with big text (a new line every
        /// half-second) it doesn't fall further and further behind the voice.
        private var glideTarget: CGFloat?
        private var glideEnds = Date.distantPast

        func update(paragraphs newParagraphs: [ReaderModel.Paragraph], style newStyle: ReadingStyle, spokenRange: NSRange?) {
            guard let textView else { return }
            let textChanged = newParagraphs.map(\.range) != paragraphs.map(\.range)
                || newParagraphs.map(\.text) != paragraphs.map(\.text)
            let styleChanged = newStyle != style

            if textChanged || styleChanged {
                paragraphs = newParagraphs
                style = newStyle
                rebuild(textView, style: newStyle)
                highlighted = nil
                if textChanged {
                    // New text (a paste, or Claude's answer): start at the top.
                    stopGlide()
                    textView.setContentOffset(CGPoint(x: 0, y: -textView.adjustedContentInset.top), animated: false)
                }
            }

            let range = spokenRange.flatMap(displayRange)
            if range != highlighted || textChanged || styleChanged {
                setHighlight(range, in: textView, style: newStyle)
            }
            if let range {
                follow(range, force: textChanged || styleChanged || followPending,
                       animated: !(textChanged || styleChanged))
            }
        }

        /// Rotated, or the keys came or went and the page changed height.
        func sizeChanged() {
            guard let highlighted else { return }
            follow(highlighted, force: followPending, animated: false)
        }

        private func rebuild(_ textView: UITextView, style: ReadingStyle) {
            textView.backgroundColor = style.theme.background
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = style.lineGap
            paragraphStyle.paragraphSpacing = style.paragraphGap
            var attributes = style.attributes
            attributes[.paragraphStyle] = paragraphStyle

            var starts: [Int] = []
            var location = 0
            let joined = paragraphs.map { paragraph -> String in
                starts.append(location)
                location += (paragraph.text as NSString).length + 1
                return paragraph.text
            }.joined(separator: "\n")
            displayStarts = starts
            textView.attributedText = NSAttributedString(string: joined, attributes: attributes)
            textView.layoutManager.ensureLayout(for: textView.textContainer)
        }

        /// The spoken range (in the full text) as a range in the text view.
        private func displayRange(_ spoken: NSRange) -> NSRange? {
            guard let index = paragraphs.lastIndex(where: { $0.range.location <= spoken.location }) else { return nil }
            let paragraph = paragraphs[index]
            guard let overlap = spoken.intersection(paragraph.range), overlap.length > 0 else { return nil }
            return NSRange(location: displayStarts[index] + overlap.location - paragraph.range.location,
                           length: overlap.length)
        }

        private func setHighlight(_ range: NSRange?, in textView: UITextView, style: ReadingStyle) {
            let storage = textView.textStorage
            let length = storage.length
            storage.beginEditing()
            if let old = highlighted, NSMaxRange(old) <= length {
                storage.removeAttribute(.backgroundColor, range: old)
                storage.addAttribute(.foregroundColor, value: style.theme.text, range: old)
            }
            highlighted = nil
            if let range, NSMaxRange(range) <= length {
                storage.addAttributes([.backgroundColor: style.theme.highlight,
                                       .foregroundColor: style.theme.highlightText], range: range)
                highlighted = range
            }
            storage.endEditing()
        }

        /// Keeps the line being read in the upper part of the page. Nothing moves
        /// while the line is comfortably in view; once it reaches the lower part
        /// (or is off screen), the page glides so the line sits about a quarter down.
        private func follow(_ range: NSRange, force: Bool, animated: Bool) {
            guard let textView else { return }
            let inset = textView.adjustedContentInset
            let visibleHeight = textView.bounds.height - inset.top - inset.bottom
            // Not laid out yet: no width to wrap lines to, no height to place them in.
            guard visibleHeight > 1, textView.bounds.width > 1 else {
                followPending = followPending || force
                return
            }
            let layoutManager = textView.layoutManager
            let container = textView.textContainer
            layoutManager.ensureLayout(forCharacterRange: range)
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var line = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
            line.origin.y += textView.textContainerInset.top
            guard line.height > 0 else { return }

            // The reader is scrolling, or just did: let them look around.
            if !force, Date() < manualScrollUntil || textView.isDragging || textView.isDecelerating { return }

            let gliding = Date() < glideEnds
            var offset = textView.contentOffset.y
            if gliding, let glideTarget { offset = glideTarget }
            let visibleTop = offset + inset.top
            let comfortTop = visibleTop + visibleHeight * 0.08
            let comfortBottom = visibleTop + visibleHeight * 0.62
            guard force || line.minY < comfortTop || line.maxY > comfortBottom else { return }
            followPending = false

            let highest = -inset.top
            let lowest = max(textView.contentSize.height - textView.bounds.height + inset.bottom, highest)
            // About a quarter down, with a line or two read above it for context;
            // higher when lines are big for the page, so the next line fits too.
            let above = min(visibleHeight * 0.25, max(0, visibleHeight - line.height * 2.2))
            var top = max(line.minY - above, 0)
            // Start the page at a whole line, not partway through one, and never
            // past the line being read.
            top = min(lineStart(atOrBelow: top, in: textView), line.minY)
            let target = min(max(top - inset.top, highest), lowest)
            guard abs(target - textView.contentOffset.y) > 1 else { return }

            // The scroll view's own glide (about a third of a second): a Core
            // Animation glide was cut short each time the highlight moved on.
            let glide = animated && !UIAccessibility.isReduceMotionEnabled
            glideTarget = target
            glideEnds = Date().addingTimeInterval(glide ? 0.35 : 0)
            textView.setContentOffset(CGPoint(x: 0, y: target), animated: glide)
        }

        /// The top of the first line that starts at or below `y` (in the text
        /// view's content), so the page doesn't open on half a line.
        private func lineStart(atOrBelow y: CGFloat, in textView: UITextView) -> CGFloat {
            let layoutManager = textView.layoutManager
            let originY = textView.textContainerInset.top
            guard layoutManager.numberOfGlyphs > 0 else { return y }
            let glyph = layoutManager.glyphIndex(for: CGPoint(x: 0, y: y - originY), in: textView.textContainer)
            var lineGlyphs = NSRange()
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &lineGlyphs)
            if fragment.minY + originY >= y - 0.5 { return fragment.minY + originY }
            let next = NSMaxRange(lineGlyphs)
            guard next < layoutManager.numberOfGlyphs else { return y }
            return layoutManager.lineFragmentRect(forGlyphAt: next, effectiveRange: nil).minY + originY
        }

        private func stopGlide() {
            guard Date() < glideEnds, let textView else { return }
            glideEnds = .distantPast
            // Stays where the glide has got to.
            textView.setContentOffset(textView.contentOffset, animated: false)
        }

        // MARK: Scrolling by hand

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            manualScrollUntil = Date().addingTimeInterval(4)
            stopGlide()
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            manualScrollUntil = Date().addingTimeInterval(4)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            manualScrollUntil = Date().addingTimeInterval(4)
        }

        // MARK: Tap to read from a paragraph

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let jump, let textView, gesture.state == .ended else { return }
            let layoutManager = textView.layoutManager
            guard layoutManager.numberOfGlyphs > 0 else { return }
            var point = gesture.location(in: textView)
            point.x -= textView.textContainerInset.left
            point.y -= textView.textContainerInset.top
            let glyph = layoutManager.glyphIndex(for: point, in: textView.textContainer)
            // Only on the text, not in the empty space below it.
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            guard point.y >= fragment.minY, point.y <= fragment.maxY else { return }
            let character = layoutManager.characterIndexForGlyph(at: glyph)
            guard let index = displayStarts.lastIndex(where: { $0 <= character }) else { return }
            jump(paragraphs[index].range.location)
        }

        /// The Listen tab's own tap (bring the keys back) still sees the tap.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// The read-along text view: lines stop at a comfortable length on wide
/// screens (iPad), and a new size (rotation, the keys coming or going) lets
/// the page check that the spoken line is still in view.
final class ReadAlongTextView: UITextView {
    var onResize: (() -> Void)?
    private var laidOutSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        // Scrolling also lays out; only a new size matters here.
        guard bounds.size != laidOutSize else { return }
        if bounds.width != laidOutSize.width {
            let side = max(21, (bounds.width - ReadingColumn.maxWidth) / 2)
            textContainerInset = UIEdgeInsets(top: 20, left: side, bottom: 20, right: side)
        }
        laidOutSize = bounds.size
        DispatchQueue.main.async { [weak self] in self?.onResize?() }
    }
}

// MARK: - Appearance sheet ("Aa")

struct AppearanceSettings: View {
    @EnvironmentObject private var model: ReaderModel
    @Environment(\.supporterHost) private var supporterHost

    var body: some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(ReadingTheme.allCases) { theme in
                    let locked = !theme.isFree && !model.isSupporter
                    ThemeSwatch(theme: theme, isSelected: model.effectiveTheme == theme, isLocked: locked) {
                        if locked { model.supporterHost = supporterHost } else { model.theme = theme }
                    }
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("Reading theme")
        } footer: {
            Text(model.isSupporter
                 ? model.effectiveTheme.help
                 : "\(model.effectiveTheme.help). Standard and Soft are free; the other themes are for Supporters.")
        }

        Section("Text") {
            HStack(spacing: 12) {
                Image(systemName: "textformat.size.smaller")
                Slider(value: $model.fontSize, in: ReaderModel.fontSizeRange, step: 2)
                Image(systemName: "textformat.size.larger")
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Text size")
            Picker("Font", selection: $model.readingFont) {
                ForEach(ReadingFont.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Bold text", isOn: $model.boldText)
            Picker("Line spacing", selection: $model.lineSpacing) {
                ForEach(LineSpacing.allCases) { Text($0.title).tag($0) }
            }
            Picker("Letter spacing", selection: $model.letterSpacing) {
                ForEach(LetterSpacing.allCases) { Text($0.title).tag($0) }
            }
        }
    }
}

private struct ThemeSwatch: View {
    let theme: ReadingTheme
    let isSelected: Bool
    let isLocked: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 4) {
                Text("Aa")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(uiColor: theme.text))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(uiColor: theme.background), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.3),
                                          lineWidth: isSelected ? 3 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if isLocked {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(Color(uiColor: theme.text))
                                .padding(5)
                        }
                    }
                Text(theme.title)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isLocked ? "\(theme.title), Supporter theme, locked" : theme.title)
        .accessibilityHint(theme.help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
