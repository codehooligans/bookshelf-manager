import Foundation

enum BookLookupError: Error {
    case notFound
    case networkError(Error)
    case invalidResponse
}

enum BookLookupService {
    static func lookup(isbn: String) async throws -> Book {
        // Try Open Library first, fall back to Google Books
        if let book = try? await openLibraryLookup(isbn: isbn) {
            print("[Lookup] Open Library hit for \(isbn)")
            return book
        }
        print("[Lookup] Open Library miss — trying Google Books for \(isbn)")
        do {
            let book = try await googleBooksLookup(isbn: isbn)
            print("[Lookup] Google Books hit for \(isbn)")
            return book
        } catch BookLookupError.notFound {
            print("[Lookup] Google Books miss for \(isbn)")
            throw BookLookupError.notFound
        }
    }

    // MARK: - Open Library

    private static func openLibraryLookup(isbn: String) async throws -> Book {
        let url = URL(string: "https://openlibrary.org/api/books?bibkeys=ISBN:\(isbn)&format=json&jscmd=data")!
        let (data, response) = try await URLSession.shared.data(from: url)

        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw BookLookupError.invalidResponse
        }

        // An empty JSON object {} means no match
        guard data.count > 5,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = json["ISBN:\(isbn)"] as? [String: Any] else {
            throw BookLookupError.notFound
        }

        let title = entry["title"] as? String ?? "Unknown Title"

        let authorsRaw = entry["authors"] as? [[String: Any]] ?? []
        let authors = authorsRaw.compactMap { $0["name"] as? String }

        // description can be a String or {"type":..., "value": "..."}
        let description: String? = {
            if let str = entry["description"] as? String { return str }
            if let obj = entry["description"] as? [String: Any],
               let val = obj["value"] as? String { return val }
            // Fall back to first excerpt if no description
            if let excerpts = entry["excerpts"] as? [[String: Any]],
               let text = excerpts.first?["text"] as? String { return text }
            return nil
        }()

        let coverURL: String? = {
            guard let covers = entry["cover"] as? [String: String] else { return nil }
            return covers["large"] ?? covers["medium"] ?? covers["small"]
        }()

        let publishDate = entry["publish_date"] as? String
        let sourceURL = entry["url"] as? String

        return Book(
            title: title,
            authors: authors.isEmpty ? ["Unknown Author"] : authors,
            isbn: isbn,
            description: description,
            coverImageURL: coverURL,
            publishDate: publishDate,
            sourceURL: sourceURL
        )
    }

    // MARK: - Google Books (fallback)

    private static func googleBooksLookup(isbn: String) async throws -> Book {
        var components = URLComponents(string: "https://www.googleapis.com/books/v1/volumes")!
        components.queryItems = [URLQueryItem(name: "q", value: "isbn:\(isbn)")]
        let url = components.url!

        let (data, _) = try await URLSession.shared.data(from: url)

        // Decode leniently — ignore unknown fields
        let json = try? JSONDecoder().decode(GoogleBooksResponse.self, from: data)

        guard let item = json?.items?.first else {
            throw BookLookupError.notFound
        }

        let info = item.volumeInfo

        // Google Books returns http:// thumbnails; force https
        let coverURL = info.imageLinks?.thumbnail?
            .replacingOccurrences(of: "http://", with: "https://")
            .replacingOccurrences(of: "&edge=curl", with: "")

        return Book(
            title: info.title ?? "Unknown Title",
            authors: info.authors ?? ["Unknown Author"],
            isbn: isbn,
            description: info.description,
            coverImageURL: coverURL,
            publishDate: info.publishedDate,
            sourceURL: info.previewLink
        )
    }
}

// MARK: - Google Books response shapes

private struct GoogleBooksResponse: Decodable {
    let items: [GoogleBooksItem]?
}

private struct GoogleBooksItem: Decodable {
    let volumeInfo: VolumeInfo
}

private struct VolumeInfo: Decodable {
    let title: String?
    let authors: [String]?
    let publishedDate: String?
    let description: String?
    let imageLinks: ImageLinks?
    let previewLink: String?
}

private struct ImageLinks: Decodable {
    let thumbnail: String?
    let smallThumbnail: String?
}
