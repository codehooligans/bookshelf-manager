//
//  BookshelfManagerApp.swift
//  BookshelfManager
//
//  Created by Paul Menard on 4/10/26.
//

import SwiftUI

@main
struct BookshelfManagerApp: App {
    @State private var library = BookLibrary()
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(library)
                .environment(appState)
                .task { await library.load() }
        }
    }
}
