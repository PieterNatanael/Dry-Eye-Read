//
//  SpeakerColor.swift
//  Just Tell Me
//
//  The color of the radio on the Speaker tab, separate from the reading theme
//  (which colors only the text). Black (the default) and White are the radio's
//  original looks and free. The others come from LBC Gallery's themes, solid
//  or see-through, and are for Supporters. The same colors as the Mac app.
//

import SwiftUI
import UIKit

enum SpeakerColor: String, CaseIterable, Identifiable {
    case black, white
    // Solid
    case cream, pearl, blush, stone, charcoal, espresso, forest, teal, crimson, ember, rose, violet
    // See-through
    case glass, ice, lemon, mango, peach, watermelon, kiwi, aqua, grape, blueberry, sapphire, midnight

    var id: String { rawValue }

    enum Kind { case original, solid, seeThrough }

    var kind: Kind {
        switch self {
        case .black, .white: .original
        case .glass, .ice, .lemon, .mango, .peach, .watermelon, .kiwi, .aqua, .grape, .blueberry, .sapphire, .midnight:
            .seeThrough
        default: .solid
        }
    }

    static func all(_ kind: Kind) -> [SpeakerColor] { allCases.filter { $0.kind == kind } }

    /// Black and White are free; LBC's colors are for Supporters.
    var isFree: Bool { kind == .original }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// The color itself, fully opaque (LBC Gallery's values).
    var base: UIColor {
        switch self {
        case .black: UIColor(white: 0.12, alpha: 1)       // the graphite radio
        case .white: .white                               // the silver radio
        case .cream: Self.hex(0xF5EFE6)
        case .pearl: Self.hex(0xEFEFEF)
        case .blush: Self.hex(0xF8EBEB)
        case .stone: Self.hex(0x757575)
        case .charcoal: Self.hex(0x333333)
        case .espresso: Self.hex(0x2C1A0E)
        case .forest: Self.hex(0x1B5E20)
        case .teal: Self.hex(0x006064)
        case .crimson: Self.hex(0xB71C1C)
        case .ember: Self.hex(0xE65100)
        case .rose: Self.hex(0x880E4F)
        case .violet: Self.hex(0x4A148C)
        case .glass: .white
        case .ice: Self.hex(0x8CCBF0)
        case .lemon: Self.hex(0xF9A825)
        case .mango: Self.hex(0xFF8C00)
        case .peach: Self.hex(0xFFB07C)
        case .watermelon: Self.hex(0xF4677A)
        case .kiwi: Self.hex(0x3A7D1E)
        case .aqua: Self.hex(0x00ACC1)
        case .grape: Self.hex(0x7B1FA2)
        case .blueberry: Self.hex(0x2C1B5E)
        case .sapphire: Self.hex(0x1E4A7A)
        case .midnight: Self.hex(0x111111)
        }
    }

    /// How much of the color covers what's behind (1 = solid).
    var opacity: Double {
        switch self {
        case .glass: 0.2
        case .ice: 0.4
        case .sapphire: 0.8
        case .midnight: 0.92
        case .lemon, .mango, .peach, .watermelon, .kiwi, .aqua, .grape, .blueberry: 0.85
        default: 1
        }
    }

    /// iOS 26 Liquid Glass (Glass and Ice, as in LBC Gallery).
    var liquid: Bool { self == .glass || self == .ice }

    /// Words and symbols on the color: white or near-black, whichever stands
    /// out (Ice has its own deep navy, as in LBC Gallery).
    var text: UIColor {
        switch self {
        case .black: .white
        case .white, .glass: UIColor(white: 0.1, alpha: 1)
        case .ice: Self.hex(0x0B2E4A)
        default: base.jtmLuminance < 0.6 ? .white : UIColor(white: 0.1, alpha: 1)
        }
    }

    /// Dark radio (white words) or light radio (dark words).
    var isDark: Bool { text.jtmLuminance > 0.5 }

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    var baseColor: Color { Color(uiColor: base) }
    var textColor: Color { Color(uiColor: text) }

    /// The holes in the speaker's grille: black on the originals, the color
    /// itself darkened on LBC's colors (black looks heavy on pastels).
    var holeColor: Color {
        guard kind != .original else { return .black }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(red: r * 0.4, green: g * 0.4, blue: b * 0.4)
    }

    private static func hex(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

extension UIColor {
    /// Perceived brightness, 0 (black) … 1 (white).
    var jtmLuminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else {
            var white: CGFloat = 0
            getWhite(&white, alpha: &a)
            return Double(white)
        }
        return 0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)
    }
}

// MARK: - Surface

/// A shape filled with a speaker color: solid, or see-through over a light
/// frost (Liquid Glass for Glass and Ice on iOS 26). `shade` lights the top
/// and darkens the bottom a little, as the original radio does.
struct SpeakerSurface<S: InsettableShape>: View {
    let color: SpeakerColor
    let shape: S
    var shade = true

    var body: some View {
        ZStack {
            if color.kind == .seeThrough {
                if color.liquid, #available(iOS 26.0, *) {
                    Color.clear.glassEffect(.clear.tint(color.baseColor.opacity(color.opacity)), in: shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(color.baseColor.opacity(color.opacity))
                }
            } else {
                shape.fill(color.baseColor)
            }
            if shade {
                shape.fill(LinearGradient(colors: color.isDark ? [.white.opacity(0.12), .black.opacity(0.12)]
                                                               : [.white.opacity(0.35), .black.opacity(0.1)],
                                          startPoint: .top, endPoint: .bottom))
            }
        }
    }
}

/// Behind the Listen tab's keys: the system bar for Black and White, otherwise
/// the speaker color.
struct ControlsBackdrop: View {
    let color: SpeakerColor

    var body: some View {
        if color.kind == .original {
            Rectangle().fill(.bar)
        } else {
            SpeakerSurface(color: color, shape: Rectangle(), shade: false)
        }
    }
}

// MARK: - Picker

/// Settings › Appearance: the radio's color. Locked colors open the Supporter
/// screen.
struct SpeakerColorSettings: View {
    @EnvironmentObject private var model: ReaderModel
    @Environment(\.supporterHost) private var supporterHost

    var body: some View {
        Section {
            HStack(spacing: 20) {
                ForEach(SpeakerColor.all(.original)) { swatch($0, label: true) }
            }
            .padding(.vertical, 4)
            group("Solid", SpeakerColor.all(.solid))
            group("See-through", SpeakerColor.all(.seeThrough))
        } header: {
            SettingsHeading("Speaker color")
        } footer: {
            Text(model.isSupporter
                 ? "Colors the radio and, with the Match theme, the page."
                 : "Colors the radio and, with the Match theme, the page. Black and White are free; the other colors are for Supporters.")
                .settingsNote()
        }
    }

    private func group(_ title: String, _ colors: [SpeakerColor]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            // Six to a row: two even rows each.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                ForEach(colors) { swatch($0, label: false) }
            }
        }
        .padding(.vertical, 4)
    }

    private func swatch(_ color: SpeakerColor, label: Bool) -> some View {
        let locked = !color.isFree && !model.isSupporter
        let selected = model.effectiveSpeakerColor == color
        return Button {
            if locked { model.supporterHost = supporterHost } else { model.speakerColor = color }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    if color.kind == .seeThrough {
                        // A light shading behind, so see-through reads as see-through.
                        Circle().fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    Circle().fill(color.baseColor.opacity(color.opacity))
                    Circle().strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1)
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(color.textColor)
                    }
                }
                .frame(width: 36, height: 36)
                .padding(3)
                .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2.5))
                if label { Text(color.title).foregroundStyle(.primary) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? "\(color.title), Supporter color, locked" : color.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
