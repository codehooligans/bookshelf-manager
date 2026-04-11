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

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(library)
                .task { await library.load() }
        }
    }
}
