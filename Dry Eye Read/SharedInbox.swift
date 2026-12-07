//
//  SharedInbox.swift
//  Just Tell Me
//
//  How "Read with Just Tell Me" in the Share sheet hands text to the app: the
//  extension leaves it in a shared App Group folder, and the app picks it up
//  the next time it opens. Used by both the app and the extension.
//

import Foundation

enum SharedInbox {
    static let appGroup = "group.PieterNatanael.JustTellMe"

    struct Item: Codable {
        let text: String
        /// True: start reading it when the app opens. False: just show it.
        let read: Bool
        let date: Date
    }

    private static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("shared-text.json")
    }

    /// The extension's side.
    static func put(_ text: String, read: Bool) {
        guard let url = fileURL,
              let data = try? JSONEncoder().encode(Item(text: text, read: read, date: Date())) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// The app's side: returns the text once, then forgets it. Text older than
    /// an hour is dropped (the person moved on).
    static func take() -> Item? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        guard let item = try? JSONDecoder().decode(Item.self, from: data),
              Date().timeIntervalSince(item.date) < 3600,
              !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return item
    }
}
