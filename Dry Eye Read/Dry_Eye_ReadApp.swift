//
//  Dry_Eye_ReadApp.swift
//  Just Tell Me (formerly Dry Eye Read)
//
//  Paste any text and listen, or read it in big, comfortable letters. Supporters
//  can press 1, 2 or 3 to hear a summary, a simple explanation or only what
//  matters, written by Claude.
//

import SwiftUI

@main
struct JustTellMeApp: App {
    @StateObject private var model = ReaderModel.shared

    init() {
        SupporterStore.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.speech)
                .environmentObject(model.exporter)
        }
    }
}
