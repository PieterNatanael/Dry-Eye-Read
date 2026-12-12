//
//  ReaderModel.swift
//  Just Tell Me
//
//  The text and the reading settings, saved between launches, plus the actions
//  the three tabs share (Speaker, Listen and Read all show the same text).
//

import UIKit
import AVFoundation
import Combine
import os

let inputLog = Logger(subsystem: "PieterNatanael.Dry-Eye-Read", category: "input")

@MainActor
final class ReaderModel: ObservableObject {
    struct Paragraph: Identifiable {
        let id: Int
        let range: NSRange   // UTF-16 range in the full text
        let text: String
    }

    enum Tab: String { case speaker, listen, read }

    static let fontSizeRange: ClosedRange<Double> = 14...96
    static let speedRange: ClosedRange<Double> = 0.5...2.0

    let speech = SpeechReader()
    let exporter = AudioExporter()
    private let defaults = UserDefaults.standard

    @Published var text: String {
        didSet {
            guard text != oldValue else { return }
            saveTextSoon()
            // Typing in the Read tab while the text is being read (it keeps going
            // from another tab or the Lock Screen): stop, so the words and the
            // highlight don't drift apart.
            if answer == nil && speech.state != .idle { speech.stop() }
            updateTidyState()
            matchVoice()
        }
    }
    /// The text has Bible footnotes or ChatGPT formatting that Tidy Up would clean.
    @Published private(set) var canTidy = false
    /// The text as it was before Tidy Up, so Original can put it back. Gone
    /// once the text changes in any other way.
    @Published private(set) var untidiedText: String?
    private var tidiedText: String?
    private var tidyCheck: Task<Void, Never>?
    private var textSave: Task<Void, Never>?

    /// Long texts go to a file: iOS won't keep 4 MB or more in its settings.
    private static var textFile: URL {
        URL.applicationSupportDirectory.appendingPathComponent("text.txt")
    }

    private func saveTextSoon() {
        textSave?.cancel()
        textSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled else { return }
            self.saveText()
        }
    }

    func saveText() {
        if text.utf8.count < 1_000_000 {
            defaults.set(text, forKey: "text")
            try? FileManager.default.removeItem(at: Self.textFile)
        } else {
            try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try? text.write(to: Self.textFile, atomically: true, encoding: .utf8)
            defaults.removeObject(forKey: "text")
        }
    }
    @Published var fontSize: Double { didSet { defaults.set(fontSize, forKey: "fontSize") } }
    @Published var theme: ReadingTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    /// The radio's color on the Speaker tab, apart from the reading theme.
    @Published var speakerColor: SpeakerColor { didSet { defaults.set(speakerColor.rawValue, forKey: "speakerColor") } }
    @Published var readingFont: ReadingFont { didSet { defaults.set(readingFont.rawValue, forKey: "readingFont") } }
    @Published var boldText: Bool { didSet { defaults.set(boldText, forKey: "boldText") } }
    @Published var lineSpacing: LineSpacing { didSet { defaults.set(lineSpacing.rawValue, forKey: "lineSpacing") } }
    @Published var letterSpacing: LetterSpacing { didSet { defaults.set(letterSpacing.rawValue, forKey: "letterSpacing") } }
    /// Read tab: a soft band marks the line being read, to keep your place.
    @Published var readingLine: Bool { didSet { defaults.set(readingLine, forKey: "readingLine") } }
    /// Settings › Claude answers in: a language for every answer (it's
    /// translated too), or nil for the text's own language.
    @Published var answerLanguage: String? {
        didSet { defaults.set(answerLanguage ?? "", forKey: "answerLanguage") }
    }

    var style: ReadingStyle {
        ReadingStyle(theme: effectiveTheme, font: readingFont, bold: boldText, size: fontSize,
                     lineSpacing: lineSpacing, letterSpacing: letterSpacing, speaker: effectiveSpeakerColor)
    }
    @Published var speed: Double {
        didSet {
            defaults.set(speed, forKey: "speed")
            speech.restartWithNewSettings(voiceID: readingVoiceID, speed: speed)
        }
    }
    @Published var language: String {
        didSet {
            defaults.set(language, forKey: "language")
            matchVoice()
            if !voices.contains(where: { $0.identifier == voiceID }) {
                voiceID = voices.first?.identifier
            }
        }
    }
    @Published var voiceID: String? {
        didSet {
            defaults.set(voiceID, forKey: "voiceID")
            matchVoice()
            speech.restartWithNewSettings(voiceID: readingVoiceID, speed: speed)
        }
    }
    /// Read the text again and again until stopped (a Supporter feature).
    @Published var loopEnabled: Bool { didSet { defaults.set(loopEnabled, forKey: "loopEnabled") } }
    /// Reading volume, 0…1: the radio's knob, on top of the phone's own volume.
    @Published var volume: Double {
        didSet {
            defaults.set(volume, forKey: "volume")
            speech.setVolume(Float(volume))
        }
    }
    /// The speaker's keys click when pressed.
    @Published var keySounds: Bool { didSet { defaults.set(keySounds, forKey: "keySounds") } }
    /// The speaker's holes light up and ripple while reading. Off unless chosen.
    @Published var bigLight: Bool { didSet { defaults.set(bigLight, forKey: "bigLight") } }
    /// Off (the default): pasted text stays as it was until Tidy Up is tapped.
    /// On: text from Paste, the Share sheet or pasting into the text box is
    /// tidied right away (TextTidy).
    @Published var autoTidy: Bool { didSet { defaults.set(autoTidy, forKey: "autoTidy") } }
    /// The tab on screen, kept so the app opens where it was left.
    @Published var tab: Tab { didSet { defaults.set(tab.rawValue, forKey: "tab") } }

    // MARK: Supporter features
    //
    // Supporters can choose any voice, use Loop, pick any theme, save audio and
    // use the Claude buttons. Everyone else gets the best voice for their
    // language, no loop, and the Standard or Soft theme. A choice made while a
    // Supporter is kept, so it comes back if they support again.

    /// Mirror of SupporterStore.isSupporter.
    @Published private(set) var isSupporter: Bool
    private var supporterWatch: AnyCancellable?
    private var settingsShare: AnyCancellable?

    private func shareSettings() {
        SharedInbox.saveSettings(.init(voiceID: effectiveVoiceID, speed: speed, fontSize: fontSize, autoTidy: autoTidy))
    }

    /// Where the Supporter sheet shows: over the tabs, or over a sheet that's
    /// already open (iOS shows one sheet at a time from each screen).
    enum SupporterHost { case main, settings, looks }
    @Published var supporterHost: SupporterHost?

    /// The Supporter sheet over the tabs (any locked button there opens it).
    var showingSupporter: Bool {
        get { supporterHost != nil }
        set { supporterHost = newValue ? .main : nil }
    }

    var effectiveVoiceID: String? { isSupporter ? voiceID : defaultVoiceID }
    /// The voice that reads right now: the chosen one, unless what's being read
    /// is in another language (the text, or an answer asked for in one); then
    /// that language's best voice, so English isn't read with an Indonesian accent.
    var readingVoiceID: String? { matchedVoice?.identifier ?? effectiveVoiceID }
    /// The voice for what's being read when it's in another language than the
    /// chosen voice; nil when the chosen voice fits.
    @Published private(set) var matchedVoice: AVSpeechSynthesisVoice?
    /// Settings › Voice: on (the default), text and answers in another language
    /// get a voice for that language; off, the chosen voice reads everything.
    @Published var matchVoiceToLanguage: Bool {
        didSet {
            defaults.set(matchVoiceToLanguage, forKey: "matchVoiceToLanguage")
            matchVoice()
            speech.restartWithNewSettings(voiceID: readingVoiceID, speed: speed)
        }
    }
    /// The language matchedVoice was found for (looking voices up is slow).
    private var matchedFor: String?

    /// Finds the voice for what's being read: an answer's chosen language, or
    /// the language the text is written in.
    func matchVoice() {
        let code = answer?.language ?? SpeechReader.detectLanguage(readingText)
        let wanted = matchVoiceToLanguage ? code.flatMap { SpeechReader.sameLanguage($0, language) ? nil : $0 } : nil
        guard wanted != matchedFor else { return }
        matchedFor = wanted
        matchedVoice = wanted.flatMap(SpeechReader.bestVoice(for:))
    }
    var defaultVoiceID: String? { voices.first?.identifier }
    var effectiveTheme: ReadingTheme { isSupporter || theme.isFree ? theme : .system }
    /// Black unless a Supporter chose one of LBC's colors (a choice is kept
    /// if support ends, and comes back with it).
    var effectiveSpeakerColor: SpeakerColor { isSupporter || speakerColor.isFree ? speakerColor : .black }
    var loopActive: Bool { loopEnabled && isSupporter }

    /// Goes up each time there was nothing to read (the speaker shakes).
    @Published private(set) var nothingToReadCount = 0

    /// The text split into paragraphs, frozen when reading starts.
    @Published private(set) var paragraphs: [Paragraph] = []

    // MARK: Claude buttons (Supporter)

    /// Claude's answer, shown and read in place of the text until closed.
    @Published private(set) var answer: AIAnswer?
    /// The button whose answer is on its way.
    @Published private(set) var aiWorking: AIPreset?
    /// Shown as an alert.
    @Published var aiError: AIError?
    private var aiTask: Task<Void, Never>?

    /// Settings › the 1, 2 and 3 keys: how each is set up. Saved as it changes;
    /// the keys and requests read it (AIPreset.setup).
    @Published var claudeButtons: [AIPreset: ClaudeButtonSetup] =
        Dictionary(uniqueKeysWithValues: AIPreset.allCases.map { ($0, ClaudeButtonSetup.load($0)) }) {
        didSet {
            for (preset, setup) in claudeButtons where oldValue[preset] != setup { setup.save(for: preset) }
        }
    }
    /// The key being set up from a long press on 1, 2 or 3 (a sheet over the tabs).
    @Published var editingClaudeButton: AIPreset?

    /// What Play, Loop and Save Audio use: Claude's answer while one is shown, otherwise the text.
    var readingText: String { answer?.text ?? text }

    /// The paragraphs to show: frozen while reading, fresh otherwise.
    var shownParagraphs: [Paragraph] {
        speech.state == .idle ? Self.split(readingText) : paragraphs
    }

    /// A finished audio file waiting to be shared (Save Audio).
    @Published var audioToShare: URL?

    private var observers: [NSObjectProtocol] = []
    private var speechWatch: AnyCancellable?
    private var nowPlaying: NowPlaying?

    static let shared = ReaderModel()

    let languages = SpeechReader.availableLanguages()
    var voices: [AVSpeechSynthesisVoice] { SpeechReader.voices(forLanguage: language) }

    private static func clamped(_ value: Double?, to range: ClosedRange<Double>, default fallback: Double) -> Double {
        guard let value, value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    init() {
        // The file only exists when the last text was too long for settings.
        var savedText = (try? String(contentsOf: Self.textFile, encoding: .utf8)) ?? defaults.string(forKey: "text") ?? ""
        var firstTab = defaults.string(forKey: "tab").flatMap(Tab.init)
        // The very first launch with nothing saved: the welcome is ready to play,
        // on Listen, where each word lights up as it's read. Only once: text
        // someone already has is never replaced, and clearing it stays cleared.
        if !defaults.bool(forKey: "welcomeShown") {
            defaults.set(true, forKey: "welcomeShown")
            if savedText.isEmpty {
                savedText = Self.welcomeText
                defaults.set(savedText, forKey: "text")
                if firstTab == nil {
                    firstTab = .listen
                    defaults.set(Tab.listen.rawValue, forKey: "tab")
                }
            }
        }
        text = savedText
        fontSize = Self.clamped(defaults.object(forKey: "fontSize") as? Double, to: Self.fontSizeRange, default: 24)
        // Match when no page was chosen: with Black or White it looks just like
        // Standard, and a color chosen later tints the page (as on the Mac).
        theme = defaults.string(forKey: "theme").flatMap(ReadingTheme.init) ?? .match
        speakerColor = defaults.string(forKey: "speakerColor").flatMap(SpeakerColor.init) ?? .black
        readingFont = defaults.string(forKey: "readingFont").flatMap(ReadingFont.init) ?? .system
        boldText = defaults.bool(forKey: "boldText")
        lineSpacing = defaults.string(forKey: "lineSpacing").flatMap(LineSpacing.init) ?? .normal
        letterSpacing = defaults.string(forKey: "letterSpacing").flatMap(LetterSpacing.init) ?? .normal
        readingLine = defaults.bool(forKey: "readingLine")
        answerLanguage = defaults.string(forKey: "answerLanguage").flatMap { $0.isEmpty ? nil : $0 }
        matchVoiceToLanguage = defaults.object(forKey: "matchVoiceToLanguage") == nil || defaults.bool(forKey: "matchVoiceToLanguage")
        keySounds = defaults.object(forKey: "keySounds") as? Bool ?? true
        volume = min(max(defaults.object(forKey: "volume") as? Double ?? 1, 0), 1)
        bigLight = defaults.bool(forKey: "bigLight")
        autoTidy = defaults.bool(forKey: "autoTidy")
        loopEnabled = defaults.bool(forKey: "loopEnabled")
        tab = firstTab ?? .speaker
        isSupporter = SupporterStore.shared.isSupporter
        var savedSpeed = Self.clamped(defaults.object(forKey: "speed") as? Double, to: Self.speedRange, default: 1.0)
        if !defaults.bool(forKey: "speedIsMeasured") {
            // Speeds saved before the knob was measured meant rate = 0.5 × speed,
            // which reads much faster than it says (1.6 was really 2.8×). Keep
            // how fast it really sounded, within what the knob now offers.
            let real = SpeechReader.speed(forRate: Float(savedSpeed) * 0.5)
            savedSpeed = Self.clamped((real * 10).rounded() / 10, to: Self.speedRange, default: 1.0)
            defaults.set(savedSpeed, forKey: "speed")
            defaults.set(true, forKey: "speedIsMeasured")
        }
        speed = savedSpeed
        let allLanguages = SpeechReader.availableLanguages()
        let savedLanguage = defaults.string(forKey: "language")
        language = savedLanguage.flatMap { allLanguages.contains($0) ? $0 : nil } ?? SpeechReader.defaultLanguage()
        let savedVoice = defaults.string(forKey: "voiceID")
        let available = SpeechReader.voices(forLanguage: language)
        voiceID = available.contains { $0.identifier == savedVoice } ? savedVoice : available.first?.identifier

        let center = NotificationCenter.default
        // A voice downloaded in Settings shows up without restarting.
        observers.append(center.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.objectWillChange.send() }
        })
        // Text shared from another app ("Just Tell Me" in the Share sheet) arrives here.
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.takeSharedText() }
        })

        speech.setVolume(Float(volume))   // didSet doesn't run in init

        // Leaving the app: save the text now, not half a second later.
        observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveText() }
        })

        // Voice, speed and size for reading in the Share sheet.
        settingsShare = objectWillChange
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.shareSettings() }
        shareSettings()

        supporterWatch = SupporterStore.shared.$isSupporter
            .removeDuplicates()
            .sink { [weak self] value in
                MainActor.assumeIsolated {
                    guard let self, self.isSupporter != value else { return }
                    self.isSupporter = value
                    self.speech.restartWithNewSettings(voiceID: self.readingVoiceID, speed: self.speed)
                }
            }
        speech.onFinish = { [weak self] in self?.repeatIfLooping() }
        matchVoice()   // didSet doesn't run in init

        let nowPlaying = NowPlaying(model: self)
        self.nowPlaying = nowPlaying
        speechWatch = speech.$state
            .removeDuplicates()
            .sink { [weak self] state in
                MainActor.assumeIsolated { self?.nowPlaying?.update(state: state) }
            }
    }

    /// Loop: start again from the top after a short pause.
    private func repeatIfLooping() {
        guard loopActive, hasReadingText else { return }
        NowPlaying.activateAudio()
        speech.speak(readingText, from: 0, voiceID: readingVoiceID, speed: speed, delay: 1.0)
    }

    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasReadingText: Bool { !readingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// How the text is described in the Lock Screen's player.
    var nowPlayingTitle: String {
        if let answer { return answer.preset.answerTitle }
        let words = text.split { $0.isWhitespace || $0.isNewline }.prefix(8).joined(separator: " ")
        return words.isEmpty ? "Just Tell Me" : words
    }

    // MARK: Actions

    func playPause() {
        switch speech.state {
        case .speaking: speech.pause()
        case .paused: speech.resume()
        case .idle: read(from: 0)
        }
    }

    func read(from location: Int) {
        guard hasReadingText else {
            nothingToRead()
            return
        }
        NowPlaying.activateAudio()
        if speech.state == .idle { paragraphs = Self.split(readingText) }
        speech.speak(readingText, from: location, voiceID: readingVoiceID, speed: speed)
    }

    func stop() { speech.stop() }

    /// Nothing to read: the speaker shakes and the phone taps.
    func nothingToRead() {
        nothingToReadCount += 1
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    /// Text from the Paste button (Apple's own, so iOS doesn't ask every time),
    /// a share from another app, or a drop. Replaces the text and reads it.
    func readNewText(_ newText: String, from source: String) {
        guard !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            nothingToRead()
            return
        }
        inputLog.notice("read \((newText as NSString).length) chars from \(source, privacy: .public)")
        speech.stop()
        closeAnswer()
        setPastedText(newText)
        read(from: 0)
    }

    /// Paste without reading (the Read tab: eyes only).
    func replaceText(_ newText: String) {
        guard !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        speech.stop()
        closeAnswer()
        setPastedText(newText)
    }

    // MARK: Tidy Up

    /// The Tidy Up button: cleans up pasted Bible or ChatGPT text (TextTidy).
    /// Pasted text stays as it was until the person asks (or turns on Auto Tidy).
    func tidyUpText() {
        guard answer == nil else { return }
        let tidied = TextTidy.tidy(text)
        guard tidied != text else { return }
        speech.stop()
        untidiedText = text
        tidiedText = tidied
        text = tidied
    }

    /// Puts back the text as it was before Tidy Up.
    func showOriginal() {
        guard answer == nil, let original = untidiedText else { return }
        speech.stop()
        untidiedText = nil
        tidiedText = nil
        text = original
    }

    func toggleTidy() {
        untidiedText == nil ? tidyUpText() : showOriginal()
    }

    /// New text from outside; tidied first when Auto Tidy is on, and Original
    /// can still put back what was pasted.
    private func setPastedText(_ newText: String) {
        let tidied = autoTidy ? TextTidy.tidy(newText) : newText
        untidiedText = tidied == newText ? nil : newText
        tidiedText = tidied == newText ? nil : tidied
        text = tidied
        updateTidyState()   // same text again: didSet doesn't run
    }

    private func updateTidyState() {
        if let tidiedText, text != tidiedText {
            self.tidiedText = nil
            untidiedText = nil
        }
        // Checked once typing pauses: a book-length text takes a moment.
        tidyCheck?.cancel()
        tidyCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled else { return }
            let tidyable = TextTidy.tidy(self.text) != self.text
            if self.canTidy != tidyable { self.canTidy = tidyable }
        }
    }

    func clearText() {
        speech.stop()
        closeAnswer()
        text = ""
    }

    // MARK: Welcome

    /// Read to new people on their first Play: why the app is made this way and
    /// how to use it. Written to be heard, with the app speaking as "I".
    static let welcomeText = """
    Welcome to Just Tell Me.

    See it. Hear it. Say it. Learn it. Remember it!

    We believe you learn better when you use more than one sense. So while I read to you, your ears can listen, your eyes can follow each word as it lights up in Listen, and you can read along out loud.

    Here's how it works. Copy any text: a web page, an email, your notes or a book. Come back and press Paste, and I'll read it to you right away. Press Play to hear it again.

    Too long, or too hard? Press 1 for a summary, 2 to explain it simply, or 3 to help you learn it, and I'll read you the answer. The 1, 2 and 3 buttons are for Supporters.

    On Speaker, turn the Speed knob to read faster or slower, and the Volume knob to make me louder. In Read, make the text bigger and change the spacing and the page until it feels just right.

    That's it. Now copy something you'd like to learn, press Paste, and let me just tell you.
    """

    /// Settings › Play the welcome again: puts the welcome back in place of the
    /// text and reads it on Listen.
    func playWelcome() {
        speech.stop()
        closeAnswer()
        text = Self.welcomeText
        tab = .listen
        read(from: 0)
    }

    /// The Copy button above an answer.
    func copyAnswer() {
        guard let answer else { return }
        UIPasteboard.general.string = answer.text
    }

    // MARK: Shared from other apps

    /// Picks up text that the Share sheet extension left for the app.
    func takeSharedText() {
        guard let shared = SharedInbox.take() else { return }
        inputLog.notice("shared text arrived: \((shared.text as NSString).length) chars")
        if shared.read {
            readNewText(shared.text, from: "share")
        } else {
            replaceText(shared.text)
        }
    }

    // MARK: Save as audio (Supporter)

    /// Renders the text into an .m4a file, then offers it in the share sheet
    /// (Save to Files, AirDrop, Messages…). Callers check `isSupporter` first.
    func saveAudio() {
        guard hasReadingText, isSupporter, !exporter.isWorking else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Audio", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)   // last time's file is no longer needed
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(suggestedFileName + ".m4a")
        exporter.export(text: readingText, voiceID: readingVoiceID, speed: speed, to: url)
    }

    /// The first few words of the text, safe for a file name.
    var suggestedFileName: String {
        let words = text.split { $0.isWhitespace || $0.isNewline }.prefix(6).joined(separator: " ")
        let cleaned = String(words.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined().prefix(60))
        let name = cleaned.isEmpty ? "Just Tell Me" : cleaned
        return answer.map { "\($0.preset.answerTitle) - \(name)" } ?? name
    }

    // MARK: Claude actions

    /// Sends the text to Claude and reads the answer aloud. Callers check
    /// `isSupporter` first (others are shown the Supporter sheet).
    func askAI(_ preset: AIPreset) {
        guard isSupporter, aiWorking == nil else { return }
        guard hasText else {
            nothingToRead()
            return
        }
        speech.stop()
        answer = nil
        matchVoice()
        aiWorking = preset
        let source = text, language = language, answerLanguage = answerLanguage
        inputLog.notice("ai \(preset.rawValue, privacy: .public): \((source as NSString).length) chars")
        aiTask = Task {
            defer { aiWorking = nil; aiTask = nil }
            do {
                guard let proof = await Self.proof() else { throw AIError.notSupporter }
                let result = try await AIClient.ask(preset, text: source, language: language,
                                                    answerLanguage: answerLanguage, proof: proof)
                guard !Task.isCancelled, text == source else { return }
                inputLog.notice("ai answer: \((result.text as NSString).length) chars, \(result.remaining ?? -1) left")
                speech.stop()
                answer = result
                matchVoice()
                read(from: 0)
            } catch {
                guard !Task.isCancelled else { return }
                let aiError = error as? AIError ?? .unavailable
                inputLog.notice("ai failed: \(String(describing: aiError), privacy: .public)")
                self.aiError = aiError
            }
        }
    }

    /// A 1-2-3 key: Claude for Supporters, the Supporter sheet for everyone else.
    func press(_ preset: AIPreset) {
        if isSupporter { askAI(preset) } else { showingSupporter = true }
    }

    /// Back to the person's own text.
    func closeAnswer() {
        aiTask?.cancel()
        aiTask = nil
        aiWorking = nil
        guard answer != nil else { return }
        speech.stop()
        answer = nil
        matchVoice()
    }

    private static func proof() async -> String? {
        #if DEBUG
        // Local server tests only: -Debug.aiProof <anything the test server accepts>
        if let proof = UserDefaults.standard.string(forKey: "Debug.aiProof") { return proof }
        #endif
        return await SupporterStore.shared.supportProof()
    }

    static func split(_ text: String) -> [Paragraph] {
        var result: [Paragraph] = []
        let ns = text as NSString
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byParagraphs) { sub, range, _, _ in
            guard let sub, !sub.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            result.append(Paragraph(id: result.count, range: range, text: sub))
        }
        return result
    }
}
