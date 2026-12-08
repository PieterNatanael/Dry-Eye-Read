//
//  TextTidy.swift
//  Just Tell Me
//
//  Cleans up text pasted from Bible websites and from ChatGPT (Markdown), on
//  the Mac, without AI: it's instant, free, private, and never changes the
//  words of a Bible passage.
//
//  Bible:   footnote letters ("[a]", "[ab]") and cross-references ("(A)") go;
//           verse numbers become small raised numbers ("³ Blessed be…") that
//           are shown but not read aloud (see `spoken`); a chapter number at
//           the start of a paragraph becomes its own "Chapter 2" line, above
//           the section heading if there is one.
//  ChatGPT: "**bold**", "# headings", "- bullets", "> quotes", "---" lines,
//           table borders and links are turned into plain text; picture
//           links are removed.
//

import Foundation

enum TextTidy {

    /// The tidied text. Text that needs nothing comes back unchanged, and
    /// tidying twice gives the same result as tidying once.
    static func tidy(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "\r\n", with: "\n")
        result = tidyMarkdown(result)
        result = tidyBible(result)
        // At most one empty line between paragraphs; no spaces at line ends.
        result = replace(#"[ \t]+$"#, in: result, with: "", options: .anchorsMatchLines)
        result = replace(#"\n{3,}"#, in: result, with: "\n\n")
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        // Only line endings or outer blank lines differ: nothing to tidy.
        let unchanged = text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result == unchanged ? text : result
    }

    /// What the voice says: raised verse numbers become spaces. The length
    /// stays the same, so highlighting still lines up with the text on screen.
    static func spoken(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { superscripts.contains($0) }) else { return text }
        // Only verse numbers the way tidy writes them (" ³ Blessed"), so "mc²"
        // and "10 m²" are still said.
        let result = NSMutableString(string: text)
        for match in matches(#"(?:^|(?<=\s))[⁰¹²³⁴⁵⁶⁷⁸⁹]+(?= )"#, in: text, options: .anchorsMatchLines) {
            result.replaceCharacters(in: match.range, with: String(repeating: " ", count: match.range.length))
        }
        return result as String
    }

    // MARK: ChatGPT / Markdown

    private static func tidyMarkdown(_ text: String) -> String {
        var t = text
        // Pictures: ![alt](url), or a line that is only a link to an image.
        t = replace(#"!\[[^\]\n]*\]\([^)\n]*\)"#, in: t, with: "")
        t = replace(#"^[ \t]*\[[^\]\n]*\]\((https?://[^)\s]*(images?\.|/image|\.(png|jpe?g|gif|webp|heic)|purpose=inline)[^)\s]*)\)[ \t]*$"#,
                    in: t, with: "", options: [.anchorsMatchLines, .caseInsensitive])
        // Source chips ChatGPT puts on a line of their own: [site.com](…utm_source=chatgpt.com)
        t = replace(#"^[ \t]*\[[^\]\n]*\]\(https?://[^)\s]*utm_source=chatgpt[^)\s]*\)[ \t]*$"#,
                    in: t, with: "", options: .anchorsMatchLines)
        // Other links keep their words: [text](url) → text
        t = replace(#"\[([^\]\n]+)\]\((https?://|www\.)[^)\s]*\)"#, in: t, with: "$1")
        // Headings, quotes, rules, bullets (line starts only).
        t = replace(#"^[ \t]{0,3}#{1,6}[ \t]+(.*?)[ \t]*#*[ \t]*$"#, in: t, with: "$1", options: .anchorsMatchLines)
        t = replace(#"^[ \t]*>[ \t]?"#, in: t, with: "", options: .anchorsMatchLines)
        t = replace(#"^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$"#, in: t, with: "", options: .anchorsMatchLines)
        t = replace(#"^([ \t]*)[-*+][ \t]+"#, in: t, with: "$1• ", options: .anchorsMatchLines)
        // Tables: drop the |---|---| border, turn the rest into "a · b".
        t = replace(#"^[ \t]*\|?[ \t]*:?-{3,}:?[ \t]*(\|[ \t]*:?-{3,}:?[ \t]*)+\|?[ \t]*\n?"#, in: t, with: "", options: .anchorsMatchLines)
        t = replace(#"^[ \t]*\|[ \t]*(.*?)[ \t]*\|[ \t]*$"#, in: t, with: "$1", options: .anchorsMatchLines)
        t = replace(#"[ \t]*\|[ \t]*"#, in: t, with: " · ")
        // Bold, italic, code. Bold first, so "**" isn't read as two italics.
        t = replace(#"\*\*(?=\S)(.+?)(?<=\S)\*\*"#, in: t, with: "$1")
        t = replace(#"__(?=\S)(.+?)(?<=\S)__"#, in: t, with: "$1")
        t = replace(#"(?<![*\w])\*(?=[^\s*])([^*\n]+?)(?<=[^\s*])\*(?![*\w])"#, in: t, with: "$1")
        t = replace(#"^[ \t]*```.*$"#, in: t, with: "", options: .anchorsMatchLines)
        t = replace(#"`([^`\n]+)`"#, in: t, with: "$1")
        // Markdown escapes: "1\. Ephesians" → "1. Ephesians"
        t = replace(#"\\([\\`*_{}\[\]()#+\-.!|>])"#, in: t, with: "$1")
        return t
    }

    // MARK: Bible

    private static let superscriptDigits: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
    private static let superscripts = Set("⁰¹²³⁴⁵⁶⁷⁸⁹".unicodeScalars)

    private static func tidyBible(_ text: String) -> String {
        var t = text
        // Footnote letters stuck to the front of a word: "[d]Him", "[aa]course"
        // (Bible Gateway). Code like "a[i]" has a letter before the bracket.
        let before = #"(?:^|(?<=[\s(“"‘—]))\[[a-z]{1,2}\](?=[A-Za-z“"‘(])"#
        let footnotesBefore = matches(before, in: t, options: .anchorsMatchLines).count
        t = replace(before, in: t, with: "", options: .anchorsMatchLines)
        // Cross-references stuck to the end of a word: "apostle(A) of", "God,(B)".
        // Several are needed, and "(A) Paris (B) Rome" (a space before) stays.
        let crossRef = #"(?<=[\p{L},.;:!?”’])\([A-Z]{1,2}\)"#
        if matches(crossRef, in: t).count >= 3 {
            t = replace(crossRef, in: t, with: "")
        }
        let (marked, foundVerses) = markVerseNumbers(t)
        t = marked
        // Footnote letters after a word: "Ephesus,[a] the" (NIV). Only in a
        // passage, so "b[j] = 0" in code stays.
        let after = #"(?<=[\p{L}\p{P}])\[[a-z]{1,2}\](?=[\s\p{P}]|$)"#
        let afterMatches = matches(after, in: t, options: .anchorsMatchLines)
        if let first = afterMatches.first,
           foundVerses || footnotesBefore > 0
            || ((t as NSString).substring(with: first.range) == "[a]" && !t.contains(" = ")) {
            t = replace(after, in: t, with: "", options: .anchorsMatchLines)
        }
        return t
    }

    private struct Candidate {
        let range: NSRange
        let value: Int
        let atLineStart: Bool
        var isChapter = false
    }

    /// Finds verse numbers: numbers before a word that count up (2, 3, 4…),
    /// at least three in a row. A number on its own ("2 Kings", "12 men")
    /// doesn't count up with its neighbours, so it is left alone.
    /// Words that put a number before a word in ordinary writing: "day 2 we".
    private static let countingWords: Set<String> = [
        "day", "days", "step", "steps", "chapter", "chapters", "page", "pages", "part", "verse", "verses",
        "level", "room", "round", "week", "weeks", "year", "years", "number", "no", "item", "question",
        "point", "rule", "lesson", "session", "phase", "stage", "act", "scene", "psalm", "psalms", "ch",
        "vol", "version", "grade", "class", "line", "figure", "fig", "table", "section", "unit", "episode",
        "season", "track", "game", "mile", "miles", "hour", "hours", "minute", "minutes", "top", "car",
        "bus", "gate", "floor", "apartment", "box", "tip", "tips", "reason", "reasons", "option", "idea"
    ]

    /// The text with verse numbers raised, and whether any were found.
    private static func markVerseNumbers(_ text: String) -> (String, Bool) {
        let ns = text as NSString
        let candidates: [Candidate] = matches(#"(?:^|(?<=\s))(\d{1,3}) (?=[^\s\d])"#, in: text, options: .anchorsMatchLines)
            .compactMap { match in
                let range = match.range(at: 1)
                guard let value = Int(ns.substring(with: range)), value > 0 else { return nil }
                let atLineStart = range.location == 0 || ns.character(at: range.location - 1) == 0x0A
                let lineBefore = ns.substring(with: NSRange(location: max(0, range.location - 20),
                                                            length: min(20, range.location)))
                if let word = lineBefore.split(whereSeparator: { !$0.isLetter }).last,
                   lineBefore.last == " ", lineBefore.dropLast().last?.isLetter == true,
                   countingWords.contains(word.lowercased()) {
                    return nil
                }
                return Candidate(range: range, value: value, atLineStart: atLineStart)
            }

        var accepted: [Candidate] = []
        var chain: [Candidate] = []
        var last = 0   // the verse the chain is at; a chapter number counts as verse 1
        // Verses are sentences: "Step 1 then 2 more then 3" counts up too, but
        // its numbers are only a few letters apart.
        func commit() {
            guard chain.count >= 3 else { return }
            let span = chain.last!.range.location - chain.first!.range.location
            if span / (chain.count - 1) >= 25 { accepted += chain }
        }

        for (index, candidate) in candidates.enumerated() {
            // A copy that starts at a chapter: "2 And you were dead…, 2 in which…".
            let startsChapter = candidate.atLineStart && candidate.value > 1
                && index + 1 < candidates.count && candidates[index + 1].value == 2
            if chain.count < 3, startsChapter {
                commit()
                var chapter = candidate
                chapter.isChapter = true
                chain = [chapter]
                last = 1
            } else if !chain.isEmpty, candidate.value == last + 1 || candidate.value == last + 2 {
                chain.append(candidate)
                last = candidate.value
            } else if chain.count >= 3, candidate.atLineStart, candidate.value < last {
                // "2 And you were dead…" after verse 23: chapter 2 starts here.
                commit()
                var chapter = candidate
                chapter.isChapter = true
                chain = [chapter]
                last = 1
            } else if chain.count < 3 {
                chain = [candidate]
                last = candidate.value
            }
        }
        commit()
        guard !accepted.isEmpty else { return (text, false) }

        // Edits from the end, so earlier ranges stay valid.
        var edits: [(range: NSRange, text: String)] = []
        for candidate in accepted {
            if candidate.isChapter {
                // "Made Alive in Christ\n2 And you…" → "Chapter 2\n\nMade Alive in
                // Christ\n\nAnd you…": the chapter goes above its section heading.
                let numberAndSpace = NSRange(location: candidate.range.location, length: candidate.range.length + 1)
                let heading = ns.lineRange(for: NSRange(location: max(candidate.range.location - 1, 0), length: 0))
                let headingText = ns.substring(with: heading).trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.range.location > 0, !headingText.isEmpty, headingText.count <= 80,
                   let lastChar = headingText.last, !".,;:!?”\"’)".contains(lastChar) {
                    edits.append((numberAndSpace, "\n"))
                    edits.append((NSRange(location: heading.location, length: 0), "Chapter \(candidate.value)\n\n"))
                } else {
                    edits.append((numberAndSpace, "Chapter \(candidate.value)\n\n"))
                }
            } else {
                let raised = String(String(candidate.value).map { superscriptDigits[Int(String($0))!] })
                edits.append((candidate.range, raised))
            }
        }
        let result = NSMutableString(string: text)
        for edit in edits.sorted(by: { $0.range.location > $1.range.location }) {
            result.replaceCharacters(in: edit.range, with: edit.text)
        }
        return (result as String, true)
    }

    // MARK: Helpers

    private static func matches(_ pattern: String, in text: String,
                                options: NSRegularExpression.Options = []) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        return regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    private static func replace(_ pattern: String, in text: String, with template: String,
                                options: NSRegularExpression.Options = []) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length),
                                              withTemplate: template)
    }
}
