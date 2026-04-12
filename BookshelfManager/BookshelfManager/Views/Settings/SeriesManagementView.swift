import SwiftUI

struct SeriesManagementView: View {
    @Environment(BookLibrary.self) private var library
    @State private var searchText = ""
    @State private var renamingSeriesName: String? = nil
    @State private var renameText = ""

    // Bulk selection
    @State private var isSelecting = false
    @State private var selectedSeries = Set<String>()
    @State private var showingBulkDeleteConfirm = false

    // Add new series
    @State private var showingAddAlert = false
    @State private var newSeriesName = ""

    private var filteredSeries: [String] {
        guard !searchText.isEmpty else { return library.allSeries }
        return library.allSeries.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    private var allFilteredSelected: Bool {
        !filteredSeries.isEmpty && filteredSeries.allSatisfy { selectedSeries.contains($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search series…", text: $searchText)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            if library.allSeries.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "No Series Yet",
                    systemImage: "books.vertical",
                    description: Text("Tap + to create one, or assign a series to a book.")
                )
                Spacer()
            } else if filteredSeries.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "No Results",
                    systemImage: "magnifyingglass",
                    description: Text("No series matching \"\(searchText)\".")
                )
                Spacer()
            } else {
                List {
                    ForEach(filteredSeries, id: \.self) { name in
                        let count = library.books.filter { $0.series == name }.count
                        if isSelecting {
                            Button {
                                if selectedSeries.contains(name) {
                                    selectedSeries.remove(name)
                                } else {
                                    selectedSeries.insert(name)
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selectedSeries.contains(name)
                                          ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selectedSeries.contains(name) ? .blue : .secondary)
                                        .font(.title3)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name)
                                            .foregroundStyle(.primary)
                                        Text("\(count) book\(count == 1 ? "" : "s")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                renameText = name
                                renamingSeriesName = name
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name)
                                            .foregroundStyle(.primary)
                                        Text("\(count) book\(count == 1 ? "" : "s")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                    .onDelete { indexSet in
                        guard !isSelecting else { return }
                        Task {
                            for index in indexSet {
                                await library.removeSeries(filteredSeries[index])
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .navigationTitle(isSelecting
            ? (selectedSeries.isEmpty ? "Select Series" : "\(selectedSeries.count) Selected")
            : "Series")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if isSelecting && !selectedSeries.isEmpty {
                HStack {
                    Button(role: .destructive) {
                        showingBulkDeleteConfirm = true
                    } label: {
                        Label("Delete Selected", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
                .background(.regularMaterial)
            }
        }
        .toolbar {
            if isSelecting {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(allFilteredSelected ? "None" : "All") {
                        if allFilteredSelected {
                            selectedSeries.removeAll()
                        } else {
                            selectedSeries.formUnion(filteredSeries)
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { exitSelectionMode() }
                }
            } else {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Select") { isSelecting = true }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showingAddAlert = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \(selectedSeries.count) series?",
            isPresented: $showingBulkDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { bulkDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will clear the series from all affected books.")
        }
        .alert("New Series", isPresented: $showingAddAlert) {
            TextField("Series name", text: $newSeriesName)
            Button("Add") {
                let name = newSeriesName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty {
                    Task { await library.addSeries(name) }
                }
                newSeriesName = ""
            }
            Button("Cancel", role: .cancel) { newSeriesName = "" }
        }
        .alert("Rename Series", isPresented: Binding(
            get: { renamingSeriesName != nil },
            set: { if !$0 { renamingSeriesName = nil } }
        )) {
            TextField("Series name", text: $renameText)
            Button("Save") {
                if let old = renamingSeriesName {
                    Task { await library.renameSeries(from: old, to: renameText) }
                }
                renamingSeriesName = nil
            }
            Button("Cancel", role: .cancel) { renamingSeriesName = nil }
        } message: {
            Text("This will update all books in the series.")
        }
    }

    private func exitSelectionMode() {
        isSelecting = false
        selectedSeries.removeAll()
    }

    private func bulkDelete() {
        let toDelete = selectedSeries
        Task {
            for name in toDelete {
                await library.removeSeries(name)
            }
        }
        exitSelectionMode()
    }
}

#Preview {
    NavigationStack {
        SeriesManagementView()
            .environment(BookLibrary())
    }
}
