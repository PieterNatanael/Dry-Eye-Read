//
//  SpeechReader.swift
//  Just Tell Me
//
//  Reads text aloud with Apple's on-device voices (free, offline, no API cost)
//  and reports which word is being spoken so the UI can highlight it.
//

import AVFoundation
import NaturalLanguage

@MainActor
final class SpeechReader: NSObject, ObservableObject {
    enum State { case idle, speaking, paused }

    @Published private(set) var state: State = .idle
    /// UTF-16 range, in the full text, of the word being spoken right now.
    @Published private(set) var spokenRange: NSRange?
    /// Set when the voice never started (missing or broken voice data); the
    /// screen tells the person and clears it.
    @Published var voiceFailed = false

    private let synthesizer = AVSpeechSynthesizer()
    private var fullText = ""
    /// Where the current utterance starts in `fullText` (UTF-16 offset).
    private var utteranceOffset = 0
    private var currentUtterance: ObjectIdentifier?
    /// Voice and speed of the current reading, to start it again if resuming fails.
    private var currentVoiceID: String?
    private var currentSpeed: Double = 1
    /// Reading volume, 0…1 (the mini speaker's knob).
    private(set) var volume: Float = 1
    private var volumeRestart: Task<Void, Never>?
    /// The first word of the current utterance has been spoken. (A broken
    /// voice can report that it started without ever saying a word.)
    private var started = false
    private var watchdog: Task<Void, Never>?

    /// Silences speech while keeping highlighting and timing (launch with `-muteSpeech YES`).
    var isMuted = UserDefaults.standard.bool(forKey: "muteSpeech")

    /// Called when the text has been read to the end (not when stopped). Used by Loop.
    var onFinish: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: Playback

    /// Starts reading `text` from UTF-16 offset `location`, after `delay` seconds of silence.
    func speak(_ text: String, from location: Int = 0, voiceID: String?, speed: Double, delay: TimeInterval = 0) {
        let ns = text as NSString
        let start = min(max(location, 0), ns.length)
        let remainder = ns.substring(from: start)
        guard !remainder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            stop()
            return
        }

        fullText = text
        utteranceOffset = start
        currentVoiceID = voiceID
        currentSpeed = speed

        #if DEBUG
        // Simulator tests only (-Debug.fakeSpeech YES): its voices often fail to
        // start, so step through the words at a reading pace, without sound.
        if UserDefaults.standard.bool(forKey: "Debug.fakeSpeech") {
            fakeSpeak(from: start, speed: speed)
            return
        }
        #endif

        // Raised verse numbers are shown but not said (same length, so the
        // highlight still lines up).
        let utterance = AVSpeechUtterance(string: TextTidy.spoken(remainder))
        utterance.rate = Self.rate(forSpeed: speed)
        if let voiceID, let voice = AVSpeechSynthesisVoice(identifier: voiceID) {
            utterance.voice = voice
        }
        utterance.volume = isMuted ? 0 : volume
        utterance.preUtteranceDelay = delay

        let id = ObjectIdentifier(utterance)
        currentUtterance = id
        started = false
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
        state = .speaking

        // If the voice can't start (its data is missing or damaged), the
        // synthesizer just keeps retrying in silence. Don't sit on "playing".
        watchdog?.cancel()
        watchdog = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay + 6))
            guard let self, !Task.isCancelled, self.currentUtterance == id, !self.started else { return }
            self.stop()
            self.voiceFailed = true
        }
    }

    #if DEBUG
    private var fakeTask: Task<Void, Never>?

    private func fakeSpeak(from start: Int, speed: Double) {
        fakeTask?.cancel()
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        state = .speaking
        let ns = fullText as NSString
        var words: [NSRange] = []
        ns.enumerateSubstrings(in: NSRange(location: start, length: ns.length - start), options: .byWords) { _, range, _, _ in
            words.append(range)
        }
        let step = Duration.milliseconds(Int(330 / max(speed, 0.25)))
        fakeTask = Task { @MainActor [weak self] in
            for word in words {
                guard let self, !Task.isCancelled, self.state == .speaking else { return }
                self.spokenRange = word
                try? await Task.sleep(for: step)
            }
            guard let self, !Task.isCancelled, self.state == .speaking else { return }
            self.state = .idle
            self.spokenRange = nil
            self.onFinish?()
        }
    }
    #endif

    // Pause stops the reading and remembers the word; Play starts again from that
    // word. AVSpeechSynthesizer's own pause/continue are asynchronous, and fast
    // clicking could leave it out of step with the app (showing Pause while silent,
    // or stopping on its own). Stopping and starting is always predictable.
    func pause() {
        guard state == .speaking else { return }
        currentUtterance = nil              // late callbacks of the stopped utterance are ignored
        synthesizer.stopSpeaking(at: .immediate)
        state = .paused                     // spokenRange keeps the word to start from
    }

    func resume() {
        guard state == .paused else { return }
        speak(fullText, from: spokenRange?.location ?? utteranceOffset, voiceID: currentVoiceID, speed: currentSpeed)
    }

    func stop() {
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        state = .idle
        spokenRange = nil
    }

    /// Applies a new voice or speed: while reading, by restarting at the current word;
    /// while paused, by remembering it, so Play starts from the paused word with it.
    func restartWithNewSettings(voiceID: String?, speed: Double) {
        switch state {
        case .idle:
            return
        case .speaking:
            speak(fullText, from: spokenRange?.location ?? utteranceOffset, voiceID: voiceID, speed: speed)
        case .paused:
            currentVoiceID = voiceID
            currentSpeed = speed
        }
    }

    /// A new volume. A sentence that's already being spoken can't change
    /// volume, so while reading, it restarts at the current word once the
    /// knob has stopped turning for a moment (not on every step).
    func setVolume(_ newVolume: Float) {
        volume = min(max(newVolume, 0), 1)
        volumeRestart?.cancel()
        guard state == .speaking else { return }
        volumeRestart = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard let self, !Task.isCancelled, self.state == .speaking else { return }
            self.speak(self.fullText, from: self.spokenRange?.location ?? self.utteranceOffset,
                       voiceID: self.currentVoiceID, speed: self.currentSpeed)
        }
    }

    /// How fast speech really is at each AVSpeechUtterance rate, measured
    /// (Samantha reading the same passage; other voices are close). The rate
    /// scale isn't a straight line: 0.5 is normal, 0.7 is already twice as fast.
    /// The engine changes speed in small steps, so a label can be a few percent off.
    private static let measured: [(rate: Float, speed: Double)] = [
        (0.00, 0.50), (0.05, 0.56), (0.10, 0.59), (0.15, 0.67), (0.20, 0.71), (0.25, 0.77),
        (0.35, 0.83), (0.40, 0.91), (0.50, 1.00), (0.55, 1.29), (0.60, 1.59), (0.65, 1.83),
        (0.70, 2.11), (0.75, 2.49), (0.80, 2.81), (0.85, 3.13), (1.00, 4.04),
    ]

    /// The rate that really reads at `speed` times normal (2× is twice as fast).
    static func rate(forSpeed speed: Double) -> Float {
        let table = measured
        guard speed > table[0].speed else { return table[0].rate }
        for (low, high) in zip(table, table.dropFirst()) where speed <= high.speed {
            let t = (speed - low.speed) / (high.speed - low.speed)
            return low.rate + Float(t) * (high.rate - low.rate)
        }
        return table[table.count - 1].rate
    }

    /// How fast a rate really reads, for carrying over speeds saved before the
    /// knob was measured (it used to set rate = 0.5 × speed).
    static func speed(forRate rate: Float) -> Double {
        let table = measured
        guard rate > table[0].rate else { return table[0].speed }
        for (low, high) in zip(table, table.dropFirst()) where rate <= high.rate {
            let t = Double((rate - low.rate) / (high.rate - low.rate))
            return low.speed + t * (high.speed - low.speed)
        }
        return table[table.count - 1].speed
    }

    // MARK: Voices

    /// The voice list. Asking the system for it takes a while, and the
    /// screen needs it several times per redraw, so it is kept until the system
    /// says voices were added or removed (e.g. after downloading a better one).
    private static var cachedVoices: [AVSpeechSynthesisVoice]?
    private static var voicesObserver: NSObjectProtocol?

    static var allVoices: [AVSpeechSynthesisVoice] {
        if let cachedVoices { return cachedVoices }
        let voices = AVSpeechSynthesisVoice.speechVoices()
        cachedVoices = voices
        if voicesObserver == nil {
            voicesObserver = NotificationCenter.default.addObserver(
                forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated { cachedVoices = nil }
            }
        }
        return voices
    }

    /// Voices for one language, most natural first, novelty voices (Bells, Bubbles…) removed.
    static func voices(forLanguage language: String) -> [AVSpeechSynthesisVoice] {
        allVoices
            .filter { $0.language == language && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted {
                if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
                if family($0) != family($1) { return family($0) < family($1) }
                return $0.name < $1.name
            }
    }

    /// 0 = modern Apple voices (Samantha…), 1 = older system voices (Fred, Kathy…),
    /// 2 = Eloquence voices (Eddy, Grandma…), which sound robotic as a default.
    private static func family(_ voice: AVSpeechSynthesisVoice) -> Int {
        if voice.identifier.hasPrefix("com.apple.voice.") { return 0 }
        if voice.identifier.contains(".eloquence.") { return 2 }
        return 1
    }

    /// Every language that has at least one regular voice, as BCP-47 codes (e.g. "en-US").
    static func availableLanguages() -> [String] {
        let codes = Set(allVoices
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
            .map(\.language))
        return codes.sorted { languageName($0) < languageName($1) }
    }

    /// "en-US" and "en-GB" are the same language for an answer: the chosen voice reads it.
    static func sameLanguage(_ a: String, _ b: String) -> Bool {
        a.split(separator: "-").first?.lowercased() == b.split(separator: "-").first?.lowercased()
    }

    /// The most natural voice for a language: that exact one if there is a voice
    /// for it, otherwise any region of it (the phone's own region first).
    static func bestVoice(for code: String) -> AVSpeechSynthesisVoice? {
        if let voice = voices(forLanguage: code).first { return voice }
        let regions = availableLanguages().filter { sameLanguage($0, code) }
        let own = regions.first { $0.hasSuffix("-" + (Locale.current.region?.identifier ?? "")) }
        // Then the kind the system speaks by default (English: usually US).
        let base = String(code.split(separator: "-").first ?? "")
        let system = AVSpeechSynthesisVoice(language: base).map(\.language).flatMap { regions.contains($0) ? $0 : nil }
        return ([own, system].compactMap { $0 } + regions).lazy.compactMap { voices(forLanguage: $0).first }.first
    }

    /// The language a text is written in ("en", "id", "zh-CN"…), or nil when
    /// it's too short or too mixed to tell.
    static func detectLanguage(_ text: String) -> String? {
        let sample = String(text.prefix(1500))
        guard sample.unicodeScalars.filter(CharacterSet.letters.contains).count >= 12 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              confidence >= 0.5 else { return nil }
        switch language {
        case .simplifiedChinese: return "zh-CN"
        case .traditionalChinese: return "zh-TW"
        default: return language.rawValue
        }
    }

    /// The languages to offer for Claude's answers: the phone's own languages
    /// first, then every other one with a voice to read it.
    static func answerLanguages() -> (yours: [String], others: [String]) {
        let all = availableLanguages()
        let region = Locale.current.region?.identifier ?? ""
        var yours: [String] = []
        for preferred in Locale.preferredLanguages {
            // "en" alone: English as spoken where the phone is, if there's a voice for it.
            // Otherwise the kind the phone itself would speak it in.
            let base = String(preferred.split(separator: "-").first ?? "")
            let match = [preferred, base + "-" + region].first(where: all.contains)
                ?? AVSpeechSynthesisVoice(language: base).map(\.language).flatMap { all.contains($0) ? $0 : nil }
                ?? all.first { sameLanguage($0, preferred) }
            if let match, !yours.contains(match) { yours.append(match) }
        }
        return (yours, all.filter { !yours.contains($0) })
    }

    /// "Indonesian" when there's one kind of it, "English (United Kingdom)"
    /// when there are several to tell apart.
    static func answerLanguageName(_ code: String) -> String {
        let regions = availableLanguages().filter { sameLanguage($0, code) }
        guard regions.count == 1, let base = code.split(separator: "-").first.map(String.init),
              let name = Locale.current.localizedString(forLanguageCode: base) else { return languageName(code) }
        return name
    }

    static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }

    /// "English", "Indonesian": a language's name without its region, for the display.
    static func shortLanguageName(_ code: String) -> String {
        let base = String(code.split(separator: "-").first ?? "")
        return Locale.current.localizedString(forLanguageCode: base) ?? languageName(code)
    }

    /// The language to start with: the device's own language if a voice exists for it.
    static func defaultLanguage() -> String {
        let languages = availableLanguages()
        let preferred = AVSpeechSynthesisVoice.currentLanguageCode()
        if languages.contains(preferred) { return preferred }
        let base = preferred.split(separator: "-").first.map(String.init) ?? preferred
        return languages.first { $0.hasPrefix(base + "-") } ?? languages.first ?? "en-US"
    }

    static func label(for voice: AVSpeechSynthesisVoice) -> String {
        var details: [String] = []
        switch voice.gender {
        case .male: details.append("Male")
        case .female: details.append("Female")
        default: break
        }
        switch voice.quality {
        case .premium: details.append("Premium")
        case .enhanced: details.append("Enhanced")
        default: break
        }
        return details.isEmpty ? voice.name : "\(voice.name) (\(details.joined(separator: ", ")))"
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension SpeechReader: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard id == self.currentUtterance else { return }
            self.started = true
            self.spokenRange = NSRange(location: characterRange.location + self.utteranceOffset,
                                       length: characterRange.length)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard id == self.currentUtterance else { return }
            self.currentUtterance = nil
            self.state = .idle
            self.spokenRange = nil
            self.onFinish?()
        }
    }
}
