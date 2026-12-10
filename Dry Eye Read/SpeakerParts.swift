//
//  SpeakerParts.swift
//  Just Tell Me
//
//  The little radio on the Speaker tab, drawn in code: the round speaker with
//  its grille and status light, the cabinet, the clicky keys and the volume knob.
//  Same look as the Mac app's mini speaker.
//

import AVFoundation
import SwiftUI
import UIKit

/// The speaker itself: a metal rim with a thin dark groove, and a softly lit
/// face in the speaker color (silver on White, graphite on Black).
struct SpeakerBody: View {
    let color: SpeakerColor
    private var dark: Bool { color.isDark }

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: dark ? [Color(white: 0.5), Color(white: 0.14)]
                                                  : [Color(white: 0.99), Color(white: 0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            Circle()
                .fill(Color.black.opacity(dark ? 0.7 : 0.55))
                .padding(6)
            SpeakerSurface(color: color, shape: Circle(), shade: false)
                .overlay(Circle().fill(LinearGradient(
                    colors: dark ? [.white.opacity(0.16), .white.opacity(0.02)]
                                 : [.white.opacity(0.5), .black.opacity(0.16)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)))
                .padding(8)
        }
    }
}

/// The speaker's grille: holes in rings around the middle, each pressed into
/// the face. Still when idle; on every spoken word a ripple lights the rings
/// from the middle outwards; lit when paused; a slow sweep while Claude thinks.
struct SpeakerGrille: View {
    enum Mode { case idle, speaking, paused, thinking }

    let mode: Mode
    let lastWord: Date
    let hole: Color
    let active: Color
    let dark: Bool
    var rings = 6

    var body: some View {
        // Only animates while something is happening: no battery used sitting idle.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mode == .idle || mode == .paused)) { timeline in
            Canvas { context, size in
                draw(in: &context, size: size, now: timeline.date)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, now: Date) {
        let radius = min(size.width, size.height) / 2
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let spacing = radius / (CGFloat(rings) + 0.4)
        let holeRadius = spacing * 0.3
        let sinceWord = now.timeIntervalSince(lastWord)
        let sweep = now.timeIntervalSinceReferenceDate * 2.4

        for ring in 0...rings {
            let count = max(1, ring * 6)
            let ringRadius = CGFloat(ring) * spacing
            let d = Double(ring) / Double(rings)
            for index in 0..<count {
                let angle = (Double(index) + (ring.isMultiple(of: 2) ? 0 : 0.5)) / Double(count) * 2 * .pi - .pi / 2
                let point = CGPoint(x: center.x + ringRadius * cos(angle), y: center.y + ringRadius * sin(angle))
                drawHole(at: point, radius: holeRadius,
                         glow: glow(d: d, angle: angle, sinceWord: sinceWord, sweep: sweep), in: &context)
            }
        }
    }

    /// 0 = a plain hole, 1 = fully lit.
    private func glow(d: Double, angle: Double, sinceWord: Double, sweep: Double) -> Double {
        switch mode {
        case .idle:
            return 0
        case .paused:
            return 0.5
        case .speaking:
            let front = sinceWord / 0.5
            return max(0, 1 - abs(d - front) * 4) * max(0, 1 - sinceWord / 0.7)
        case .thinking:
            let head = sweep.truncatingRemainder(dividingBy: 2 * .pi) - .pi
            var gap = abs(atan2(sin(angle), cos(angle)) - head)
            gap = min(gap, 2 * .pi - gap)
            return max(0, 1 - gap * 1.3) * (0.4 + 0.6 * d)
        }
    }

    private func drawHole(at point: CGPoint, radius: CGFloat, glow: Double, in context: inout GraphicsContext) {
        func circle(_ r: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0) -> Path {
            Path(ellipseIn: CGRect(x: point.x - r + dx, y: point.y - r + dy, width: r * 2, height: r * 2))
        }
        context.fill(circle(radius + 1, dy: 0.8), with: .color(.white.opacity(dark ? 0.12 : 0.75)))
        context.fill(circle(radius + 0.8, dy: -0.5), with: .color(.black.opacity(dark ? 0.5 : 0.25)))
        context.fill(circle(radius), with: .color(hole.opacity(0.85)))
        guard glow > 0.05 else { return }
        context.fill(circle(radius * 2.1), with: .color(active.opacity(0.22 * glow)))
        context.fill(circle(radius), with: .color(active.opacity(min(1, 0.25 + glow))))
    }
}

/// A small amber light on the speaker's rim. Off when idle; glows and flickers
/// a little with each word while reading; blinks slowly while Claude thinks;
/// dim and steady when paused.
struct StatusLED: View {
    let mode: SpeakerGrille.Mode
    let lastWord: Date

    static let amber = Color(red: 1, green: 0.55, blue: 0.1)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mode == .idle || mode == .paused)) { timeline in
            let level = brightness(at: timeline.date)
            ZStack {
                Circle().fill(Color.black.opacity(0.55)).frame(width: 12, height: 12)
                Circle()
                    .fill(level > 0 ? Self.amber.opacity(0.35 + 0.65 * level) : Color(white: 0.25))
                    .frame(width: 8, height: 8)
                    .shadow(color: Self.amber.opacity(0.9 * level), radius: 5 * level)
                Circle().fill(.white.opacity(0.55)).frame(width: 2.5, height: 2.5).offset(x: -1.3, y: -1.3)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    func brightness(at now: Date) -> Double {
        switch mode {
        case .idle: return 0
        case .paused: return 0.3
        case .speaking:
            let sinceWord = now.timeIntervalSince(lastWord)
            return 0.75 + 0.25 * max(0, 1 - sinceWord / 0.25)
        case .thinking:
            return 0.15 + 0.85 * (0.5 + 0.5 * sin(now.timeIntervalSinceReferenceDate * 2 * .pi / 1.4))
        }
    }
}

/// The radio's body: a rounded box, lit from above, with a groove above the keys.
struct Cabinet: View {
    let color: SpeakerColor
    private var dark: Bool { color.isDark }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        Group {
            if color.kind == .original {
                shape.fill(LinearGradient(colors: dark ? [Color(white: 0.28), Color(white: 0.13)]
                                                       : [Color(white: 0.99), Color(white: 0.83)],
                                          startPoint: .top, endPoint: .bottom))
            } else {
                SpeakerSurface(color: color, shape: shape)
            }
        }
            .overlay(shape.strokeBorder(LinearGradient(colors: dark ? [.white.opacity(0.25), .black.opacity(0.5)]
                                                                      : [.white, .black.opacity(0.22)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
    }
}

/// The groove that splits the cabinet into its speaker half and its key half.
struct CabinetGroove: View {
    let dark: Bool
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.black.opacity(dark ? 0.5 : 0.18)).frame(height: 1)
            Rectangle().fill(Color.white.opacity(dark ? 0.08 : 0.8)).frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

/// "JUST TELL ME" cut into the cabinet.
struct EtchedName: View {
    let dark: Bool

    var body: some View {
        EtchedText(text: "JUST TELL ME", size: 11, dark: dark)
            .tracking(2.4)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}

/// Letters cut into the cabinet, as "JUST TELL ME" on the Speaker tab.
struct EtchedText: View {
    let text: String
    var size: CGFloat = 11
    let dark: Bool

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .heavy))
            .foregroundStyle(Color.black.opacity(dark ? 0.75 : 0.26))
            .shadow(color: .white.opacity(dark ? 0.24 : 0.95), radius: 0, x: 0, y: 1)
    }
}

/// A dark tray that holds a row of keys.
struct KeyTray<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 4) { content }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.09)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
    }
}

/// One key in the tray: a light, raised key that sinks and turns dark the
/// instant it's pressed, with a click on the way down and a softer one on the
/// way up, and a tap you can feel. A latched key (Play while reading) stays down.
struct TrayKey: View {
    var systemImage: String?
    var number: Int?
    var locked = false
    var working = false
    var latched = false
    let label: String
    let action: () -> Void

    init(systemImage: String, latched: Bool = false, label: String, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.latched = latched
        self.label = label
        self.action = action
    }

    init(number: Int, locked: Bool, working: Bool, latched: Bool = false, label: String,
         action: @escaping () -> Void) {
        self.number = number
        self.locked = locked
        self.working = working
        self.latched = latched
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) { Color.clear }
            .buttonStyle(KeyStyle(key: self))
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
            .accessibilityLabel(label)
            .accessibilityAddTraits(latched ? .isSelected : [])
    }

    private struct KeyStyle: ButtonStyle {
        let key: TrayKey
        func makeBody(configuration: Configuration) -> some View {
            KeyFace(key: key, pressed: configuration.isPressed)
        }
    }

    private struct KeyFace: View {
        let key: TrayKey
        let pressed: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.keyPressReport) private var report

        private var down: Bool { pressed || key.latched || key.working }

        var body: some View {
            ZStack {
                KeyCap(down: down)
                label
                    .foregroundStyle(down ? Color(white: 0.92) : Color(white: 0.22))
                    .opacity(isEnabled ? 1 : 0.3)
                    .offset(y: down ? 1.5 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if key.locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(down ? Color(white: 0.85) : Color(white: 0.4))
                        .padding(5)
                }
            }
            .contentShape(Rectangle())
            .onChange(of: pressed) {
                KeyClick.shared.play(down: pressed)
                report?(KeyPress(systemImage: key.systemImage, number: key.number, pressed: pressed))
            }
        }

        @ViewBuilder private var label: some View {
            if key.working {
                ProgressView().tint(.white)
            } else if let number = key.number {
                Text("\(number)").font(.system(size: 22, weight: .bold, design: .rounded))
            } else if let image = key.systemImage {
                Image(systemName: image).font(.system(size: 18, weight: .bold))
            }
        }
    }
}

/// A key's cap: raised and light, or pressed in and dark.
struct KeyCap: View {
    let down: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: down ? [Color(white: 0.32), Color(white: 0.55)]
                                                  : [Color(white: 0.97), Color(white: 0.78)],
                                     startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(LinearGradient(colors: down ? [.black.opacity(0.6), .white.opacity(0.15)]
                                                          : [.white, .black.opacity(0.35)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
    }
}

/// The keys' click: made in code (a tiny burst with a low knock), so the app
/// ships no sound files, with a tap you can feel. Off when turned off in Settings.
@MainActor
final class KeyClick {
    static let shared = KeyClick()

    private let downPlayer: AVAudioPlayer?
    private let upPlayer: AVAudioPlayer?
    private let press = UIImpactFeedbackGenerator(style: .rigid)
    private let detent = UISelectionFeedbackGenerator()

    private init() {
        downPlayer = try? AVAudioPlayer(data: Self.click(pitch: 1, length: 0.035))
        upPlayer = try? AVAudioPlayer(data: Self.click(pitch: 1.6, length: 0.025))
        downPlayer?.volume = 0.35
        upPlayer?.volume = 0.18
        downPlayer?.prepareToPlay()
        upPlayer?.prepareToPlay()
    }

    private lazy var tickPlayers: [AVAudioPlayer] = (0...VolumeKnob.steps).compactMap { step in
        let player = try? AVAudioPlayer(data: Self.click(pitch: 1.3 + Double(step) / Double(VolumeKnob.steps) * 1.4,
                                                        length: 0.014))
        player?.volume = 0.22
        player?.prepareToPlay()
        return player
    }

    /// One tick per knob step, a little higher as it gets faster.
    func tick(step: Int) {
        detent.selectionChanged()
        guard soundsOn, tickPlayers.indices.contains(step) else { return }
        let player = tickPlayers[step]
        player.currentTime = 0
        player.play()
    }

    func play(down: Bool) {
        if down { press.impactOccurred(intensity: 0.8) }
        guard soundsOn, let player = down ? downPlayer : upPlayer else { return }
        player.currentTime = 0
        player.play()
    }

    private var soundsOn: Bool {
        let model = ReaderModel.shared
        return model.keySounds && !model.speech.isMuted
    }

    /// A short click as a WAV file: a noise tick and a damped knock.
    static func click(pitch: Double, length: Double) -> Data {
        let rate = 44_100.0
        let count = Int(rate * length)
        var generator = SystemRandomNumberGenerator()
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / rate
            let tick = Double.random(in: -1...1, using: &generator) * exp(-t / 0.0015)
            let knock = sin(2 * .pi * 180 * pitch * t) * exp(-t / 0.008)
            let body = sin(2 * .pi * 1_400 * pitch * t) * exp(-t / 0.003)
            let value = (0.5 * tick + 0.6 * knock + 0.3 * body) * 0.8
            samples[i] = Int16(max(-1, min(1, value)) * Double(Int16.max))
        }
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36) + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(rate)); add(UInt32(rate) * 2); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(bytes)
        samples.forEach { add($0) }
        return data
    }
}

/// The radio's knob: the reading volume (Speaker tab). Turn it around its
/// middle like a real knob: clockwise is louder. Moves in steps, each with a
/// tick you hear and feel. The reading volume is on top of the phone's own.
struct VolumeKnob: View {
    @Binding var volume: Double
    let dark: Bool
    var size: CGFloat = 64
    /// The same knob turns other things too (the Read tab's text size).
    var title = "VOLUME"
    var steps = Self.steps
    /// The step drawn as the long mark: the top for volume, 1.0× for speed.
    var markedStep: Int?
    var spoken: (Double) -> String = { "\(Int(($0 * 100).rounded())) percent" }
    /// What it's set to, in small letters under the title (the Read tab's
    /// SPACING "relaxed", PAGE "soft"); nil for none.
    var reading: String? = nil

    static let steps = 20                       // 0…100% in 5% steps; also the ticks' pitches

    @State private var lastAngle: Double?
    @State private var turning: Double?

    /// 0…1 along the knob's travel.
    private var position: Double { min(max(volume, 0), 1) }
    private var step: Int { Int((position * Double(steps)).rounded()) }
    private var angle: Angle { .degrees(-135 + position * 270) }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                scale
                knob
            }
            .frame(width: size + 30, height: size + 30)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { drag in
                        let middle = CGPoint(x: (size + 30) / 2, y: (size + 30) / 2)
                        let angle = Self.pointerAngle(drag.location, around: middle)
                        let current = turning ?? position
                        if let angle, let lastAngle {
                            let turned = Self.turn(current, from: lastAngle, to: angle)
                            turning = turned
                            set(turned)
                        } else {
                            turning = current
                        }
                        lastAngle = angle
                    }
                    .onEnded { _ in
                        lastAngle = nil
                        turning = nil
                    }
            )

            Text(title)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .tracking(1.5)
                .foregroundStyle(dark ? Color.white.opacity(0.55) : Color.black.opacity(0.5))
            if let reading {
                Text(reading)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(dark ? Color.white.opacity(0.8) : Color.black.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title.capitalized)
        .accessibilityValue(spoken(position))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(position + 1 / Double(steps))
            case .decrement: set(position - 1 / Double(steps))
            @unknown default: break
            }
        }
    }

    /// Snaps to the nearest step; each new step ticks.
    private func set(_ value: Double) {
        let newStep = Int((min(max(value, 0), 1) * Double(steps)).rounded())
        guard newStep != step else { return }
        volume = Double(newStep) / Double(steps)
        KeyClick.shared.tick(step: Int((Double(newStep) / Double(steps) * Double(Self.steps)).rounded()))
    }

    /// The finger's angle around the knob's middle, or nil right at the middle,
    /// where the angle jumps about.
    static func pointerAngle(_ point: CGPoint, around middle: CGPoint) -> Double? {
        let dx = point.x - middle.x, dy = point.y - middle.y
        guard hypot(dx, dy) > 10 else { return nil }
        return atan2(dy, dx)
    }

    /// The position after the finger moved around the knob from one angle to
    /// another: 270° of travel covers the whole range, held at both ends.
    static func turn(_ position: Double, from: Double, to: Double) -> Double {
        var delta = to - from
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        return min(max(position + delta / (1.5 * .pi), 0), 1)
    }

    private var scale: some View {
        ZStack {
            ForEach(0...steps, id: \.self) { mark in
                let lit = Double(mark) / Double(steps) <= position + 0.001
                let isNormal = mark == (markedStep ?? steps)
                Capsule()
                    .fill(lit ? (dark ? Color.white.opacity(0.85) : Color.black.opacity(0.7))
                              : (dark ? Color.white.opacity(0.18) : Color.black.opacity(0.15)))
                    // A selector with a few clicks (SPACING, PAGE) gets a long mark at each.
                    .frame(width: isNormal ? 3 : 2, height: isNormal || mark % 5 == 0 || steps <= 8 ? 8 : 5)
                    .offset(y: -(size / 2 + 9))
                    .rotationEffect(.degrees(-135 + Double(mark) * 270 / Double(steps)))
            }
        }
    }

    private var knob: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(stops: [.init(color: Color(white: 0.62), location: 0),
                                             .init(color: .black, location: 0.7)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.45), radius: 2, x: 1, y: 2)
                .shadow(color: .black.opacity(0.2), radius: 4, x: 3, y: 5)
            ForEach(0..<36, id: \.self) { ridge in
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 1, height: 5)
                    .offset(y: -(size / 2 - 3))
                    .rotationEffect(.degrees(Double(ridge) * 10))
            }
            .rotationEffect(angle)
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.06)],
                                     startPoint: .top, endPoint: .bottom))
                .padding(10)
            Capsule()
                .fill(Color.white.opacity(0.9))
                .frame(width: 4, height: 13)
                .offset(y: -(size / 2 - 19))
                .rotationEffect(angle)
        }
        .frame(width: size, height: size)
        .animation(nil, value: volume)
    }
}

/// A quick side-to-side shake (nothing to read).
struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 4), y: 0))
    }
}

// MARK: - The amber display

/// A key going down or coming up, for the display that names it.
struct KeyPress {
    var systemImage: String?
    var number: Int?
    var pressed: Bool
}

private struct KeyPressReportKey: EnvironmentKey {
    static let defaultValue: ((KeyPress) -> Void)? = nil
}

extension EnvironmentValues {
    /// Told when a tray key goes down or comes up (the Speaker tab's display names it).
    var keyPressReport: ((KeyPress) -> Void)? {
        get { self[KeyPressReportKey.self] }
        set { self[KeyPressReportKey.self] = newValue }
    }
}

/// The radio's little window, like a tape counter: amber on dark glass, as on
/// the Mac's big window and mini speaker. Names the key you press and says
/// what it does; otherwise shows what's happening, the speed and the voice.
struct SpeakerDisplay: View {
    struct Line: Equatable {
        var symbol: String?
        var title: String
        var detail: String
    }

    let line: Line
    private static let amber = Color(red: 1, green: 0.70, blue: 0.28)

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if let symbol = line.symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                }
                Text(verbatim: line.title)
            }
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Self.amber)
                .shadow(color: Self.amber.opacity(0.6), radius: 3)
            Text(verbatim: line.detail)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Self.amber.opacity(0.7))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .truncationMode(.tail)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.05)],
                                     startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: .black.opacity(0.8), radius: 3, y: 2)))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(LinearGradient(colors: [.black.opacity(0.5), .white.opacity(0.25)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - Tab switch

/// The thin switch that moves between Speaker, Listen and Read, in place of
/// the system's tab bar. It's made like the key trays above it: a dark,
/// sunken groove with a light key cap that slides along it, so it reads as
/// one more row of the radio's keys. Each tab puts it under its own keys;
/// when the tab changes, the cap slides over from the tab you came from.
struct TabSwitch: View {
    @EnvironmentObject private var model: ReaderModel
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 40
    /// Where the cap is drawn; nil until this tab's switch appears, so it
    /// starts at the tab you came from and slides here.
    @State private var shownTab: ReaderModel.Tab?
    /// The tab whose switch was last on screen.
    @MainActor private static var lastShown: ReaderModel.Tab?

    private static let tabs: [(tab: ReaderModel.Tab, title: String)] = [
        (.speaker, "Speaker"), (.listen, "Listen"), (.read, "Read"),
    ]

    private var capIndex: Int {
        let tab = shownTab ?? Self.lastShown ?? model.tab
        return Self.tabs.firstIndex { $0.tab == tab } ?? 0
    }

    var body: some View {
        GeometryReader { geometry in
            let width = (geometry.size.width - 8) / CGFloat(Self.tabs.count)
            ZStack(alignment: .leading) {
                // The groove, sunk into the panel like the key trays.
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color(white: 0.09).shadow(.inner(color: .black.opacity(0.7), radius: 3, y: 2)))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.12)))

                // The cap: a raised key, the same as the tray keys.
                KeyCap(down: false)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.45)).offset(y: 2))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                    .frame(width: width)
                    .padding(4)
                    .offset(x: width * CGFloat(capIndex))
                    .allowsHitTesting(false)

                HStack(spacing: 0) {
                    ForEach(Self.tabs, id: \.tab) { item in
                        segment(item.tab, title: item.title, on: Self.tabs[capIndex].tab == item.tab)
                    }
                }
                .padding(4)
            }
        }
        // Grows with the text size up to a point, like the Read tab's Paste
        // button: at the accessibility sizes it would crowd out the keys.
        .frame(height: min(height, 54))
        .frame(maxWidth: 400)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear {
            withAnimation(.spring(duration: 0.3, bounce: 0.15)) { shownTab = model.tab }
            Self.lastShown = model.tab
        }
        .onDisappear { shownTab = nil }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    private func segment(_ tab: ReaderModel.Tab, title: String, on: Bool) -> some View {
        Button {
            guard model.tab != tab else { return }
            Self.lastShown = model.tab
            model.tab = tab
        } label: {
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color(white: 0.2) : Color(white: 0.62))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.15), value: on)
        }
        .buttonStyle(SegmentStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
        .accessibilityHint(model.tab == tab ? "" : "Switches to the \(title) tab")
    }

    /// Clicks like the tray keys when a finger goes down and comes up.
    private struct SegmentStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .onChange(of: configuration.isPressed) { KeyClick.shared.play(down: configuration.isPressed) }
        }
    }
}
