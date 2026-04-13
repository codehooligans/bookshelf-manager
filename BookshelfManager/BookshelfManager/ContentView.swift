//
//  ContentView.swift
//  BookshelfManager
//
//  Created by Paul Menard on 4/10/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        TabView(selection: $appState.selectedTab) {
            Tab("Home", systemImage: "house", value: 0) {
                HomeView()
            }
            Tab("Books", systemImage: "books.vertical", value: 1) {
                BooksView()
            }
            Tab("Scan", systemImage: "barcode.viewfinder", value: 2) {
                ScanView()
            }
            Tab("Settings", systemImage: "gearshape", value: 3) {
                SettingsView()
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(AppState())
}
