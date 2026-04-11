import SwiftUI

struct BookScanResultView: View {
    let book: Book
    var alreadyOwned: Bool = false
    @Binding var addStatus: ReadingStatus
    let onAdd: (() -> Void)?
    let onDismiss: () -> Void

    private var coverPlaceholder: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.secondary.opacity(0.2))
            .overlay {
                Image(systemName: "book.closed")
                    .foregroundStyle(.secondary)
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if alreadyOwned {
                    Label("Already in your collection", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                }

                HStack(alignment: .top, spacing: 16) {
                    // Cover image
                    Group {
                        if let urlString = book.coverImageURL, let url = URL(string: urlString) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFill()
                                case .failure, .empty:
                                    coverPlaceholder
                                @unknown default:
                                    coverPlaceholder
                                }
                            }
                        } else {
                            coverPlaceholder
                        }
                    }
                    .frame(width: 80, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.title)
                            .font(.headline)
                        Text(book.authors.joined(separator: ", "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let series = book.series, let vol = book.seriesVolume {
                            Text("\(series) #\(vol)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let isbn = book.isbn {
                            Text("ISBN: \(isbn)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                if let description = book.description {
                    Text(description)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }

                // Status picker — only shown when adding a new book
                if !alreadyOwned, onAdd != nil {
                    Picker("Add as", selection: $addStatus) {
                        ForEach(ReadingStatus.allCases, id: \.self) { status in
                            Label(status.displayName, systemImage: status.icon).tag(status)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.vertical, 4)
                }

                HStack(spacing: 12) {
                    if !alreadyOwned, let onAdd {
                        Button(action: onAdd) {
                            Label("Add", systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Button(action: onDismiss) {
                        Text(alreadyOwned ? "Done" : "Skip")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.top, 8)
        }
    }
}

#Preview("New book") {
    BookScanResultView(book: .preview, addStatus: .constant(.unread), onAdd: {}, onDismiss: {})
        .padding()
}

#Preview("Already owned") {
    BookScanResultView(book: .preview, alreadyOwned: true, addStatus: .constant(.unread), onAdd: nil, onDismiss: {})
        .padding()
}
