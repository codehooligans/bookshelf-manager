import SwiftUI

struct BooksView: View {
    @Environment(BookLibrary.self) private var library
    @State private var searchText = ""
    @State private var searchField = SearchField.all
    @State private var sortOrder = SortOrder.title
    @State private var statusFilter: ReadingStatus? = nil
    @State private var showingAddSheet = false
    @State private var addBookQuery = ""
    @State private var addBookScope = SearchScope.all
    @FocusState private var searchFocused: Bool

    enum SortOrder: String, CaseIterable {
        case title     = "Title A–Z"
        case dateAdded = "Date Added"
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
        }

        return result
    }

    private var isFiltered: Bool { statusFilter != nil || sortOrder != .title }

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
                                NavigationLink(destination: BookDetailView(book: book)) {
                                    BookRowView(book: book)
                                }
                            }
                            .onDelete { indexSet in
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
            .navigationTitle("Books")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingAddSheet) {
                AddBookSheet(query: $addBookQuery, scope: $addBookScope)
                    .environment(library)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Picker("Sort By", selection: $sortOrder) {
                            ForEach(SortOrder.allCases, id: \.self) { order in
                                Text(order.rawValue).tag(order)
                            }
                        }
                        Picker("Filter", selection: $statusFilter) {
                            Text("All").tag(Optional<ReadingStatus>.none)
                            ForEach(ReadingStatus.allCases, id: \.self) { status in
                                Label(status.displayName, systemImage: status.icon)
                                    .tag(Optional(status))
                            }
                        }
                    } label: {
                        Image(systemName: isFiltered
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingAddSheet = true } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { searchFocused = false }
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
}

#Preview {
    BooksView()
        .environment(BookLibrary())
}
