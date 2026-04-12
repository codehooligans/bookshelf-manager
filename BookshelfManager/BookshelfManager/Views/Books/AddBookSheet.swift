import SwiftUI

struct AddBookSheet: View {
    @Environment(BookLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("scanDefaultStatus") private var addStatus: ReadingStatus = .unread

    @Binding var query: String
    @Binding var scope: SearchScope
    @State private var results: [BookSearchResult] = []
    @State private var isSearching = false
    @State private var searchAttempted = false
    @State private var addingID: UUID? = nil
    @State private var addSeries: String? = nil
    @State private var showingNewSeriesAlert = false
    @State private var newSeriesName = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchControls
                Divider()
                resultsArea
            }
            .navigationTitle("Add Book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        query = ""
                        scope = .all
                        addSeries = nil
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: - Search controls

    private var searchControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search…", text: $query)
                    .submitLabel(.search)
                    .onSubmit { performSearch() }
                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                        searchAttempted = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 10))

            Picker("Search by", selection: $scope) {
                ForEach(SearchScope.allCases, id: \.self) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Add as:")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Picker("Add as", selection: $addStatus) {
                    ForEach(ReadingStatus.allCases, id: \.self) { status in
                        Label(status.displayName, systemImage: status.icon).tag(status)
                    }
                }
                .pickerStyle(.menu)
                Spacer()
            }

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
        .padding()
    }

    // MARK: - Results

    @ViewBuilder
    private var resultsArea: some View {
        if isSearching {
            Spacer()
            ProgressView("Searching…")
            Spacer()
        } else if results.isEmpty && searchAttempted {
            Spacer()
            ContentUnavailableView(
                "No Results",
                systemImage: "magnifyingglass",
                description: Text("Try different keywords or switch the search type.")
            )
            Spacer()
        } else if results.isEmpty {
            Spacer()
            VStack(spacing: 8) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("Search for a book above")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        } else {
            List(results) { result in
                resultRow(result)
            }
            .listStyle(.plain)
        }
    }

    private func resultRow(_ result: BookSearchResult) -> some View {
        let inCollection = result.isbn.map { library.contains(isbn: $0) } ?? false
        let justAdded = !inCollection && addingID == nil &&
                        (result.isbn.map { library.contains(isbn: $0) } ?? false)
        _ = justAdded // suppress unused warning — inCollection covers both states

        return HStack(spacing: 12) {
            // Cover
            Group {
                if let urlString = result.coverURL, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let img): img.resizable().scaledToFill()
                        default: coverPlaceholder(for: result.title)
                        }
                    }
                } else {
                    coverPlaceholder(for: result.title)
                }
            }
            .frame(width: 44, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            // Info
            VStack(alignment: .leading, spacing: 3) {
                Text(result.title)
                    .font(.body)
                    .lineLimit(2)
                if !result.authors.isEmpty {
                    Text(result.authors.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let year = result.publishYear {
                    Text(year)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if inCollection {
                    Text("In Collection")
                        .font(.caption2)
                        .foregroundStyle(.green)
                }
            }

            Spacer()

            // Action indicator
            if addingID == result.id {
                ProgressView()
                    .frame(width: 28, height: 28)
            } else if inCollection {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
            } else {
                Button {
                    addBook(result)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)
                .disabled(addingID != nil)
            }
        }
        .padding(.vertical, 4)
    }

    private func coverPlaceholder(for title: String) -> some View {
        let skip: Set<String> = ["a", "an", "the"]
        let words = title.split(separator: " ").filter { !skip.contains($0.lowercased()) }.prefix(2)
        let initials = words.compactMap { $0.first.map(String.init) }.joined()
        let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .cyan, .brown, .mint, .red]
        let color = palette[abs(title.hashValue) % palette.count]
        return RoundedRectangle(cornerRadius: 4)
            .fill(color.opacity(0.25))
            .overlay {
                Text(initials)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
            }
    }

    // MARK: - Actions

    private func performSearch() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        isSearching = true
        searchAttempted = true
        results = []
        Task {
            do {
                results = try await BookSearchService.search(query: q, scope: scope)
            } catch {
                results = []
            }
            isSearching = false
        }
    }

    private func addBook(_ result: BookSearchResult) {
        addingID = result.id
        Task {
            var book: Book
            if let isbn = result.isbn {
                if var looked = try? await BookLookupService.lookup(isbn: isbn) {
                    // Always use the cover the user saw in search results for consistency
                    if let searchCover = result.coverURL {
                        looked.coverImageURL = searchCover
                    }
                    book = looked
                } else {
                    book = result.toBook(status: addStatus)
                }
            } else {
                book = result.toBook(status: addStatus)
            }
            book.readingStatus = addStatus
            if let series = addSeries { book.series = series }
            await library.add(book)
            addingID = nil   // clears spinner; library update triggers row re-render
        }
    }
}

#Preview {
    AddBookSheet(query: .constant(""), scope: .constant(.all))
        .environment(BookLibrary())
}
