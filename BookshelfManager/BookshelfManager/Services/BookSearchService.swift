import Foundation

struct BookSearchResult: Identifiable {
    let id = UUID()
    let title: String
    let authors: [String]
    let isbn: String?
    let coverURL: String?
    let publishYear: String?

    /// Convert to a Book when no full lookup is possible (no ISBN).
    func toBook(status: ReadingStatus) -> Book {
        Book(
            title: title,
            authors: authors.isEmpty ? ["Unknown Author"] : authors,
            isbn: isbn,
            coverImageURL: coverURL,
            publishDate: publishYear,
            readingStatus: status
        )
    }
}

enum SearchScope: String, CaseIterable {
    case all    = "All"
    case title  = "Title"
    case author = "Author"
}

enum BookSearchService {
    static func search(query: String, scope: SearchScope = .all) async throws -> [BookSearchResult] {
        var components = URLComponents(string: "https://openlibrary.org/search.json")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "limit",  value: "15"),
            URLQueryItem(name: "fields", value: "title,author_name,isbn,cover_i,first_publish_year")
        ]
        switch scope {
        case .all:    items.append(URLQueryItem(name: "q",      value: query))
        case .title:  items.append(URLQueryItem(name: "title",  value: query))
        case .author: items.append(URLQueryItem(name: "author", value: query))
        }
        components.queryItems = items

        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw BookLookupError.invalidResponse
        }

        let decoded = try JSONDecoder().decode(OLSearchResponse.self, from: data)

        return decoded.docs.compactMap { doc in
            guard !doc.title.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            // Prefer 13-digit ISBN
            let isbn = doc.isbn?.first { $0.count == 13 } ?? doc.isbn?.first
            let coverURL = doc.cover_i.map { "https://covers.openlibrary.org/b/id/\($0)-M.jpg" }
            return BookSearchResult(
                title: doc.title,
                authors: doc.author_name ?? [],
                isbn: isbn,
                coverURL: coverURL,
                publishYear: doc.first_publish_year.map(String.init)
            )
        }
    }
}

// MARK: - Decodable shapes

private struct OLSearchResponse: Decodable {
    let docs: [OLDoc]
}

private struct OLDoc: Decodable {
    let title: String
    let author_name: [String]?
    let isbn: [String]?
    let cover_i: Int?
    let first_publish_year: Int?
}
