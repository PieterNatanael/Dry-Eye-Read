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

    /// Button title.
    var title: String {
        switch self {
        case .summary: "Summary"
        case .simple: "Explain simply"
        case .learn: "Help me learn"
        }
    }

    /// Title above the answer.
    var answerTitle: String {
        switch self {
        case .summary: "Summary"
        case .simple: "Explained simply"
        case .learn: "Let's learn"
        }
    }

    var help: String {
        switch self {
        case .summary: "Make the text short and read the summary (⌘1)"
        case .simple: "Explain the text in simple words, as if to a 10-year-old (⌘2)"
        case .learn: "Learn from the text: what it means, a little background, and questions to think about (⌘3)"
        }
    }

    var systemImage: String { "\(number).circle.fill" }

    /// What the key does, in Settings.
    var explanation: String {
        switch self {
        case .summary: "Makes your text short and reads you the main points."
        case .simple: "Explains your text in plain, simple words, as if to a 10-year-old."
        case .learn: "Helps you learn from it: what it means, a little background, and questions to think about."
        }
    }
}

struct AIAnswer: Equatable {
    let preset: AIPreset
    let text: String
    /// Answers left this month.
    let remaining: Int?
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
    }

    private struct Response: Decodable {
        let text: String?
        let remaining: Int?
        let resets_at: String?
        let max_chars: Int?
    }

    static func ask(_ preset: AIPreset, text: String, language: String, proof: String) async throws -> AIAnswer {
        var request = URLRequest(url: endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Request(preset: preset.rawValue, text: text, language: language, proof: proof))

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
            return AIAnswer(preset: preset, text: answer, remaining: body?.remaining)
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
