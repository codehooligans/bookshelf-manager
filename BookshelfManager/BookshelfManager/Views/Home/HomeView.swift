import SwiftUI

struct HomeView: View {
    @Environment(BookLibrary.self) private var library

    var body: some View {
        NavigationStack {
            List {
                Section("Reading") {
                    if library.currentlyReading.isEmpty {
                        Text("No books in progress")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(library.currentlyReading) { book in
                            NavigationLink(destination: BookDetailView(book: book)) {
                                BookRowView(book: book)
                            }
                        }
                    }
                }

                Section("Series — Next Up") {
                    if library.seriesNextUp.isEmpty {
                        Text("No unread books queued in any series")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(library.seriesNextUp) { book in
                            NavigationLink(destination: BookDetailView(book: book)) {
                                BookRowView(book: book)
                            }
                        }
                    }
                }

                Section("Series — To Purchase") {
                    if library.seriesToPurchase.isEmpty {
                        Text("Nothing on the purchase list")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(library.seriesToPurchase) { book in
                            NavigationLink(destination: BookDetailView(book: book)) {
                                BookRowView(book: book)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Home")
        }
    }
}

#Preview {
    HomeView()
        .environment(BookLibrary())
}
