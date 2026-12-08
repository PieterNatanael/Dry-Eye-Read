//
//  SettingsView.swift
//  Just Tell Me
//
//  Language, voice, looks, the speaker's sounds and light, Supporter, and how
//  to read from other apps.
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
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title).font(.headline)
                                Text(preset.explanation).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: preset.systemImage)
                                .font(.title2)
                                .foregroundStyle(.tint)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("The 1, 2 and 3 keys")
                } footer: {
                    Text(model.isSupporter
                         ? "Claude makes these from your text, then reads them to you. It can make mistakes."
                         : "Claude makes these from your text, then reads them to you. They're for Supporters.")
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

                Section {
                    Button {
                        model.supporterHost = .settings
                    } label: {
                        Label(store.isSupporter ? "Supporter ♥" : "Become a Supporter", systemImage: "heart.fill")
                    }
                } footer: {
                    Text("Reading aloud, big text and Soft mode are free for everyone, always.")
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
