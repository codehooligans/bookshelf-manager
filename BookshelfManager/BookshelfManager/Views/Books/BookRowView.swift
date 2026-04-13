import SwiftUI

struct BookRowView: View {
    let book: Book
    var onAuthorTap: (() -> Void)? = nil
    var onSeriesTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            // Cover thumbnail
            Group {
                if let urlString = book.coverImageURL, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            coverPlaceholder
                        }
                    }
                } else {
                    coverPlaceholder
                }
            }
            .frame(width: 40, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(.body)
                    .lineLimit(2)

                // Year · Author on one line
                let yearPrefix = publishYear.map { "\($0) · " } ?? ""
                if let tap = onAuthorTap {
                    Button(action: tap) {
                        Text(yearPrefix + book.primaryAuthor)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(yearPrefix + book.primaryAuthor)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let series = book.series {
                    let label = book.seriesVolume.map { "\(series) #\($0)" } ?? series
                    if let tap = onSeriesTap {
                        Button(action: tap) {
                            Text(label)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(label)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            statusBadge
        }
        .padding(.vertical, 2)
    }

    /// Extracts a 4-digit year from whatever format publishDate is stored in.
    private var publishYear: String? {
        guard let raw = book.publishDate else { return nil }
        // Find first run of exactly 4 digits that looks like a year (1000–2999)
        let pattern = /\b([12]\d{3})\b/
        return raw.firstMatch(of: pattern).map { String($0.1) }
    }

    private var coverPlaceholder: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(placeholderColor.opacity(0.25))
            .overlay {
                Text(titleInitials)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(placeholderColor)
            }
    }

    private var titleInitials: String {
        let skip: Set<String> = ["a", "an", "the"]
        let words = book.title
            .split(separator: " ")
            .filter { !skip.contains($0.lowercased()) }
            .prefix(2)
        return words.compactMap { $0.first.map(String.init) }.joined()
    }

    private var placeholderColor: Color {
        let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .cyan, .brown, .mint, .red]
        let index = abs(book.title.hashValue) % palette.count
        return palette[index]
    }

    private var statusBadge: some View {
        Image(systemName: book.readingStatus.icon)
            .font(.caption)
            .foregroundStyle(badgeColor)
    }

    private var badgeColor: Color {
        switch book.readingStatus {
        case .unread:    return .secondary
        case .reading:   return .blue
        case .finished:  return .green
        case .wantToBuy: return .orange
        }
    }
}

#Preview {
    List {
        BookRowView(book: .preview)
        BookRowView(book: Book(
            title: "The Dark Vineyard",
            authors: ["Martin Walker"],
            series: "Bruno Chief of Police",
            seriesVolume: 2,
            readingStatus: .finished
        ))
    }
}
