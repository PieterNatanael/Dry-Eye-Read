//
//  ContentView.swift
//  Just Tell Me
//
//  The three tabs: Speaker (listen with one thumb), Listen (the whole text and
//  every control) and Read (big text, no sound). Plus what every tab shares:
//  the Supporter sheet, Claude's error messages and Save Audio's progress.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ReaderModel
    @EnvironmentObject private var exporter: AudioExporter
    @AppStorage("chosenFirstTab") private var chosenFirstTab = false
    @EnvironmentObject private var speech: SpeechReader
    @State private var showingVoiceSettings = false

    var body: some View {
        TabView(selection: $model.tab) {
            SpeakerTab()
                .tabItem { Label("Speaker", systemImage: "hifispeaker.fill") }
                .tag(ReaderModel.Tab.speaker)
            ListenTab()
                .tabItem { Label("Listen", systemImage: "headphones") }
                .tag(ReaderModel.Tab.listen)
            ReadTab()
                .tabItem { Label("Read", systemImage: "eye") }
                .tag(ReaderModel.Tab.read)
        }
        .preferredColorScheme(model.effectiveTheme.colorScheme)
        .supporterSheet(.main)
        .alert(model.aiError?.title ?? "", isPresented: Binding(
            get: { model.aiError != nil },
            set: { if !$0 { model.aiError = nil } }
        )) {
            if model.aiError == .notSupporter {
                Button("Open Supporter") { model.showingSupporter = true }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.aiError?.message ?? "")
        }
        .sheet(isPresented: Binding(
            get: { exporter.state != .idle },
            set: { if !$0 { exporter.cancel(); exporter.reset() } }
        )) {
            ExportSheet(exporter: exporter)
                .presentationDetents([.height(300)])
                .interactiveDismissDisabled(exporter.isWorking)
        }
        .alert("This voice didn't start", isPresented: $speech.voiceFailed) {
            Button("Open Settings") { showingVoiceSettings = true }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Its voice data may be missing. Choose another voice, or download it again in the iPhone's Settings › Accessibility › Spoken Content › Voices.")
        }
        .sheet(isPresented: $showingVoiceSettings) { SettingsView() }
        .sheet(item: $model.editingClaudeButton) { preset in
            NavigationStack {
                ClaudeButtonEditor(preset: preset)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.editingClaudeButton = nil }
                        }
                    }
            }
        }
        .task { await chooseFirstTab() }
        .onAppear { model.takeSharedText() }
    }

    /// The first time this version opens: people who had Dry Eye Read start on
    /// Read, the big-text screen they know; new people start on Speaker.
    private func chooseFirstTab() async {
        guard !chosenFirstTab else { return }
        chosenFirstTab = true
        if await SupporterStore.downloadedBeforeToday() {
            model.tab = .read
        }
    }
}

/// Shows the Supporter sheet when a locked button asks for it here: over the
/// tabs, or over the sheet this is attached to.
struct SupporterSheet: ViewModifier {
    @EnvironmentObject private var model: ReaderModel
    let host: ReaderModel.SupporterHost

    func body(content: Content) -> some View {
        content
            .environment(\.supporterHost, host)
            .sheet(isPresented: Binding(
                get: { model.supporterHost == host },
                set: { if !$0 && model.supporterHost == host { model.supporterHost = nil } }
            )) {
                NavigationStack {
                    ScrollView { SupporterView() }
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { model.supporterHost = nil }
                            }
                        }
                }
            }
    }
}

private struct SupporterHostKey: EnvironmentKey {
    static let defaultValue = ReaderModel.SupporterHost.main
}

extension EnvironmentValues {
    /// Which screen a locked button in this view opens the Supporter sheet over.
    var supporterHost: ReaderModel.SupporterHost {
        get { self[SupporterHostKey.self] }
        set { self[SupporterHostKey.self] = newValue }
    }
}

extension View {
    func supporterSheet(_ host: ReaderModel.SupporterHost) -> some View {
        modifier(SupporterSheet(host: host))
    }
}

/// Save Audio: progress, then the Share sheet for the finished file.
struct ExportSheet: View {
    @ObservedObject var exporter: AudioExporter

    var body: some View {
        VStack(spacing: 14) {
            switch exporter.state {
            case .working(let seconds):
                ProgressView().controlSize(.large)
                Text("Making the audio file…").font(.headline)
                Text(seconds < 1 ? "Starting" : "\(Self.duration(seconds)) of audio so far")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button("Cancel", role: .cancel) { exporter.cancel(); exporter.reset() }
            case .done(let url, let seconds):
                Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(.green)
                Text("\(Self.duration(seconds)) of audio is ready").font(.headline)
                ShareLink(item: url) {
                    Label("Save or Send", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button("Done") { exporter.reset() }
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(.orange)
                Text("Couldn't make the audio file").font(.headline)
                Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("OK") { exporter.reset() }
            case .idle:
                EmptyView()
            }
        }
        .padding(24)
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s < 60 ? "\(s) sec" : String(format: "%d:%02d", s / 60, s % 60)
    }
}
