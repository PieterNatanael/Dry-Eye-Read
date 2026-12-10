//
//  AIClient.swift
//  Just Tell Me
//
//  The 1-2-3 AI buttons (a Supporter feature). The text goes to our own server
//  (gogoodmood.com/api/jtm/ai) together with Apple's signed proof that this
//  person is a Supporter. The server checks the proof with Apple, asks Claude,
//  and sends back a short answer that is then read aloud. No API key is in the
//  app, and the server keeps no copy of the text.
//

import Foundation

enum AIPreset: String, CaseIterable, Identifiable {
    case summary, simple, learn

    var id: String { rawValue }
    var number: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }

    /// How the person set this button up (Settings › Claude Buttons).
    var setup: ClaudeButtonSetup { ClaudeButtonSetup.load(self) }

    /// Button title: the built-in one, or the name of the person's own button.
    var title: String { setup.customName ?? builtInTitle }

    /// The built-in button's title, whatever the person made of the button.
    var builtInTitle: String {
        switch self {
        case .summary: "Summary"
        case .simple: "Explain simply"
        case .learn: "Help me learn"
        }
    }

    /// One word under the key on the deck.
    var shortName: String {
        if let name = setup.customName { return name }
        switch self {
        case .summary: return "Summary"
        case .simple: return "Simpler"
        case .learn: return "Learn"
        }
    }

    /// Title above the answer.
    var answerTitle: String {
        if let name = setup.customName { return name }
        switch self {
        case .summary: return "Summary"
        case .simple: return "Explained simply"
        case .learn: return "Let's learn"
        }
    }

    /// What it does, in a few words (the deck's display).
    var meaning: String {
        if setup.usesCustom { return "Your own Claude button" }
        switch self {
        case .summary: return "Claude makes it short"
        case .simple: return "Claude explains it simply"
        case .learn: return "Claude helps you learn from it"
        }
    }

    var help: String {
        if let name = setup.customName { return "\(name): your own Claude button (⌘\(number))" }
        return builtInHelp
    }

    private var builtInHelp: String {
        switch self {
        case .summary: "Make the text short and read the summary (⌘1)"
        case .simple: "Explain the text in simple words, as if to a 10-year-old (⌘2)"
        case .learn: "Learn from the text: what it means, a little background, and questions to think about (⌘3)"
        }
    }

    var systemImage: String { "\(number).circle.fill" }

    /// What the key does, in Settings.
    var explanation: String {
        if setup.usesCustom { return setup.instructions.trimmingCharacters(in: .whitespacesAndNewlines) }
        return builtInExplanation
    }

    var builtInExplanation: String {
        switch self {
        case .summary: "Makes your text short and reads you the main points."
        case .simple: "Explains your text in plain, simple words, as if to a 10-year-old."
        case .learn: "Helps you learn from it: what it means, a little background, and questions to think about."
        }
    }
}

/// How the person set up one of the 1-2-3 Claude buttons (Settings › Claude
/// Buttons): a built-in button with a length and a short wish for Claude
/// ("focus on dates"), or a button of their own with a name and instructions.
/// Kept on this device only; sent with each tap, never stored on the server.
struct ClaudeButtonSetup: Codable, Equatable {
    enum Length: String, Codable, CaseIterable, Identifiable {
        case shorter, normal, longer
        var id: String { rawValue }
        var title: String {
            switch self {
            case .shorter: "Shorter"
            case .normal: "Normal"
            case .longer: "Longer"
            }
        }
    }

    var length: Length = .normal
    /// "Also tell Claude", for a built-in button.
    var note = ""
    /// The person's own button instead of the built-in one.
    var isCustom = false
    var name = ""
    var instructions = ""

    // The server's limits (MAX_NOTE_CHARS, MAX_INSTRUCTIONS_CHARS).
    static let maxNote = 300
    static let maxInstructions = 600
    static let maxName = 18

    /// Their own button, once it has instructions (until then, the built-in one).
    var usesCustom: Bool { isCustom && !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The name shown for their own button, or nil for a built-in one.
    var customName: String? {
        guard usesCustom else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "My button" : trimmed
    }

    /// Changed from how the button comes.
    var isAdjusted: Bool { self != ClaudeButtonSetup() }

    /// A line under the key in Settings: what was changed, if anything.
    var adjustmentSummary: String? {
        var parts: [String] = []
        if usesCustom { parts.append("Your own key") }
        if !usesCustom, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append("With your wish") }
        if length != .normal { parts.append(length.title) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func key(_ preset: AIPreset) -> String { "claudeButton.\(preset.rawValue)" }

    static func load(_ preset: AIPreset) -> ClaudeButtonSetup {
        guard let data = UserDefaults.standard.data(forKey: key(preset)),
              let setup = try? JSONDecoder().decode(ClaudeButtonSetup.self, from: data) else { return ClaudeButtonSetup() }
        return setup
    }

    func save(for preset: AIPreset) {
        if isAdjusted, let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key(preset))
        } else {
            UserDefaults.standard.removeObject(forKey: Self.key(preset))
        }
    }

    /// Ready-made buttons to start from: a blank box is hard.
    struct Example: Identifiable {
        let name: String
        let instructions: String
        var id: String { name }
    }

    static let examples: [Example] = [
        Example(name: "Must know",
                instructions: "Tell me only what I really need to know, and anything I must do, with any dates, deadlines, amounts or names that go with it. Start with what I must do, if anything."),
        Example(name: "Dates & money",
                instructions: "Tell me every date, deadline, amount of money and name in the text, each in its own short sentence, in the order they come."),
        Example(name: "In English",
                instructions: "Translate the text into plain, simple English."),
        Example(name: "Quiz me",
                instructions: "Ask me three short questions about the text to check I understood it. Then say \"Here are the answers\" and give them."),
        Example(name: "Key words",
                instructions: "Pick the five most important words or terms in the text and explain each one in a simple sentence."),
    ]
}

struct AIAnswer: Equatable {
    let preset: AIPreset
    let text: String
    /// Answers left this month.
    let remaining: Int?
    /// The language it was asked for (Settings › Claude answers in), or nil
    /// for the text's own; a voice for it reads it.
    var language: String? = nil
}

enum AIError: Error, Equatable {
    case notSupporter
    case tooLong(maxCharacters: Int)
    case limitReached(resets: Date?)
    case refused
    case unavailable

    var title: String {
        switch self {
        case .limitReached: "This month's Claude answers are used up"
        case .tooLong: "This text is too long"
        default: "No answer this time"
        }
    }

    var message: String {
        switch self {
        case .notSupporter:
            return "Your Supporter status couldn't be confirmed. Open the Supporter window and choose Restore Purchases, then try again."
        case .tooLong(let max):
            let words = max / 6 / 500 * 500
            return "This text is too long for Claude. It works on up to about \(words.formatted()) words. Try a shorter part."
        case .limitReached(let resets):
            let when = resets.map { "on \($0.formatted(date: .long, time: .omitted))" } ?? "next month"
            return "You've used this month's answers from Claude. They come back \(when). Reading aloud still works as usual."
        case .refused:
            return "Claude couldn't answer for this text. You can still have the whole text read aloud."
        case .unavailable:
            return "Claude isn't available right now. Check your internet connection and try again in a moment."
        }
    }
}

enum AIClient {
    static var endpoint: URL {
        #if DEBUG
        // For testing against a local server: -Debug.aiURL http://localhost:8790/api/jtm/ai
        if let custom = UserDefaults.standard.string(forKey: "Debug.aiURL"), let url = URL(string: custom) {
            return url
        }
        #endif
        return URL(string: "https://gogoodmood.com/api/jtm/ai")!
    }

    private struct Request: Encodable {
        let preset: String
        let text: String
        let language: String
        let proof: String
        // How the person set the button up; left out when not used.
        var length: String?
        var note: String?
        var instructions: String?
        /// Settings › Claude answers in; left out for the text's own language.
        var answer_language: String?

        init(preset: AIPreset, setup: ClaudeButtonSetup, text: String, language: String, answerLanguage: String?,
             proof: String) {
            self.text = text
            self.language = language
            self.answer_language = answerLanguage
            self.proof = proof
            let trim = { (s: String, max: Int) -> String? in
                let t = String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(max))
                return t.isEmpty ? nil : t
            }
            if setup.usesCustom {
                self.preset = "custom"
                instructions = trim(setup.instructions, ClaudeButtonSetup.maxInstructions)
            } else {
                self.preset = preset.rawValue
                note = trim(setup.note, ClaudeButtonSetup.maxNote)
            }
            length = setup.length == .normal ? nil : setup.length.rawValue
        }
    }

    private struct Response: Decodable {
        let text: String?
        let remaining: Int?
        let resets_at: String?
        let max_chars: Int?
    }

    static func ask(_ preset: AIPreset, text: String, language: String, answerLanguage: String?,
                    proof: String) async throws -> AIAnswer {
        var request = URLRequest(url: endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Request(preset: preset, setup: preset.setup, text: text,
                                                           language: language, answerLanguage: answerLanguage,
                                                           proof: proof))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AIError.unavailable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = try? JSONDecoder().decode(Response.self, from: data)

        switch status {
        case 200:
            guard let answer = body?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !answer.isEmpty else {
                throw AIError.unavailable
            }
            return AIAnswer(preset: preset, text: answer, remaining: body?.remaining, language: answerLanguage)
        case 401: throw AIError.notSupporter
        case 413: throw AIError.tooLong(maxCharacters: body?.max_chars ?? 40_000)
        case 422: throw AIError.refused
        case 429:
            let parser = ISO8601DateFormatter()
            parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            throw AIError.limitReached(resets: body?.resets_at.flatMap(parser.date(from:)))
        default: throw AIError.unavailable
        }
    }
}
