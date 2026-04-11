import Foundation
import Observation

@Observable
final class BookLibrary {
    private(set) var books: [Book] = []
    private(set) var isLoading = false

    private let repository: BookRepository

    init(repository: BookRepository = MarkdownBookRepository()) {
        self.repository = repository
    }

    // MARK: - Public API

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            books = try await repository.loadAll()
                .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
            print("[Library] Loaded \(books.count) book(s)")
        } catch {
            print("[Library] Load error: \(error)")
        }
    }

    func add(_ book: Book) async {
        guard !contains(isbn: book.isbn) else {
            print("[Library] Skipping duplicate: \(book.title)")
            return
        }
        do {
            try await repository.save(book)
            books.append(book)
            books.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
            print("[Library] Added: \(book.title)")
        } catch {
            print("[Library] Save error: \(error)")
        }
    }

    func update(_ book: Book) async {
        do {
            try await repository.update(book)
            if let index = books.firstIndex(where: { $0.id == book.id }) {
                books[index] = book
            }
        } catch {
            print("[Library] Update error: \(error)")
        }
    }

    func delete(_ book: Book) async {
        do {
            try await repository.delete(book)
            books.removeAll { $0.id == book.id }
        } catch {
            print("[Library] Delete error: \(error)")
        }
    }

    func contains(isbn: String?) -> Bool {
        guard let isbn else { return false }
        return books.contains { $0.isbn == isbn }
    }

    // MARK: - Series management

    var allSeries: [String] {
        Array(Set(books.compactMap { $0.series })).sorted()
    }

    func renameSeries(from oldName: String, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != oldName else { return }
        let affected = books.filter { $0.series == oldName }
        for book in affected {
            var updated = book
            updated.series = trimmed
            await update(updated)
        }
    }

    func removeSeries(_ name: String) async {
        let affected = books.filter { $0.series == name }
        for book in affected {
            var updated = book
            updated.series = nil
            updated.seriesVolume = nil
            await update(updated)
        }
    }

    // MARK: - Filtered views

    var currentlyReading: [Book] {
        books.filter { $0.readingStatus == .reading }
    }

    /// Per series: the lowest-numbered unread book after the highest-finished volume.
    var seriesNextUp: [Book] {
        let bySeries = Dictionary(grouping: books.filter { $0.series != nil }) { $0.series! }
        return bySeries.compactMap { _, seriesBooks -> Book? in
            let finishedVolumes = seriesBooks
                .filter { $0.readingStatus == .finished }
                .compactMap { $0.seriesVolume }
            guard !finishedVolumes.isEmpty else { return nil }
            let maxFinished = finishedVolumes.max()!
            return seriesBooks
                .filter { $0.readingStatus == .unread && ($0.seriesVolume ?? Int.max) > maxFinished }
                .min { ($0.seriesVolume ?? Int.max) < ($1.seriesVolume ?? Int.max) }
        }.sorted { ($0.series ?? "") < ($1.series ?? "") }
    }

    /// Per series: the lowest-numbered book marked "To Purchase", regardless of reading progress.
    var seriesToPurchase: [Book] {
        let bySeries = Dictionary(grouping: books.filter { $0.series != nil }) { $0.series! }
        return bySeries.compactMap { _, seriesBooks -> Book? in
            seriesBooks
                .filter { $0.readingStatus == .wantToBuy }
                .min { ($0.seriesVolume ?? Int.max) < ($1.seriesVolume ?? Int.max) }
        }.sorted { ($0.series ?? "") < ($1.series ?? "") }
    }
}
