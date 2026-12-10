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
    case match, system, soft, warm, night, highContrast, yellowOnBlack
    var id: String { rawValue }

    /// Match, Standard and Soft (the original Dry Eye Mode) are free; the rest
    /// are for Supporters. (Match takes its color from the speaker color, whose
    /// colors other than Black and White are for Supporters.)
    var isFree: Bool { self == .match || self == .system || self == .soft }

    var title: String {
        switch self {
        case .match: "Match"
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
        case .match: "A gentle page in your color, always easy to read (Standard with Black or White)"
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
        case .match, .system, .soft: .systemBackground
        case .warm: UIColor(red: 0.96, green: 0.93, blue: 0.85, alpha: 1)
        case .night: UIColor(red: 0.11, green: 0.10, blue: 0.09, alpha: 1)
        case .highContrast, .yellowOnBlack: .black
        }
    }

    var text: UIColor {
        switch self {
        case .match, .system: .label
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
        case .match, .system, .soft: UIColor.systemYellow.withAlphaComponent(0.45)
        case .warm: UIColor(red: 0.95, green: 0.76, blue: 0.31, alpha: 0.6)
        case .night: UIColor(red: 0.54, green: 0.43, blue: 0.12, alpha: 1)
        case .highContrast: UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1)
        case .yellowOnBlack: .white
        }
    }

    /// Text color of the word being spoken.
    var highlightText: UIColor {
        switch self {
        case .match, .system, .soft: .label
        case .warm: text
        case .night: .white
        case .highContrast, .yellowOnBlack: .black
        }
    }

    /// Forces light or dark controls so the whole screen matches the page.
    /// (Match with a color decides by its page: ReadingStyle.colorScheme.)
    var colorScheme: ColorScheme? {
        switch self {
        case .match, .system, .soft: nil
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

// MARK: - Match page

/// The Match theme's page: a gentle tint of the speaker color, worked out the
/// same way as on the Mac so a color looks alike on both. Light colors give a
/// lightly tinted page with dark text; dark colors a deep shade with light
/// text. See-through colors make a solid page (nothing shows through behind
/// the text). Text is kept at 7:1 contrast or more (WCAG AAA) and the spoken
/// word's highlight stands out from the page. Black and White have no tint:
/// the page is Standard.
struct MatchPage {
    let dark: Bool
    let background: UIColor
    let text: UIColor
    let highlight: UIColor
    let highlightText: UIColor

    static let textContrast = 7.0

    init?(speaker: SpeakerColor) {
        guard speaker.kind != .original else { return nil }
        let base = Self.opaque(speaker.base)
        let white = UIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let black = UIColor(red: 0, green: 0, blue: 0, alpha: 1)
        let page: UIColor, ink: UIColor, mark: UIColor
        if speaker.isDark {
            // A deep shade of the color, light text with a hint of it.
            page = Self.mix(black, base, 0.3)
            ink = Self.push(Self.mix(white, base, 0.12), toward: white) { Self.contrast($0, page) >= Self.textContrast }
            // The color itself, lifted until it clearly stands out from the page,
            // then (if neither white nor black words read well on it yet) lifted
            // further, for black words.
            let lifted = Self.push(base, toward: white) { Self.contrast($0, page) >= 2.2 }
            let readable = max(Self.contrast(white, lifted), Self.contrast(black, lifted)) >= Self.textContrast
            mark = readable ? lifted : Self.push(lifted, toward: white) { Self.contrast(black, $0) >= Self.textContrast }
        } else {
            // A light tint (pastels are pale already, so more of them shows).
            page = Self.mix(white, base, base.jtmLuminance > 0.85 ? 0.7 : 0.14)
            ink = Self.push(Self.mix(black, base, 0.2), toward: black) { Self.contrast($0, page) >= Self.textContrast }
            if base.jtmLuminance > 0.85 {
                // Pale colors (Cream, Pearl, Blush, Glass): the yellow marker, as on Standard.
                let yellow = Self.opaque(UIColor.systemYellow.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))
                mark = Self.mix(page, yellow, 0.45)
            } else {
                // Halfway to the color; deeper until it stands out from the page.
                mark = Self.push(Self.mix(white, base, 0.5), toward: base) { Self.contrast($0, page) >= 1.35 }
            }
        }
        dark = speaker.isDark
        background = page
        text = ink
        highlight = mark
        // The spoken word: whichever of the page's text color, white or black reads best on the mark.
        highlightText = [ink, white, black].max { Self.contrast($0, mark) < Self.contrast($1, mark) } ?? ink
    }

    private static func components(_ color: UIColor) -> (Double, Double, Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if !color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            var white: CGFloat = 0
            color.getWhite(&white, alpha: &a)
            r = white; g = white; b = white
        }
        return (Double(r), Double(g), Double(b))
    }

    /// The color at full opacity: the see-through colors are glass on the
    /// radio, but the page is solid.
    static func opaque(_ color: UIColor) -> UIColor {
        let (r, g, b) = components(color)
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    /// `a` with `amount` of `b` mixed in (0 = all `a`), mixed the way the Mac
    /// does it, so Match looks the same on both: NSColor.blended mixes in
    /// Generic RGB (gamma 1.8, slightly different primaries), which iOS doesn't
    /// offer, so the conversion is done here. (Measured from macOS.)
    static func mix(_ a: UIColor, _ b: UIColor, _ amount: Double) -> UIColor {
        let ga = toGeneric(components(a)), gb = toGeneric(components(b))
        let mixed = (0..<3).map { ga[$0] + (gb[$0] - ga[$0]) * amount }
        let (r, g, b) = toSRGB(mixed)
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    /// Linear Generic RGB to linear sRGB, and back.
    private static let genericToSRGB: [[Double]] = [
        [1.0252418935, -0.0265452449, 0.0013035526],
        [0.0194007652, 0.9480089109, 0.0325903586],
        [-0.0017621304, -0.0014344937, 1.0031967450],
    ]
    private static let sRGBToGeneric: [[Double]] = [
        [0.9748593874, 0.0272938280, -0.0021534122],
        [-0.0200081368, 1.0542303727, -0.0342222644],
        [0.0016837453, 0.0015554099, 0.9967607239],
    ]

    private static func multiply(_ m: [[Double]], _ v: [Double]) -> [Double] {
        (0..<3).map { row in m[row][0] * v[0] + m[row][1] * v[1] + m[row][2] * v[2] }
    }

    private static func toGeneric(_ c: (Double, Double, Double)) -> [Double] {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return multiply(sRGBToGeneric, [linear(c.0), linear(c.1), linear(c.2)]).map { pow(max($0, 0), 1 / 1.8) }
    }

    private static func toSRGB(_ g: [Double]) -> (Double, Double, Double) {
        func encoded(_ v: Double) -> Double {
            let v = min(max(v, 0), 1)
            return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        let l = multiply(genericToSRGB, g.map { pow($0, 1.8) })
        return (encoded(l[0]), encoded(l[1]), encoded(l[2]))
    }

    /// Moves `color` toward `target` in small steps until `good` holds.
    static func push(_ color: UIColor, toward target: UIColor, until good: (UIColor) -> Bool) -> UIColor {
        var current = color
        for _ in 0..<40 where !good(current) {
            current = mix(current, target, 0.08)
        }
        return current
    }

    /// WCAG relative luminance.
    static func luminance(_ color: UIColor) -> Double {
        func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let (r, g, b) = components(color)
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// WCAG contrast ratio, 1…21.
    static func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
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
    /// The speaker color in use: the Match page is a tint of it.
    var speaker: SpeakerColor = .black

    /// Match's page for this speaker color; nil for Black and White (Standard then).
    private var matchPage: MatchPage? { theme == .match ? MatchPage(speaker: speaker) : nil }

    /// The page's colors. Standard and Soft follow light and dark mode by themselves.
    var pageBackground: UIColor { matchPage?.background ?? theme.background }
    var pageText: UIColor { matchPage?.text ?? theme.text }
    var pageHighlight: UIColor { matchPage?.highlight ?? theme.highlight }
    var pageHighlightText: UIColor { matchPage?.highlightText ?? theme.highlightText }

    /// Light or dark controls, so the whole screen matches the page.
    var colorScheme: ColorScheme? {
        if let matchPage { return matchPage.dark ? .dark : .light }
        return theme.colorScheme
    }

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

    var textColor: Color { Color(uiColor: pageText) }
    var backgroundColor: Color { Color(uiColor: pageBackground) }
    var highlightColor: Color { Color(uiColor: pageHighlight) }

    /// Attributes for the editor (UITextView).
    var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineGap
        return [.font: uiFont, .foregroundColor: pageText, .kern: kern, .paragraphStyle: paragraph]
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
        textView.backgroundColor = style.pageBackground
        textView.tintColor = style.pageText
        textView.typingAttributes = style.attributes
        let selected = textView.selectedRange
        textView.textStorage.setAttributes(style.attributes, range: NSRange(location: 0, length: textView.textStorage.length))
        textView.selectedRange = selected
        if let label = textView.viewWithTag(99) as? UILabel {
            label.font = style.uiFont
            label.textColor = style.pageText.withAlphaComponent(0.45)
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
            textView.backgroundColor = style.pageBackground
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
                storage.addAttribute(.foregroundColor, value: style.pageText, range: old)
            }
            highlighted = nil
            if let range, NSMaxRange(range) <= length {
                storage.addAttributes([.backgroundColor: style.pageHighlight,
                                       .foregroundColor: style.pageHighlightText], range: range)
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
                    ThemeSwatch(theme: theme, speaker: model.effectiveSpeakerColor,
                                isSelected: model.effectiveTheme == theme, isLocked: locked) {
                        if locked { model.supporterHost = supporterHost } else { model.theme = theme }
                    }
                }
            }
            .padding(.vertical, 6)
        } header: {
            SettingsHeading("Reading theme")
        } footer: {
            Text(model.isSupporter
                 ? model.effectiveTheme.help
                 : "\(model.effectiveTheme.help). Match, Standard and Soft are free; the other themes are for Supporters.")
                .settingsNote()
        }

        Section {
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
        } header: {
            SettingsHeading("Text")
        }
    }
}

private struct ThemeSwatch: View {
    let theme: ReadingTheme
    let speaker: SpeakerColor
    let isSelected: Bool
    let isLocked: Bool
    let select: () -> Void

    /// The page as it would look (Match uses the speaker color).
    private var page: ReadingStyle {
        ReadingStyle(theme: theme, font: .system, bold: false, size: 22, lineSpacing: .normal,
                     letterSpacing: .normal, speaker: speaker)
    }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 4) {
                Text("Aa")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(uiColor: page.pageText))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(uiColor: page.pageBackground), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.3),
                                          lineWidth: isSelected ? 3 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if isLocked {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(Color(uiColor: page.pageText))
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
