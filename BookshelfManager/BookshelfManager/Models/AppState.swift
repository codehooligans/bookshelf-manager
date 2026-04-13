import Foundation

/// Shared navigation state used to deep-link from HomeView into BooksView.
@Observable
final class AppState {
    var selectedTab: Int = 0

    /// Set by HomeView "Show All" buttons; consumed and cleared by BooksView on appear.
    var pendingBooksFilter: BooksDeepLink? = nil

    /// Set by HomeView author/series taps; consumed and cleared by BooksView on appear.
    var pendingSearch: PendingSearch? = nil

    enum BooksDeepLink: Equatable {
        case status(ReadingStatus)
        case statusAndSeries(ReadingStatus, hasSeries: Bool)
    }

    struct PendingSearch: Equatable {
        var text: String
        var isAuthor: Bool              // true → author scope, false → series scope
        var statusFilter: ReadingStatus? = nil
        var useSeriesOrder: Bool = false  // true → Series Order sort, false → Title A–Z
        var seriesHint: SeriesHint = .any

        enum SeriesHint: Equatable { case any, hasSeries, noSeries }
    }
}
