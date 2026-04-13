import SwiftUI

struct BooksView: View {
    @Environment(BookLibrary.self) private var library
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var searchField = SearchField.all
    @State private var sortOrder = SortOrder.title
    @State private var statusFilter: ReadingStatus? = nil
    @State private var seriesPresence = SeriesPresence.any
    @State private var showingAddSheet = false
    @State private var addBookQuery = ""
    @State private var addBookScope = SearchScope.all
    @FocusState private var searchFocused: Bool

    enum SeriesPresence {
        case any, hasSeries, noSeries
        var label: String {
            switch self {
            case .any:       return "Any"
            case .hasSeries: return "In a Series"
            case .noSeries:  return "Standalone"
            }
        }
    }

    // Bulk selection
    @State private var isSelecting = false
    @State private var selectedIDs = Set<UUID>()
    @State private var showingBulkDeleteConfirm = false
    @State private var showingBulkNewSeriesAlert = false
    @State private var bulkNewSeriesName = ""

    enum SortOrder: String, CaseIterable {
        case title       = "Title A–Z"
        case dateAdded   = "Date Added"
        case publishDate = "Publish Date"
        case seriesOrder = "Series Order"
    }

    enum SearchField: String, CaseIterable {
        case all    = "All"
        case title  = "Title"
        case author = "Author"
        case series = "Series"
    }

    var filteredBooks: [Book] {
        var result = library.books

        if let filter = statusFilter {
            result = result.filter { $0.readingStatus == filter }
        }

        switch seriesPresence {
        case .any: break
        case .hasSeries: result = result.filter { $0.series != nil }
        case .noSeries:  result = result.filter { $0.series == nil }
        }

        if !searchText.isEmpty {
            let q = searchText.lowercased()
            result = result.filter { book in
                switch searchField {
                case .all:
                    return book.title.lowercased().contains(q) ||
                           book.authors.joined(separator: " ").lowercased().contains(q) ||
                           (book.series?.lowercased().contains(q) ?? false)
                case .title:
                    return book.title.lowercased().contains(q)
                case .author:
                    return book.authors.joined(separator: " ").lowercased().contains(q)
                case .series:
                    return book.series?.lowercased().contains(q) ?? false
                }
            }
        }

        switch sortOrder {
        case .title:
            result.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .dateAdded:
            result.sort { $0.dateAdded > $1.dateAdded }
        case .publishDate:
            result.sort { a, b in
                // Sort descending (newest first). Books with no publish date go last.
                switch (a.publishDate, b.publishDate) {
                case (nil, nil):       return a.title.localizedCompare(b.title) == .orderedAscending
                case (nil, _):         return false
                case (_, nil):         return true
                case (let pa?, let pb?): return pa > pb
                }
            }
        case .seriesOrder:
            result.sort { a, b in
                switch (a.series, b.series) {
                case (nil, nil):
                    return a.title.localizedCompare(b.title) == .orderedAscending
                case (nil, _):
                    return false
                case (_, nil):
                    return true
                case (let sa?, let sb?):
                    if sa != sb { return sa.localizedCompare(sb) == .orderedAscending }
                    switch (a.seriesVolume, b.seriesVolume) {
                    case (nil, nil): return a.title.localizedCompare(b.title) == .orderedAscending
                    case (nil, _):   return false
                    case (_, nil):   return true
                    case (let va?, let vb?): return va < vb
                    }
                }
            }
        }

        return result
    }

    private var isFiltered: Bool { statusFilter != nil || sortOrder != .title || seriesPresence != .any }
    private var allFilteredSelected: Bool {
        !filteredBooks.isEmpty && filteredBooks.allSatisfy { selectedIDs.contains($0.id) }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(.systemBackground))

                Divider()

                Group {
                    if library.books.isEmpty {
                        Spacer()
                        ContentUnavailableView(
                            "No Books Yet",
                            systemImage: "books.vertical",
                            description: Text("Scan a barcode or add a book manually to get started.")
                        )
                        Spacer()
                    } else if filteredBooks.isEmpty {
                        Spacer()
                        ContentUnavailableView(
                            "No Results",
                            systemImage: "magnifyingglass",
                            description: Text("Try different keywords or change the filter.")
                        )
                        Spacer()
                    } else {
                        List {
                            ForEach(filteredBooks) { book in
                                if isSelecting {
                                    Button { toggleSelection(book) } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: selectedIDs.contains(book.id)
                                                  ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(selectedIDs.contains(book.id) ? .blue : .secondary)
                                                .font(.title3)
                                                .frame(width: 26)
                                            BookRowView(book: book)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    NavigationLink(destination: BookDetailView(book: book)) {
                                        BookRowView(
                                            book: book,
                                            onAuthorTap: {
                                                searchText = book.primaryAuthor
                                                searchField = .author
                                                searchFocused = false
                                            },
                                            onSeriesTap: book.series.map { series in
                                                {
                                                    searchText = series
                                                    searchField = .series
                                                    searchFocused = false
                                                }
                                            }
                                        )
                                    }
                                }
                            }
                            .onDelete { indexSet in
                                guard !isSelecting else { return }
                                for index in indexSet {
                                    let book = filteredBooks[index]
                                    Task { await library.delete(book) }
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollDismissesKeyboard(.immediately)
                    }
                }
            }
            .navigationTitle(isSelecting
                ? (selectedIDs.isEmpty ? "Select Books" : "\(selectedIDs.count) Selected")
                : "Books")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if isSelecting && !selectedIDs.isEmpty {
                    bulkActionBar
                }
            }
            .onChange(of: appState.pendingBooksFilter) { _, link in
                guard let link else { return }
                applyDeepLink(link)
                appState.pendingBooksFilter = nil
            }
            .onChange(of: appState.pendingSearch) { _, search in
                guard let search else { return }
                exitSelectionMode()
                searchText = search.text
                searchField = search.isAuthor ? .author : .series
                statusFilter = search.statusFilter
                sortOrder = search.useSeriesOrder ? .seriesOrder : .title
                switch search.seriesHint {
                case .any:       seriesPresence = .any
                case .hasSeries: seriesPresence = .hasSeries
                case .noSeries:  seriesPresence = .noSeries
                }
                appState.pendingSearch = nil
            }
            .sheet(isPresented: $showingAddSheet) {
                AddBookSheet(query: $addBookQuery, scope: $addBookScope)
                    .environment(library)
            }
            .confirmationDialog(
                "Delete \(selectedIDs.count) book\(selectedIDs.count == 1 ? "" : "s")?",
                isPresented: $showingBulkDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) { bulkDelete() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("New Series", isPresented: $showingBulkNewSeriesAlert) {
                TextField("Series name", text: $bulkNewSeriesName)
                Button("Assign") {
                    let name = bulkNewSeriesName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { bulkSetSeries(name) }
                    bulkNewSeriesName = ""
                }
                Button("Cancel", role: .cancel) { bulkNewSeriesName = "" }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { searchFocused = false }
                }

                if isSelecting {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(allFilteredSelected ? "None" : "All") {
                            if allFilteredSelected {
                                selectedIDs.removeAll()
                            } else {
                                selectedIDs.formUnion(filteredBooks.map { $0.id })
                            }
                        }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Cancel") { exitSelectionMode() }
                    }
                } else {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Menu {
                            Menu("Sort: \(sortOrder.rawValue)") {
                                Picker("Sort By", selection: $sortOrder) {
                                    ForEach(SortOrder.allCases, id: \.self) { order in
                                        Text(order.rawValue).tag(order)
                                    }
                                }
                                .pickerStyle(.inline)
                            }
                            Menu("Status: \(statusFilter?.displayName ?? "All")") {
                                Picker("Status", selection: $statusFilter) {
                                    Text("All").tag(Optional<ReadingStatus>.none)
                                    ForEach(ReadingStatus.allCases, id: \.self) { status in
                                        Label(status.displayName, systemImage: status.icon)
                                            .tag(Optional(status))
                                    }
                                }
                                .pickerStyle(.inline)
                            }
                            Menu("Series: \(seriesPresence.label)") {
                                Picker("Series", selection: $seriesPresence) {
                                    Text("Any").tag(SeriesPresence.any)
                                    Text("In a Series").tag(SeriesPresence.hasSeries)
                                    Text("Standalone").tag(SeriesPresence.noSeries)
                                }
                                .pickerStyle(.inline)
                            }
                            Divider()
                            Button(role: .destructive) {
                                sortOrder = .title
                                statusFilter = nil
                                seriesPresence = .any
                            } label: {
                                Label("Reset Filters", systemImage: "arrow.counterclockwise")
                            }
                            .disabled(!isFiltered)
                        } label: {
                            Image(systemName: isFiltered
                                  ? "line.3.horizontal.decrease.circle.fill"
                                  : "line.3.horizontal.decrease.circle")
                        }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Select") { isSelecting = true }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showingAddSheet = true } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Custom search bar

    private var searchBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search…", text: $searchText)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .onSubmit { searchFocused = false }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 10))

            Picker("Search in", selection: $searchField) {
                ForEach(SearchField.allCases, id: \.self) { field in
                    Text(field.rawValue).tag(field)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Bulk action bar

    private var bulkActionBar: some View {
        HStack(spacing: 12) {
            // Set Status
            Menu {
                ForEach(ReadingStatus.allCases, id: \.self) { status in
                    Button {
                        bulkSetStatus(status)
                    } label: {
                        Label(status.displayName, systemImage: status.icon)
                    }
                }
            } label: {
                Label("Status", systemImage: "book.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // Set Series
            Menu {
                Button {
                    bulkSetSeries(nil)
                } label: {
                    Label("Clear Series", systemImage: "xmark.circle")
                }
                if !library.allSeries.isEmpty {
                    Divider()
                    ForEach(library.allSeries, id: \.self) { name in
                        Button { bulkSetSeries(name) } label: { Text(name) }
                    }
                }
                Divider()
                Button {
                    showingBulkNewSeriesAlert = true
                } label: {
                    Label("Add New Series…", systemImage: "plus")
                }
            } label: {
                Label("Series", systemImage: "books.vertical")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // Delete
            Button(role: .destructive) {
                showingBulkDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }

    // MARK: - Selection helpers

    private func applyDeepLink(_ link: AppState.BooksDeepLink) {
        exitSelectionMode()
        searchText = ""
        sortOrder = .title
        switch link {
        case .status(let s):
            statusFilter = s
            seriesPresence = .any
        case .statusAndSeries(let s, let hasSeries):
            statusFilter = s
            seriesPresence = hasSeries ? .hasSeries : .noSeries
        }
    }

    private func toggleSelection(_ book: Book) {
        if selectedIDs.contains(book.id) {
            selectedIDs.remove(book.id)
        } else {
            selectedIDs.insert(book.id)
        }
    }

    private func exitSelectionMode() {
        isSelecting = false
        selectedIDs.removeAll()
    }

    // MARK: - Bulk actions

    private func bulkSetStatus(_ status: ReadingStatus) {
        let toUpdate = library.books.filter { selectedIDs.contains($0.id) }
        Task {
            for book in toUpdate {
                var updated = book
                updated.readingStatus = status
                await library.update(updated)
            }
        }
        exitSelectionMode()
    }

    private func bulkSetSeries(_ series: String?) {
        let toUpdate = library.books.filter { selectedIDs.contains($0.id) }
        Task {
            for book in toUpdate {
                var updated = book
                updated.series = series
                if series == nil { updated.seriesVolume = nil }
                await library.update(updated)
            }
        }
        exitSelectionMode()
    }

    private func bulkDelete() {
        let toDelete = library.books.filter { selectedIDs.contains($0.id) }
        Task {
            for book in toDelete {
                await library.delete(book)
            }
        }
        exitSelectionMode()
    }
}

#Preview {
    BooksView()
        .environment(BookLibrary())
        .environment(AppState())
}
