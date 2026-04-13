import SwiftUI

struct HomeView: View {
    @Environment(BookLibrary.self) private var library
    @Environment(AppState.self) private var appState

    private let sectionCap = 5

    var body: some View {
        NavigationStack {
            List {
                homeSection(
                    title: "Reading",
                    books: library.currentlyReading,
                    emptyMessage: "No books in progress",
                    deepLink: .status(.reading),
                    sectionStatus: .reading
                )

                homeSection(
                    title: "Series \u{2014} Unread",
                    books: library.seriesNextUp,
                    emptyMessage: "No unread books queued in any series",
                    deepLink: .statusAndSeries(.unread, hasSeries: true),
                    sectionStatus: .unread
                )

                homeSection(
                    title: "Series \u{2014} To Purchase",
                    books: library.seriesToPurchase,
                    emptyMessage: "Nothing on the series purchase list",
                    deepLink: .statusAndSeries(.wantToBuy, hasSeries: true),
                    sectionStatus: .wantToBuy
                )

                homeSection(
                    title: "Standalone \u{2014} Unread",
                    books: library.standaloneUnread,
                    emptyMessage: "No standalone unread books",
                    deepLink: .statusAndSeries(.unread, hasSeries: false),
                    sectionStatus: .unread
                )

                homeSection(
                    title: "Standalone \u{2014} To Purchase",
                    books: library.standaloneToBuy,
                    emptyMessage: "Nothing on the standalone purchase list",
                    deepLink: .statusAndSeries(.wantToBuy, hasSeries: false),
                    sectionStatus: .wantToBuy
                )
            }
            .navigationTitle("Home")
        }
    }

    @ViewBuilder
    private func homeSection(
        title: String,
        books: [Book],
        emptyMessage: String,
        deepLink: AppState.BooksDeepLink,
        sectionStatus: ReadingStatus
    ) -> some View {
        Section(title) {
            if books.isEmpty {
                Text(emptyMessage)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(books.prefix(sectionCap)) { book in
                    NavigationLink(destination: BookDetailView(book: book)) {
                        BookRowView(
                            book: book,
                            onAuthorTap: {
                                appState.pendingSearch = AppState.PendingSearch(
                                    text: book.primaryAuthor,
                                    isAuthor: true,
                                    statusFilter: sectionStatus,
                                    useSeriesOrder: false,
                                    seriesHint: book.series != nil ? .hasSeries : .noSeries
                                )
                                appState.selectedTab = 1
                            },
                            onSeriesTap: book.series.map { series in
                                {
                                    appState.pendingSearch = AppState.PendingSearch(
                                        text: series,
                                        isAuthor: false,
                                        statusFilter: sectionStatus,
                                        useSeriesOrder: true,
                                        seriesHint: .hasSeries
                                    )
                                    appState.selectedTab = 1
                                }
                            }
                        )
                    }
                }
                if books.count > sectionCap {
                    Button {
                        appState.pendingBooksFilter = deepLink
                        appState.selectedTab = 1
                    } label: {
                        HStack {
                            Text("Show All \(books.count) Books")
                                .font(.subheadline)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .foregroundStyle(.blue)
                    }
                }
            }
        }
    }
}

#Preview {
    HomeView()
        .environment(BookLibrary())
        .environment(AppState())
}
