import SwiftUI

struct BookScanResultView: View {
    @Environment(BookLibrary.self) private var library
    let book: Book
    var alreadyOwned: Bool = false
    @Binding var addStatus: ReadingStatus
    @Binding var addSeries: String?
    let onAdd: (() -> Void)?
    let onDismiss: () -> Void

    @State private var showingNewSeriesAlert = false
    @State private var newSeriesName = ""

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
                                default:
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

                // Status + series pickers — only shown when adding a new book
                if !alreadyOwned, onAdd != nil {
                    Picker("Add as", selection: $addStatus) {
                        ForEach(ReadingStatus.allCases, id: \.self) { status in
                            Label(status.displayName, systemImage: status.icon).tag(status)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.vertical, 2)

                    HStack {
                        Text("Series:")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Menu {
                            Button {
                                addSeries = nil
                            } label: {
                                Label("None", systemImage: addSeries == nil ? "checkmark" : "")
                            }
                            if !library.allSeries.isEmpty {
                                Divider()
                                ForEach(library.allSeries, id: \.self) { name in
                                    Button {
                                        addSeries = name
                                    } label: {
                                        Label(name, systemImage: addSeries == name ? "checkmark" : "")
                                    }
                                }
                            }
                            Divider()
                            Button {
                                showingNewSeriesAlert = true
                            } label: {
                                Label("Add New Series…", systemImage: "plus")
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(addSeries ?? "None")
                                    .font(.subheadline)
                                    .foregroundStyle(addSeries == nil ? .secondary : .primary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 6))
                        }
                        Spacer()
                    }
                    .alert("New Series", isPresented: $showingNewSeriesAlert) {
                        TextField("Series name", text: $newSeriesName)
                        Button("Add") {
                            let name = newSeriesName.trimmingCharacters(in: .whitespaces)
                            if !name.isEmpty { addSeries = name }
                            newSeriesName = ""
                        }
                        Button("Cancel", role: .cancel) { newSeriesName = "" }
                    }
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

    // MARK: - Cover placeholder

    private var coverPlaceholder: some View {
        let skip: Set<String> = ["a", "an", "the"]
        let words = book.title.split(separator: " ").filter { !skip.contains($0.lowercased()) }.prefix(2)
        let initials = words.compactMap { $0.first.map(String.init) }.joined()
        let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .cyan, .brown, .mint, .red]
        let color = palette[abs(book.title.hashValue) % palette.count]
        return RoundedRectangle(cornerRadius: 6)
            .fill(color.opacity(0.25))
            .overlay {
                Text(initials)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(color)
            }
    }
}

#Preview("New book") {
    BookScanResultView(book: .preview, addStatus: .constant(.unread), addSeries: .constant(nil), onAdd: {}, onDismiss: {})
        .padding()
        .environment(BookLibrary())
}

#Preview("Already owned") {
    BookScanResultView(book: .preview, alreadyOwned: true, addStatus: .constant(.unread), addSeries: .constant(nil), onAdd: nil, onDismiss: {})
        .padding()
        .environment(BookLibrary())
}
