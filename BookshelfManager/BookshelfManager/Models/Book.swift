import Foundation

enum ReadingStatus: String, Codable, CaseIterable {
    case unread     = "unread"
    case reading    = "reading"
    case finished   = "finished"
    case wantToBuy  = "wantToBuy"

    var displayName: String {
        switch self {
        case .unread:    return "Unread"
        case .reading:   return "Reading"
        case .finished:  return "Finished"
        case .wantToBuy: return "To Purchase"
        }
    }

    var icon: String {
        switch self {
        case .unread:    return "book.closed"
        case .reading:   return "book.fill"
        case .finished:  return "checkmark.seal.fill"
        case .wantToBuy: return "cart"
        }
    }
}

struct Book: Identifiable, Codable {
    var id: UUID
    var title: String
    var authors: [String]
    var isbn: String?
    var series: String?
    var seriesVolume: Int?
    var description: String?
    var coverImageURL: String?
    var publishDate: String?
    var sourceURL: String?
    var readingStatus: ReadingStatus
    var dateAdded: Date
    var dateFinished: Date?
    var tags: [String]

    nonisolated init(
        id: UUID = UUID(),
        title: String,
        authors: [String],
        isbn: String? = nil,
        series: String? = nil,
        seriesVolume: Int? = nil,
        description: String? = nil,
        coverImageURL: String? = nil,
        publishDate: String? = nil,
        sourceURL: String? = nil,
        readingStatus: ReadingStatus = .unread,
        dateAdded: Date = Date(),
        dateFinished: Date? = nil,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.authors = authors
        self.isbn = isbn
        self.series = series
        self.seriesVolume = seriesVolume
        self.description = description
        self.coverImageURL = coverImageURL
        self.publishDate = publishDate
        self.sourceURL = sourceURL
        self.readingStatus = readingStatus
        self.dateAdded = dateAdded
        self.dateFinished = dateFinished
        self.tags = tags
    }

    var primaryAuthor: String {
        authors.first ?? "Unknown Author"
    }

    var displayTitle: String {
        if let series, let volume = seriesVolume {
            return "\(title) (\(series) #\(volume))"
        }
        return title
    }
}

// MARK: - Sample data for previews
extension Book {
    static let preview = Book(
        title: "The Coldest Case",
        authors: ["Martin Walker"],
        isbn: "9781984879462",
        series: "Bruno Chief of Police",
        seriesVolume: 14,
        description: "A body is found in the Périgord region of France.",
        readingStatus: .reading
    )

    static let previews: [Book] = [
        Book(
            title: "Bruno Chief of Police",
            authors: ["Martin Walker"],
            series: "Bruno Chief of Police",
            seriesVolume: 1,
            readingStatus: .finished
        ),
        Book(
            title: "The Dark Vineyard",
            authors: ["Martin Walker"],
            series: "Bruno Chief of Police",
            seriesVolume: 2,
            readingStatus: .finished
        ),
        preview
    ]
}
