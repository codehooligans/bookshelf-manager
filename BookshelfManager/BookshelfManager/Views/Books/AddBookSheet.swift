import SwiftUI

struct AddBookSheet: View {
    @Environment(BookLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("scanDefaultStatus") private var addStatus: ReadingStatus = .unread

    /// Optional ISBN to pre-populate when opening from a barcode scan "not found" result.
    var initialISBN: String = ""

    // Search form fields
    @State private var isbnQuery = ""
    @State private var titleQuery = ""
    @State private var authorQuery = ""

    // Navigation to results
    @State private var showingResults = false

    // Results state
    @State private var results: [BookSearchResult] = []
    @State private var isSearching = false
    @State private var isLoadingMore = false
    @State private var hasMore = false
    @State private var currentOffset = 0
    @State private var addingID: UUID? = nil

    // Series
    @State private var addSeries: String? = nil
    @State private var showingNewSeriesAlert = false
    @State private var newSeriesName = ""

    // Manual entry
    @State private var showingManualEntry = false
    @State private var manualTitle = ""
    @State private var manualAuthor = ""
    @State private var manualPublishDate = ""
    @State private var manualAddConfirmed = false
    @FocusState private var manualTitleFocused: Bool
    @FocusState private var titleFieldFocused: Bool
    @FocusState private var authorFieldFocused: Bool

    private var canSearch: Bool {
        !isbnQuery.trimmingCharacters(in: .whitespaces).isEmpty ||
        !titleQuery.trimmingCharacters(in: .whitespaces).isEmpty ||
        !authorQuery.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if showingManualEntry {
                    manualEntryForm
                } else {
                    searchForm
                }
            }
            .navigationTitle("Add Book")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showingResults) {
                resultsView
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
            .toolbar {
                if !showingManualEntry {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { resetAndDismiss() }
                    }
                }
                if !showingManualEntry {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            manualTitle = titleQuery.trimmingCharacters(in: .whitespaces)
                            manualAuthor = authorQuery.trimmingCharacters(in: .whitespaces)
                            showingManualEntry = true
                            manualTitleFocused = manualTitle.isEmpty
                        } label: {
                            Label("Add Manually", systemImage: "square.and.pencil")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Search form

    private var searchForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ISBN").font(.caption).foregroundStyle(.secondary)
                        TextField("9780000000000", text: $isbnQuery)
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { titleFieldFocused = true }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Title").font(.caption).foregroundStyle(.secondary)
                        TextField("Book title", text: $titleQuery)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                            .focused($titleFieldFocused)
                            .submitLabel(.next)
                            .onSubmit { authorFieldFocused = true }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Author").font(.caption).foregroundStyle(.secondary)
                        TextField("Author name", text: $authorQuery)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                            .focused($authorFieldFocused)
                            .submitLabel(.search)
                            .onSubmit { performSearch() }
                    }
                }

                Button("Search") { performSearch() }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSearch)
                    .padding(.top, 4)
            }
            .padding()
        }
        .onAppear {
            if !initialISBN.isEmpty && isbnQuery.isEmpty {
                isbnQuery = initialISBN
            }
        }
    }

    // MARK: - Results view (pushed onto NavigationStack)

    private var resultsView: some View {
        resultsContent
            .safeAreaInset(edge: .bottom) {
                addOptionsBar
            }
            .navigationTitle("Results")
            .navigationBarTitleDisplayMode(.inline)
    }

    private var addOptionsBar: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(ReadingStatus.allCases, id: \.self) { status in
                    Button { addStatus = status } label: {
                        Label(status.displayName, systemImage: status.icon)
                    }
                }
            } label: {
                Label(addStatus.displayName, systemImage: addStatus.icon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Menu {
                Button { addSeries = nil } label: {
                    Label("None", systemImage: addSeries == nil ? "checkmark" : "")
                }
                if !library.allSeries.isEmpty {
                    Divider()
                    ForEach(library.allSeries, id: \.self) { name in
                        Button { addSeries = name } label: {
                            Label(name, systemImage: addSeries == name ? "checkmark" : "")
                        }
                    }
                }
                Divider()
                Button { showingNewSeriesAlert = true } label: {
                    Label("Add New Series…", systemImage: "plus")
                }
            } label: {
                Label(addSeries ?? "No Series", systemImage: "books.vertical")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }

    @ViewBuilder
    private var resultsContent: some View {
        if isSearching {
            ProgressView("Searching…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if results.isEmpty {
            ContentUnavailableView(
                "No Results",
                systemImage: "magnifyingglass",
                description: Text("Try different keywords or add the book manually.")
            )
        } else {
            List {
                ForEach(results) { result in
                    resultRow(result)
                }
                if hasMore {
                    HStack {
                        Spacer()
                        if isLoadingMore {
                            ProgressView()
                        } else {
                            Button("Load More") { loadMore() }
                                .buttonStyle(.bordered)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
        }
    }

    private func resultRow(_ result: BookSearchResult) -> some View {
        let inCollection = result.isbn.map { library.contains(isbn: $0) } ?? false

        return HStack(spacing: 12) {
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

            if addingID == result.id {
                ProgressView().frame(width: 28, height: 28)
            } else if inCollection {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
            } else {
                Button { addBook(result) } label: {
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

    // MARK: - Manual entry form

    private var manualEntryForm: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Book details
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Title").font(.caption).foregroundStyle(.secondary)
                            TextField("Title", text: $manualTitle)
                                .focused($manualTitleFocused)
                                .autocorrectionDisabled()
                                .textFieldStyle(.roundedBorder)
                                .submitLabel(.next)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Author").font(.caption).foregroundStyle(.secondary)
                            TextField("Author name", text: $manualAuthor)
                                .autocorrectionDisabled()
                                .textFieldStyle(.roundedBorder)
                                .submitLabel(.next)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Publish Date").font(.caption).foregroundStyle(.secondary)
                            TextField("e.g. 2024", text: $manualPublishDate)
                                .keyboardType(.numbersAndPunctuation)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    Divider()

                    // Status + Series — bordered menu buttons (same pattern as results bar)
                    HStack(spacing: 12) {
                        Menu {
                            ForEach(ReadingStatus.allCases, id: \.self) { status in
                                Button { addStatus = status } label: {
                                    Label(status.displayName, systemImage: status.icon)
                                }
                            }
                        } label: {
                            Label(addStatus.displayName, systemImage: addStatus.icon)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Menu {
                            Button { addSeries = nil } label: {
                                Label("None", systemImage: addSeries == nil ? "checkmark" : "")
                            }
                            if !library.allSeries.isEmpty {
                                Divider()
                                ForEach(library.allSeries, id: \.self) { name in
                                    Button { addSeries = name } label: {
                                        Label(name, systemImage: addSeries == name ? "checkmark" : "")
                                    }
                                }
                            }
                            Divider()
                            Button { showingNewSeriesAlert = true } label: {
                                Label("New Series", systemImage: "plus")
                            }
                        } label: {
                            Label(addSeries ?? "No Series", systemImage: "books.vertical")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding()
            }

            Divider()

            Button {
                addManualBook()
            } label: {
                Group {
                    if addingID != nil {
                        ProgressView()
                    } else if manualAddConfirmed {
                        Label("Added ✓", systemImage: "checkmark.circle.fill")
                    } else {
                        Label("Add Book", systemImage: "plus.circle.fill")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(manualAddConfirmed ? .green : .accentColor)
            .disabled(manualTitle.trimmingCharacters(in: .whitespaces).isEmpty || addingID != nil || manualAddConfirmed)
            .padding()

            Button("Cancel") {
                showingManualEntry = false
                manualTitle = ""
                manualAuthor = ""
                manualPublishDate = ""
            }
            .foregroundStyle(.secondary)
            .padding(.bottom)
        }
    }

    // MARK: - Actions

    private func performSearch() {
        let isbn = isbnQuery.trimmingCharacters(in: .whitespaces)
        let title = titleQuery.trimmingCharacters(in: .whitespaces)
        let author = authorQuery.trimmingCharacters(in: .whitespaces)
        guard !isbn.isEmpty || !title.isEmpty || !author.isEmpty else { return }

        isSearching = true
        results = []
        currentOffset = 0
        hasMore = false
        showingResults = true

        // ISBN provided and valid — do direct lookup, skip text search
        if let cleanISBN = extractISBN(from: isbn) {
            Task {
                do {
                    let book = try await BookLookupService.lookup(isbn: cleanISBN)
                    results = [BookSearchResult(
                        title: book.title,
                        authors: book.authors,
                        isbn: book.isbn,
                        coverURL: book.coverImageURL,
                        publishYear: book.publishDate
                    )]
                } catch {
                    results = []
                }
                isSearching = false
            }
            return
        }

        Task {
            do {
                let response = try await BookSearchService.search(title: title, author: author, offset: 0)
                results = response.results
                hasMore = response.hasMore
                currentOffset = response.results.count
            } catch {
                results = []
            }
            isSearching = false
        }
    }

    private func loadMore() {
        let title = titleQuery.trimmingCharacters(in: .whitespaces)
        let author = authorQuery.trimmingCharacters(in: .whitespaces)
        guard !isLoadingMore else { return }
        isLoadingMore = true
        Task {
            do {
                let response = try await BookSearchService.search(title: title, author: author, offset: currentOffset)
                results.append(contentsOf: response.results)
                hasMore = response.hasMore
                currentOffset += response.results.count
            } catch {}
            isLoadingMore = false
        }
    }

    private func addManualBook() {
        let title = manualTitle.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let authors = manualAuthor.trimmingCharacters(in: .whitespaces)
        let publishDate = manualPublishDate.trimmingCharacters(in: .whitespaces)
        var book = Book(
            title: title,
            authors: authors.isEmpty ? ["Unknown Author"] : [authors],
            publishDate: publishDate.isEmpty ? nil : publishDate,
            readingStatus: addStatus
        )
        if let series = addSeries { book.series = series }
        addingID = book.id
        Task {
            await library.add(book)
            addingID = nil
            withAnimation { manualAddConfirmed = true }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { manualAddConfirmed = false }
            showingManualEntry = false
            manualTitle = ""
            manualAuthor = ""
            manualPublishDate = ""
        }
    }

    private func addBook(_ result: BookSearchResult) {
        addingID = result.id
        Task {
            var book: Book
            if let isbn = result.isbn {
                if var looked = try? await BookLookupService.lookup(isbn: isbn) {
                    // Always prefer the title/authors/cover the user saw in search results.
                    looked.title = result.title
                    if !result.authors.isEmpty { looked.authors = result.authors }
                    if let searchCover = result.coverURL { looked.coverImageURL = searchCover }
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
            addingID = nil
        }
    }

    /// Returns a normalized ISBN string if the input is a valid ISBN-10 or ISBN-13.
    private func extractISBN(from query: String) -> String? {
        guard !query.isEmpty else { return nil }
        let stripped = query
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        if stripped.count == 13 && stripped.allSatisfy({ $0.isNumber }) {
            return stripped
        }
        if stripped.count == 10 {
            let body = stripped.dropLast()
            let last = stripped.last!
            if body.allSatisfy({ $0.isNumber }) && (last.isNumber || last == "X" || last == "x") {
                return stripped
            }
        }
        return nil
    }

    private func resetAndDismiss() {
        isbnQuery = ""
        titleQuery = ""
        authorQuery = ""
        addSeries = nil
        showingManualEntry = false
        manualTitle = ""
        manualAuthor = ""
        manualPublishDate = ""
        results = []
        showingResults = false
        dismiss()
    }
}

#Preview {
    AddBookSheet()
        .environment(BookLibrary())
}
