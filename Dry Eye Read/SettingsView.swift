//
//  SettingsView.swift
//  Just Tell Me
//
//  Supporter (first), language, voice, looks, the speaker's sounds and light,
//  and how to read from other apps.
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

    var body: some View {
        NavigationStack {
            Form {
                // First, so it's the first thing people see in Settings.
                Section {
                    Button {
                        model.supporterHost = .settings
                    } label: {
                        Label(store.isSupporter ? "Supporter ♥" : "Become a Supporter", systemImage: "heart.fill")
                    }
                } footer: {
                    Text("Reading aloud, big text and Soft mode are free for everyone, always.")
                }

                Section("Voice") {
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
                } header: {
                    Text("The 1, 2 and 3 keys")
                } footer: {
                    Text(model.isSupporter
                         ? "Claude makes these from your text, then reads them to you. It can make mistakes. Tap a key to make it shorter or longer, tell Claude a wish, or make it your own. You can also hold a key."
                         : "Claude makes these from your text, then reads them to you. They're for Supporters. Tap a key to set it up.")
                }

                AppearanceSettings()

                SpeakerColorSettings()

                Section {
                    Toggle("Reading line in the Read tab", isOn: $model.readingLine)
                    Toggle("Click sounds", isOn: $model.keySounds)
                    Toggle("Light up the speaker while it reads", isOn: $model.bigLight)
                } header: {
                    Text("Speaker and Read")
                } footer: {
                    Text("The light makes the speaker's holes glow with each word, which is easier to see than the small status light.")
                }

                Section {
                    Toggle("Tidy up pasted text automatically", isOn: $model.autoTidy)
                } header: {
                    Text("Pasted text")
                } footer: {
                    Text(verbatim: "Removes Bible footnote letters like [a], makes verse numbers small so they aren't read aloud, and turns ChatGPT's ** and # signs into plain text as soon as you paste or share. Off: tap the wand (Tidy Up) when you want it. Original puts back what you pasted.")
                }

                Section("Read from any app") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("In Safari, Mail, Notes or any app:")
                        Label("Select text or open a web page, tap Share, then Just Tell Me. It reads right there.", systemImage: "square.and.arrow.up")
                        Label("Or copy it, open Just Tell Me and press Paste.", systemImage: "doc.on.clipboard")
                        Text("Don't see Just Tell Me? Swipe the app row in the Share sheet to the end, tap More, and turn it on.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Better voices") {
                    Text("Your iPhone has free Enhanced and Premium voices that sound much more natural. Download them in Settings › Accessibility › Spoken Content › Voices. They then appear in the Voice menu.")
                        .font(.callout)
                }

                Section {
                    Link("Terms of Use", destination: SupporterLinks.terms)
                    Link("Privacy Policy", destination: SupporterLinks.privacy)
                } footer: {
                    Text("Just Tell Me \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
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
            }

            if setup.isCustom {
                Section("Name") {
                    TextField("Name", text: limited(\.name, ClaudeButtonSetup.maxName), prompt: Text("For example: Quiz me"))
                }
                Section {
                    TextField("What Claude should do", text: limited(\.instructions, ClaudeButtonSetup.maxInstructions),
                              prompt: Text("For example: Ask me three questions to check I understood it."), axis: .vertical)
                        .lineLimit(4...10)
                } header: {
                    Text("What Claude should do with the text")
                } footer: {
                    counter(setup.instructions, ClaudeButtonSetup.maxInstructions)
                }
                Section("Start from an example") {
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
                }
            } else {
                Section {
                    TextField("Also tell Claude", text: limited(\.note, ClaudeButtonSetup.maxNote),
                              prompt: Text("For example: focus on dates and amounts"), axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("Also tell Claude")
                } footer: {
                    counter(setup.note, ClaudeButtonSetup.maxNote,
                            otherwise: "A short wish for this key. Claude still answers in plain sentences, made for listening.")
                }
            }

            Section("Length") {
                Picker("Length", selection: binding(\.length)) {
                    ForEach(ClaudeButtonSetup.Length.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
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
                }
            }
        }
        .navigationTitle("Key \(preset.number)")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Characters used, once the text gets near its limit.
    private func counter(_ text: String, _ max: Int, otherwise: String = "") -> Text {
        text.count > max * 3 / 4 ? Text("\(text.count) of \(max) characters") : Text(otherwise)
    }
}
