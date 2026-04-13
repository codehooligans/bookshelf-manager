import Foundation
import Observation

@Observable
final class BookLibrary {
    private(set) var books: [Book] = []
    private(set) var isLoading = false
    private(set) var userDefinedSeries: Set<String> = []

    private let repository: BookRepository
    private static let userDefinedSeriesKey = "userDefinedSeries"

    // iCloud sync
    private var metadataQuery: NSMetadataQuery?
    private var queryObserver: Any?
    private var reloadTask: Task<Void, Never>?
    private var isObserving = false

    init(repository: BookRepository = MarkdownBookRepository()) {
        self.repository = repository
        let saved = (UserDefaults.standard.array(forKey: Self.userDefinedSeriesKey) as? [String]) ?? []
        self.userDefinedSeries = Set(saved)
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
            if !isObserving {
                startICloudObserver()
                isObserving = true
            }
        } catch {
            print("[Library] Load error: \(error)")
        }
    }

    func add(_ book: Book) async {
        guard !contains(isbn: book.isbn) else {
            print("[Library] Skipping duplicate: \(book.title)")
            return
        }
        metadataQuery?.disableUpdates()
        defer { metadataQuery?.enableUpdates() }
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
        metadataQuery?.disableUpdates()
        defer { metadataQuery?.enableUpdates() }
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
        metadataQuery?.disableUpdates()
        defer { metadataQuery?.enableUpdates() }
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

    // MARK: - iCloud sync observer

    private func startICloudObserver() {
        guard FileManager.default.url(forUbiquityContainerIdentifier: nil) != nil else {
            print("[Library] iCloud unavailable — sync observer not started")
            return
        }

        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.md'", NSMetadataItemFSNameKey)
        query.notificationBatchingInterval = 1.0

        queryObserver = NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidUpdate,
            object: query,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleReload()
        }

        query.start()
        metadataQuery = query
        print("[Library] iCloud sync observer started")
    }

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            print("[Library] iCloud change detected — reloading")
            await self.load()
        }
    }

    // MARK: - Series management

    var allSeries: [String] {
        let fromBooks = Set(books.compactMap { $0.series })
        return Array(fromBooks.union(userDefinedSeries)).sorted()
    }

    func addSeries(_ name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !allSeries.contains(trimmed) else { return }
        userDefinedSeries.insert(trimmed)
        UserDefaults.standard.set(Array(userDefinedSeries), forKey: Self.userDefinedSeriesKey)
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
        if userDefinedSeries.contains(oldName) {
            userDefinedSeries.remove(oldName)
            userDefinedSeries.insert(trimmed)
            UserDefaults.standard.set(Array(userDefinedSeries), forKey: Self.userDefinedSeriesKey)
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
        userDefinedSeries.remove(name)
        UserDefaults.standard.set(Array(userDefinedSeries), forKey: Self.userDefinedSeriesKey)
    }

    // MARK: - Filtered views

    var currentlyReading: [Book] {
        books.filter { $0.readingStatus == .reading }
    }

    /// Per series: the lowest-numbered unread book after the highest finished-or-reading volume.
    var seriesNextUp: [Book] {
        let bySeries = Dictionary(grouping: books.filter { $0.series != nil }) { $0.series! }
        return bySeries.compactMap { _, seriesBooks -> Book? in
            let progressVolumes = seriesBooks
                .filter { $0.readingStatus == .finished || $0.readingStatus == .reading }
                .compactMap { $0.seriesVolume }
            guard !progressVolumes.isEmpty else { return nil }
            let maxProgress = progressVolumes.max()!
            return seriesBooks
                .filter { $0.readingStatus == .unread && ($0.seriesVolume ?? Int.max) > maxProgress }
                .min { ($0.seriesVolume ?? Int.max) < ($1.seriesVolume ?? Int.max) }
        }.sorted { ($0.series ?? "") < ($1.series ?? "") }
    }

    /// Unread books that belong to no series.
    var standaloneUnread: [Book] {
        books.filter { $0.readingStatus == .unread && $0.series == nil }
    }

    /// To-purchase books that belong to no series.
    var standaloneToBuy: [Book] {
        books.filter { $0.readingStatus == .wantToBuy && $0.series == nil }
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
