import Foundation

/// Persists each book as an Obsidian-compatible markdown file.
/// Storage location: iCloud Drive > BookshelfManager/ (falls back to local Documents if iCloud is unavailable).
final class MarkdownBookRepository: BookRepository {

    // MARK: - Storage location

    private var storageDirectory: URL {
        if let iCloud = FileManager.default.url(forUbiquityContainerIdentifier: nil) {
            let dir = iCloud.appendingPathComponent("Documents/BookshelfManager", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        let local = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BookshelfManager", isDirectory: true)
        try? FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        return local
    }

    // MARK: - BookRepository

    func loadAll() async throws -> [Book] {
        let dir = storageDirectory
        return try await Task.detached(priority: .userInitiated) {
            let urls = try FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil
            ).filter { $0.pathExtension == "md" }

            return urls.compactMap { url -> Book? in
                let coordinator = NSFileCoordinator()
                var coordinatorError: NSError?
                var book: Book?

                coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatorError) { coordinatedURL in
                    guard let content = try? String(contentsOf: coordinatedURL, encoding: .utf8) else { return }
                    book = MarkdownBookRepository.parse(markdown: content)
                }

                if let error = coordinatorError {
                    print("[Repo] Coordination error reading \(url.lastPathComponent): \(error)")
                }
                return book
            }
        }.value
    }

    func save(_ book: Book) async throws {
        let url = fileURL(for: book)
        let markdown = Self.encode(book: book)
        try await Task.detached(priority: .userInitiated) {
            let coordinator = NSFileCoordinator()
            var coordinatorError: NSError?
            var writeError: Error?

            coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                do {
                    try markdown.write(to: coordinatedURL, atomically: true, encoding: .utf8)
                } catch {
                    writeError = error
                }
            }

            if let error = (coordinatorError as Error?) ?? writeError { throw error }
        }.value
    }

    func delete(_ book: Book) async throws {
        let url = fileURL(for: book)
        try await Task.detached(priority: .userInitiated) {
            let coordinator = NSFileCoordinator()
            var coordinatorError: NSError?
            var deleteError: Error?

            coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordinatorError) { coordinatedURL in
                do {
                    try FileManager.default.removeItem(at: coordinatedURL)
                } catch {
                    deleteError = error
                }
            }

            if let error = (coordinatorError as Error?) ?? deleteError { throw error }
        }.value
    }

    func update(_ book: Book) async throws {
        try await save(book)
    }

    // MARK: - File naming

    private func fileURL(for book: Book) -> URL {
        storageDirectory.appendingPathComponent(filename(for: book))
    }

    private func filename(for book: Book) -> String {
        let author = book.authors.first ?? "Unknown Author"
        return Self.sanitize("\(author) - \(book.title)") + ".md"
    }

    // MARK: - Markdown encoding

    nonisolated static func encode(book: Book) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        var lines: [String] = ["---"]
        lines.append("id: \(book.id.uuidString)")
        lines.append("title: \"\(escapeYAML(book.title))\"")
        lines.append("authors:")
        for author in book.authors {
            lines.append("  - \"\(escapeYAML(author))\"")
        }
        if let isbn = book.isbn        { lines.append("isbn: \"\(isbn)\"") }
        if let series = book.series    { lines.append("series: \"\(escapeYAML(series))\"") }
        if let vol = book.seriesVolume { lines.append("seriesVolume: \(vol)") }
        if let cover = book.coverImageURL { lines.append("coverImageURL: \"\(cover)\"") }
        if let date = book.publishDate { lines.append("publishDate: \"\(escapeYAML(date))\"") }
        if let src = book.sourceURL    { lines.append("sourceURL: \"\(src)\"") }
        lines.append("status: \(book.readingStatus.rawValue)")
        lines.append("dateAdded: \(formatter.string(from: book.dateAdded))")
        if let finished = book.dateFinished {
            lines.append("dateFinished: \(formatter.string(from: finished))")
        }
        if !book.tags.isEmpty {
            lines.append("tags: [\(book.tags.map { "\"\($0)\"" }.joined(separator: ", "))]")
        }
        lines.append("---")
        lines.append("")
        if let description = book.description { lines.append(description) }
        return lines.joined(separator: "\n")
    }

    // MARK: - Markdown parsing

    nonisolated static func parse(markdown: String) -> Book? {
        let lines = markdown.components(separatedBy: "\n")
        guard lines.first == "---",
              let closingIndex = lines.dropFirst().firstIndex(of: "---") else { return nil }

        let frontmatter = lines[1..<closingIndex]
        var fields: [String: String] = [:]
        var authors: [String] = []
        var tags: [String] = []
        var parsingAuthors = false

        for line in frontmatter {
            if line.hasPrefix("  - ") && parsingAuthors {
                authors.append(trimYAMLQuotes(String(line.dropFirst(4))))
                continue
            }
            parsingAuthors = false

            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            let value = parts[1].trimmingCharacters(in: .whitespaces)

            if key == "authors" { parsingAuthors = true; continue }
            if key == "tags" {
                let stripped = value.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                tags = stripped.components(separatedBy: ",")
                    .map { trimYAMLQuotes($0) }
                    .filter { !$0.isEmpty }
                continue
            }
            fields[key] = value
        }

        guard let rawTitle = fields["title"] else { return nil }
        let title = trimYAMLQuotes(rawTitle)

        // Try full timestamp first (new format), fall back to date-only (legacy format).
        let fullFormatter = ISO8601DateFormatter()
        fullFormatter.formatOptions = [.withInternetDateTime]
        let dateOnlyFormatter = ISO8601DateFormatter()
        dateOnlyFormatter.formatOptions = [.withFullDate]
        func parseDate(_ string: String) -> Date? {
            fullFormatter.date(from: string) ?? dateOnlyFormatter.date(from: string)
        }

        let bodyStart = closingIndex + 2
        let description: String? = bodyStart < lines.count
            ? lines[bodyStart...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            : nil

        return Book(
            id: UUID(uuidString: fields["id"] ?? "") ?? UUID(),
            title: title,
            authors: authors.isEmpty ? ["Unknown Author"] : authors,
            isbn: fields["isbn"].map(trimYAMLQuotes),
            series: fields["series"].map(trimYAMLQuotes),
            seriesVolume: fields["seriesVolume"].flatMap(Int.init),
            description: description.flatMap { $0.isEmpty ? nil : $0 },
            coverImageURL: fields["coverImageURL"].map(trimYAMLQuotes),
            publishDate: fields["publishDate"].map(trimYAMLQuotes),
            sourceURL: fields["sourceURL"].map(trimYAMLQuotes),
            readingStatus: ReadingStatus(rawValue: fields["status"] ?? "") ?? .unread,
            dateAdded: fields["dateAdded"].flatMap { parseDate($0) } ?? Date(),
            dateFinished: fields["dateFinished"].flatMap { parseDate($0) },
            tags: tags
        )
    }

    // MARK: - String helpers

    nonisolated private static func sanitize(_ string: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|")
        return string.components(separatedBy: unsafe).joined(separator: "-")
    }

    nonisolated private static func escapeYAML(_ string: String) -> String {
        string.replacingOccurrences(of: "\"", with: "\\\"")
    }

    nonisolated private static func trimYAMLQuotes(_ string: String) -> String {
        var s = string.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
        }
        return s.replacingOccurrences(of: "\\\"", with: "\"")
    }
}
