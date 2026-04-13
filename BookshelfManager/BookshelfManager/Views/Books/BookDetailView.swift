import SwiftUI

struct BookDetailView: View {
    @Environment(BookLibrary.self) private var library
    @State private var book: Book
    @State private var saveConfirmed = false
    @State private var showingNewSeriesAlert = false
    @State private var newSeriesName = ""

    init(book: Book) {
        _book = State(initialValue: book)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headerSection
                    .padding(.bottom, 20)

                sectionDivider("Reading Status")
                statusPicker
                    .padding(.bottom, 20)

                sectionDivider("Series")
                seriesFields
                    .padding(.bottom, 20)

                sectionDivider("ISBN")
                TextField("ISBN", text: Binding(
                    get: { book.isbn ?? "" },
                    set: { book.isbn = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.trimmingCharacters(in: .whitespaces) }
                ))
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .font(.subheadline)
                .padding(.bottom, 20)

                sectionDivider("Publish Date")
                TextField("e.g. 2001 or 2001-06-15", text: Binding(
                    get: { book.publishDate ?? "" },
                    set: { book.publishDate = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.trimmingCharacters(in: .whitespaces) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.subheadline)
                .padding(.bottom, 20)

                sectionDivider("Description")
                TextEditor(text: Binding(
                    get: { book.description ?? "" },
                    set: { book.description = $0.isEmpty ? nil : $0 }
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 120)
                .padding(8)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .padding(.bottom, 20)

                if let urlString = book.sourceURL, let url = URL(string: urlString) {
                    sectionDivider("Source")
                    Link(destination: url) {
                        HStack {
                            Image(systemName: "globe")
                            Text(urlString)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .font(.caption)
                    }
                    .padding(.bottom, 20)
                }
            }
            .padding(.horizontal)
            .padding(.top, 16)
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task {
                        await library.update(book)
                        withAnimation { saveConfirmed = true }
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation { saveConfirmed = false }
                    }
                } label: {
                    Text(saveConfirmed ? "Saved ✓" : "Save")
                        .foregroundStyle(saveConfirmed ? .green : .accentColor)
                }
                .disabled(saveConfirmed)
            }
        }
        .onDisappear {
            Task { await library.update(book) }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 16) {
            coverImage

            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(.title3.bold())
                    .fixedSize(horizontal: false, vertical: true)

                Text(book.authors.joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if let publishDate = book.publishDate {
                    Text(publishDate)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

            }
        }
    }

    @ViewBuilder
    private var coverImage: some View {
        if let urlString = book.coverImageURL, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                default:
                    coverPlaceholder
                }
            }
            .frame(width: 90, height: 135)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
        } else {
            coverPlaceholder
                .frame(width: 90, height: 135)
        }
    }

    private var coverPlaceholder: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(placeholderColor.opacity(0.25))
            .overlay {
                Text(titleInitials)
                    .font(.system(size: 28, weight: .semibold))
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

    // MARK: - Status picker

    private var statusPicker: some View {
        Picker(selection: $book.readingStatus) {
            ForEach(ReadingStatus.allCases, id: \.self) { status in
                Label(status.displayName, systemImage: status.icon).tag(status)
            }
        } label: {
            HStack {
                Image(systemName: book.readingStatus.icon)
                    .foregroundStyle(statusColor)
                    .frame(width: 20)
                Text(book.readingStatus.displayName)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .pickerStyle(.menu)
        .padding(12)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .padding(.bottom, 4)
    }

    private var statusColor: Color {
        switch book.readingStatus {
        case .reading:   return .blue
        case .finished:  return .green
        case .wantToBuy: return .orange
        case .unread:    return .secondary
        }
    }

    // MARK: - Series fields

    private var seriesFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Series Name")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Menu {
                    // None / clear
                    Button {
                        book.series = nil
                        book.seriesVolume = nil
                    } label: {
                        Label("None", systemImage: book.series == nil ? "checkmark" : "")
                    }

                    // Existing series
                    if !library.allSeries.isEmpty {
                        Divider()
                        ForEach(library.allSeries, id: \.self) { name in
                            Button {
                                book.series = name
                            } label: {
                                Label(name, systemImage: book.series == name ? "checkmark" : "")
                            }
                        }
                    }

                    // Add new
                    Divider()
                    Button {
                        showingNewSeriesAlert = true
                    } label: {
                        Label("Add New Series…", systemImage: "plus")
                    }
                } label: {
                    HStack {
                        Text(book.series ?? "None")
                            .foregroundStyle(book.series == nil ? .tertiary : .primary)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .alert("New Series", isPresented: $showingNewSeriesAlert) {
                TextField("Series name", text: $newSeriesName)
                Button("Add") {
                    let name = newSeriesName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { book.series = name }
                    newSeriesName = ""
                }
                Button("Cancel", role: .cancel) { newSeriesName = "" }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Volume")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("e.g. 1", text: Binding(
                    get: { book.seriesVolume.map(String.init) ?? "" },
                    set: { book.seriesVolume = Int($0) }
                ))
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
            }
        }
    }

    // MARK: - Helpers

    private func sectionDivider(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .kerning(0.5)
            Divider()
        }
        .padding(.bottom, 8)
    }
}

#Preview {
    NavigationStack {
        BookDetailView(book: .preview)
            .environment(BookLibrary())
    }
}
