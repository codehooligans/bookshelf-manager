//
//  ContentView.swift
//  BookshelfManager
//
//  Created by Paul Menard on 4/10/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                HomeView()
            }
            Tab("Books", systemImage: "books.vertical") {
                BooksView()
            }
            Tab("Scan", systemImage: "barcode.viewfinder") {
                ScanView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}

#Preview {
    ContentView()
}
