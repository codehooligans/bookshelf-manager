import SwiftUI

struct BookRowView: View {
    let book: Book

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
                Text(book.primaryAuthor)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let series = book.series, let vol = book.seriesVolume {
                    Text("\(series) #\(vol)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            statusBadge
        }
        .padding(.vertical, 2)
    }

    private var coverPlaceholder: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.secondary.opacity(0.2))
            .overlay {
                Image(systemName: "book.closed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
