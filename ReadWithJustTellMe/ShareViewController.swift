//
//  ShareViewController.swift
//  Read with Just Tell Me (Share extension)
//
//  "Just Tell Me" in the Share sheet: shows the shared text in big letters
//  and reads it aloud right there. The text also waits in the app for next time.
//

import UIKit
import SwiftUI
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let reader = ShareReader()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(reader: reader) { [weak self] in self?.close() })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { await load() }
    }

    private func load() async {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let text = await Self.text(from: items)
        reader.show(text)
        // Left for the app right away, so it's there even if the sheet is swiped away.
        if let text = reader.text { SharedInbox.put(text, read: false) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        reader.stop()
    }

    private func close() {
        reader.stop()
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// The text that was shared: selected text, or a whole page from Safari
    /// (read by GetPageText.js), or a document's text.
    static func text(from items: [NSExtensionItem]) async -> String? {
        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier),
                   let dict = try? await provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier) as? NSDictionary,
                   let results = dict[NSExtensionJavaScriptPreprocessingResultsKey] as? NSDictionary,
                   let page = results["text"] as? String, let clean = cleaned(page) {
                    return clean
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let loaded = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) {
                    if let string = loaded as? String, let clean = cleaned(string) { return clean }
                    if let url = loaded as? URL, url.isFileURL,
                       let string = try? String(contentsOf: url), let clean = cleaned(string) { return clean }
                    if let data = loaded as? Data, let string = String(data: data, encoding: .utf8),
                       let clean = cleaned(string) { return clean }
                }
            }
            if let attributed = item.attributedContentText, let clean = cleaned(attributed.string) {
                return clean
            }
        }
        return nil
    }

    /// Share sheets have little memory: a very long page is cut at about a book chapter.
    static let maxLength = 200_000

    private static func cleaned(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let ns = trimmed as NSString
        guard ns.length > maxLength else { return trimmed }
        // Cut at a word, not in the middle of one (or of an emoji).
        let cut = ns.rangeOfCharacter(from: .whitespacesAndNewlines, options: .backwards,
                                      range: NSRange(location: 0, length: maxLength)).location
        let end = cut == NSNotFound ? ns.rangeOfComposedCharacterSequence(at: maxLength).location : cut
        return ns.substring(to: end)
    }
}
