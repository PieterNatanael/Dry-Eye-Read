//
//  SettingsView.swift
//  Just Tell Me
//
//  Supporter (first), language, voice, looks, the speaker's sounds and light,
//  and how to read from other apps, in the Tape look of the cassette deck.
//

import SwiftUI
import AVFoundation

struct SettingsView: View {
    @EnvironmentObject private var model: ReaderModel
    @ObservedObject private var store = SupporterStore.shared
    @Environment(\.dismiss) private var dismiss

    /// The voice menu: Supporters choose any voice; everyone else hears the best
    /// voice for their language and sees the rest marked for Supporters.
    private var voiceSelection: Binding<String?> {
        Binding(
            get: { model.effectiveVoiceID },
            set: { newValue in
                if model.isSupporter {
                    model.voiceID = newValue
                } else if newValue != model.defaultVoiceID {
                    model.supporterHost = .settings
                }
            }
        )
    }

    #if DEBUG
    /// The Testing switch: saves the same setting as the -Debug.forceSupporter
    /// launch argument, then rechecks so the app unlocks or locks at once.
    private var testSupporter: Binding<Bool> {
        Binding(
            get: { UserDefaults.standard.bool(forKey: "Debug.forceSupporter") },
            set: { on in
                UserDefaults.standard.set(on, forKey: "Debug.forceSupporter")
                Task { await store.refreshEntitlements() }
            }
        )
    }
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Group {
                // First, so it's the first thing people see in Settings.
                Section {
                    Button {
                        model.supporterHost = .settings
                    } label: {
                        SupporterPlate(isSupporter: store.isSupporter)
                    }
                    .listRowBackground(TapeWindow())
                } footer: {
                    Text("Reading aloud, big text and Soft mode are free for everyone, always.")
                        .settingsNote()
                }

                Section {
                    Picker("Language", selection: $model.language) {
                        ForEach(model.languages, id: \.self) { code in
                            Text(SpeechReader.languageName(code)).tag(code)
                        }
                    }
                    Picker("Voice", selection: voiceSelection) {
                        ForEach(model.voices, id: \.identifier) { voice in
                            let locked = !model.isSupporter && voice.identifier != model.defaultVoiceID
                            Text(SpeechReader.label(for: voice) + (locked ? " · Supporter" : ""))
                                .tag(Optional(voice.identifier))
                        }
                    }
                    HStack {
                        Text("Speed")
                        Slider(value: $model.speed, in: ReaderModel.speedRange, step: 0.1)
                        Text(String(format: "%.1f×", model.speed)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    Toggle("Match the voice to the language", isOn: $model.matchVoiceToLanguage)
                } header: {
                    SettingsHeading("Voice")
                } footer: {
                    Text(model.matchVoiceToLanguage
                         ? "Text and answers in another language are read by a voice for that language."
                         : "Your voice reads everything, even text and answers in other languages.")
                        .settingsNote()
                }

                Section {
                    ForEach(AIPreset.allCases) { preset in
                        NavigationLink {
                            ClaudeButtonEditor(preset: preset)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title).font(.headline)
                                    Text(preset.explanation).foregroundStyle(.secondary).lineLimit(3)
                                    if let adjustment = (model.claudeButtons[preset] ?? ClaudeButtonSetup()).adjustmentSummary {
                                        Text(adjustment).font(.footnote).foregroundStyle(.tint)
                                    }
                                }
                            } icon: {
                                Image(systemName: preset.systemImage)
                                    .font(.title2)
                                    .foregroundStyle(.tint)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    NavigationLink {
                        AnswerLanguageList(selection: $model.answerLanguage)
                    } label: {
                        LabeledContent("Claude answers in",
                                       value: model.answerLanguage.map(SpeechReader.answerLanguageName) ?? "Same as the text")
                    }
                } header: {
                    SettingsHeading("The 1, 2 and 3 keys")
                } footer: {
                    Text(model.isSupporter
                         ? "Claude makes these from your text, then reads them to you. It can make mistakes. Tap a key to make it shorter or longer, tell Claude a wish, or make it your own. You can also hold a key. Choose a language for the answers and Claude translates too; a voice for that language reads them."
                         : "Claude makes these from your text, then reads them to you. They're for Supporters. Tap a key to set it up.")
                        .settingsNote()
                }

                AppearanceSettings()

                SpeakerColorSettings()

                Section {
                    Toggle("Reading line in the Read tab", isOn: $model.readingLine)
                    Toggle("Click sounds", isOn: $model.keySounds)
                    Toggle("Light up the speaker while it reads", isOn: $model.bigLight)
                } header: {
                    SettingsHeading("Speaker and Read")
                } footer: {
                    Text("The light makes the speaker's holes glow with each word, which is easier to see than the small status light.")
                        .settingsNote()
                }

                Section {
                    Toggle("Tidy up pasted text automatically", isOn: $model.autoTidy)
                } header: {
                    SettingsHeading("Pasted text")
                } footer: {
                    Text(verbatim: "Removes Bible footnote letters like [a], makes verse numbers small so they aren't read aloud, and turns ChatGPT's ** and # signs into plain text as soon as you paste or share. Off: tap the wand (Tidy Up) when you want it. Original puts back what you pasted.")
                        .settingsNote()
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("In Safari, Mail, Notes or any app:")
                        Label("Select text or open a web page, tap Share, then Just Tell Me. It reads right there.", systemImage: "square.and.arrow.up")
                        Label("Or copy it, open Just Tell Me and press Paste.", systemImage: "doc.on.clipboard")
                        Text("Don't see Just Tell Me? Swipe the app row in the Share sheet to the end, tap More, and turn it on.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SettingsHeading("Read from any app")
                }

                Section {
                    Text("Your iPhone has free Enhanced and Premium voices that sound much more natural. Download them in Settings › Accessibility › Spoken Content › Voices. They then appear in the Voice menu.")
                        .font(.callout)
                } header: {
                    SettingsHeading("Better voices")
                }

                Section {
                    Button("Play the welcome again") {
                        model.playWelcome()
                        dismiss()
                    }
                } footer: {
                    Text("Hear how Just Tell Me works. It replaces the text you have now.")
                        .settingsNote()
                }

                Section {
                    Link("Terms of Use", destination: SupporterLinks.terms)
                    Link("Privacy Policy", destination: SupporterLinks.privacy)
                } footer: {
                    Text("Just Tell Me \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                        .settingsNote()
                }

                #if DEBUG
                // Development builds only (run from Xcode): use the app as a Supporter
                // without buying. Not in App Store or TestFlight builds, so there's
                // nothing to switch back before submitting.
                Section {
                    Toggle("Act as Supporter", isOn: testSupporter)
                } header: {
                    SettingsHeading("Testing")
                } footer: {
                    Text("Only in builds run from Xcode. App Store builds never have this switch. The Claude buttons still need a real Supporter purchase, which is free with a Sandbox account.")
                        .settingsNote()
                }
                #endif
                }
                .listRowBackground(Tape.paper)
            }
            .tapeForm()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .environment(\.tapeLook, true)
        .supporterSheet(.settings)
    }
}

// MARK: - Setting up the 1, 2 and 3 keys

/// "Set Up Key 1…" when holding a Claude key on the Speaker or Listen tab.
struct ClaudeButtonSetupMenuItem: View {
    @EnvironmentObject private var model: ReaderModel
    let preset: AIPreset

    var body: some View {
        Button("Set Up Key \(preset.number)…", systemImage: "slider.horizontal.3") {
            model.editingClaudeButton = preset
        }
    }
}

/// One Claude key, set up the way the person likes: the built-in one with a
/// length and a wish for Claude, or a key of their own.
struct ClaudeButtonEditor: View {
    @EnvironmentObject private var model: ReaderModel
    let preset: AIPreset

    @Environment(\.tapeLook) private var tapeLook

    private var setup: ClaudeButtonSetup { model.claudeButtons[preset] ?? ClaudeButtonSetup() }

    private func binding<Value>(_ path: WritableKeyPath<ClaudeButtonSetup, Value>) -> Binding<Value> {
        Binding(get: { setup[keyPath: path] },
                set: { var changed = setup; changed[keyPath: path] = $0; model.claudeButtons[preset] = changed })
    }

    /// A text binding that stops at the server's limit.
    private func limited(_ path: WritableKeyPath<ClaudeButtonSetup, String>, _ max: Int) -> Binding<String> {
        Binding(get: { setup[keyPath: path] },
                set: { var changed = setup; changed[keyPath: path] = String($0.prefix(max)); model.claudeButtons[preset] = changed })
    }

    var body: some View {
        Form {
            Group {
            Section {
                Picker("Key \(preset.number)", selection: binding(\.isCustom)) {
                    Text(preset.builtInTitle).tag(false)
                    Text("My own").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(setup.isCustom
                     ? (setup.usesCustom ? "Claude does what you write below with the text you're reading."
                                         : "Write what Claude should do with your text. Until then, this key stays \(preset.builtInTitle).")
                     : preset.builtInExplanation)
                    .settingsNote()
            }

            if setup.isCustom {
                Section {
                    TextField("Name", text: limited(\.name, ClaudeButtonSetup.maxName), prompt: Text("For example: Quiz me"))
                } header: {
                    SettingsHeading("Name")
                }
                Section {
                    TextField("What Claude should do", text: limited(\.instructions, ClaudeButtonSetup.maxInstructions),
                              prompt: Text("For example: Ask me three questions to check I understood it."), axis: .vertical)
                        .lineLimit(4...10)
                } header: {
                    SettingsHeading("What Claude should do with the text")
                } footer: {
                    counter(setup.instructions, ClaudeButtonSetup.maxInstructions).settingsNote()
                }
                Section {
                    ForEach(ClaudeButtonSetup.examples) { example in
                        Button {
                            var changed = setup
                            changed.name = example.name
                            changed.instructions = example.instructions
                            model.claudeButtons[preset] = changed
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(example.name).foregroundStyle(.primary)
                                Text(example.instructions).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                } header: {
                    SettingsHeading("Start from an example")
                }
            } else {
                Section {
                    TextField("Also tell Claude", text: limited(\.note, ClaudeButtonSetup.maxNote),
                              prompt: Text("For example: focus on dates and amounts"), axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    SettingsHeading("Also tell Claude")
                } footer: {
                    counter(setup.note, ClaudeButtonSetup.maxNote,
                            otherwise: "A short wish for this key. Claude still answers in plain sentences, made for listening.")
                        .settingsNote()
                }
            }

            Section {
                Picker("Length", selection: binding(\.length)) {
                    ForEach(ClaudeButtonSetup.Length.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            } header: {
                SettingsHeading("Length")
            }

            if setup.isAdjusted {
                Section {
                    Button("Reset to \(preset.builtInTitle)", role: .destructive) {
                        model.claudeButtons[preset] = ClaudeButtonSetup()
                    }
                }
            }

            if !model.isSupporter {
                Section {
                    Button("The Claude keys are for Supporters") { model.supporterHost = .settings }
                } footer: {
                    Text("You can set them up now; they work once you're a Supporter.")
                        .settingsNote()
                }
            }
            }
            .listRowBackground(tapeLook ? Tape.paper : nil)
        }
        .tapeForm()
        .navigationTitle("Key \(preset.number)")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Characters used, once the text gets near its limit.
    private func counter(_ text: String, _ max: Int, otherwise: String = "") -> Text {
        text.count > max * 3 / 4 ? Text("\(text.count) of \(max) characters") : Text(otherwise)
    }
}

// MARK: - The Tape look

/// Settings dressed like the cassette deck in the ButtonStyle playground:
/// brushed aluminium (graphite when the page is dark), headings stamped into
/// the metal, rows on cassette-label paper and a warm amber light. All
/// lettering keeps 4.5:1 contrast or more.
enum Tape {
    static let amber = Color(rgb(0xFFB347))
    /// Amber that still reads as text: burnt on the light metal and paper, bright on the dark.
    static let tint = adaptive(0x8A4A08, 0xFFB347)
    /// Row backing: cassette-label paper, or a dark panel when dark.
    static let paper = adaptive(0xF4EEDF, 0x2C2E32)
    /// Stamped headings.
    static let lettering = adaptive(0x3A3D40, 0xBAC0C5)
    /// Notes under the sections.
    static let note = adaptive(0x45484B, 0xAAB0B5)

    static func rgb(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
    }
}

private struct TapeLookKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// On inside Settings: sections shared with the "Aa" sheet take the Tape look only here.
    var tapeLook: Bool {
        get { self[TapeLookKey.self] }
        set { self[TapeLookKey.self] = newValue }
    }
}

/// A section heading: stamped into the metal in Settings, plain elsewhere.
struct SettingsHeading: View {
    let text: String
    @Environment(\.tapeLook) private var tapeLook
    @Environment(\.colorScheme) private var colorScheme

    init(_ text: String) { self.text = text }

    var body: some View {
        if tapeLook {
            Text(verbatim: text.uppercased())
                .font(.caption.weight(.bold))
                .fontWidth(.expanded)
                .tracking(0.6)
                .foregroundStyle(Tape.lettering)
                .shadow(color: colorScheme == .dark ? .black.opacity(0.9) : .white.opacity(0.8), radius: 0, y: 1)
                .textCase(nil)
                .accessibilityLabel(text)
                .accessibilityAddTraits(.isHeader)
        } else {
            Text(verbatim: text)
        }
    }
}

private struct SettingsNote: ViewModifier {
    @Environment(\.tapeLook) private var tapeLook

    func body(content: Content) -> some View {
        if tapeLook { content.foregroundStyle(Tape.note) } else { content }
    }
}

private struct TapeForm: ViewModifier {
    @Environment(\.tapeLook) private var tapeLook

    func body(content: Content) -> some View {
        if tapeLook {
            content
                .scrollContentBackground(.hidden)
                .background(TapeMetal())
                .tint(Tape.tint)
        } else {
            content
        }
    }
}

extension View {
    /// A note under a section, dark enough to read on the metal.
    func settingsNote() -> some View { modifier(SettingsNote()) }
    /// Brushed metal behind the form and the amber tint, inside Settings.
    func tapeForm() -> some View { modifier(TapeForm()) }
}

/// Brushed aluminium, or brushed graphite when dark.
struct TapeMetal: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        Canvas { ctx, size in
            let stops: [UInt32] = dark ? [0x1F2124, 0x161719, 0x1C1E21, 0x131416]
                                       : [0xDFE2E4, 0xC6CACD, 0xD5D8DA, 0xBABEC2]
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: stops.map { Color(Tape.rgb($0)) }),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            var seed: UInt64 = 42
            func rnd() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 33) / Double(1 << 31)
            }
            var y: CGFloat = 0
            while y < size.height {
                let o = rnd()
                let streak: Color = o > 0.5 ? .white.opacity((o - 0.5) * (dark ? 0.09 : 0.45))
                                            : .black.opacity((0.5 - o) * (dark ? 0.3 : 0.10))
                let x = CGFloat(rnd()) * size.width * 0.3
                ctx.fill(Path(CGRect(x: x, y: y, width: size.width * (0.7 + rnd() * 0.3), height: 0.6)),
                         with: .color(streak))
                y += 0.8 + CGFloat(rnd()) * 1.4
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The smoked cassette window behind the Supporter row.
struct TapeWindow: View {
    var body: some View {
        LinearGradient(colors: [Color(Tape.rgb(0x34363A)), Color(Tape.rgb(0x111214))],
                       startPoint: .top, endPoint: .bottom)
            .overlay(LinearGradient(colors: [.white.opacity(0.10), .clear],
                                    startPoint: .topLeading, endPoint: .center))
    }
}

/// The Supporter row: a glowing amber heart in the dark window.
private struct SupporterPlate: View {
    let isSupporter: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "heart.fill")
                .font(.title2)
                .foregroundStyle(Tape.amber)
                .shadow(color: Tape.amber.opacity(0.8), radius: 6)
            VStack(alignment: .leading, spacing: 3) {
                Text(isSupporter ? "You're a Supporter" : "Become a Supporter")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(isSupporter ? "Thank you for keeping Just Tell Me going."
                                 : "Claude on the 1, 2 and 3 keys, every voice, all colors and themes.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}


/// Every language there's a voice for, the phone's own languages first.
private struct AnswerLanguageList: View {
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tapeLook) private var tapeLook
    private let languages = SpeechReader.answerLanguages()

    var body: some View {
        List {
            Section {
                row(nil, "Same as the text")
            } footer: {
                Text("Claude answers in the language of your text.").settingsNote()
            }
            Section {
                ForEach(languages.yours, id: \.self) { row($0, SpeechReader.answerLanguageName($0)) }
            } header: {
                SettingsHeading("Your languages")
            }
            Section {
                ForEach(languages.others, id: \.self) { row($0, SpeechReader.answerLanguageName($0)) }
            } header: {
                SettingsHeading("Other languages")
            }
        }
        .tapeForm()
        .navigationTitle("Claude answers in")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ code: String?, _ name: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if selection == code {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(tapeLook ? Tape.paper : nil)
        .accessibilityAddTraits(selection == code ? .isSelected : [])
    }
}
