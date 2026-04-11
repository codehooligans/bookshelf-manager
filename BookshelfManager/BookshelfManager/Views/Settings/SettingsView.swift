import SwiftUI

struct SettingsView: View {
    @Environment(BookLibrary.self) private var library
    @State private var renamingSeriesName: String? = nil
    @State private var renameText = ""

    var body: some View {
        NavigationStack {
            Form {
                seriesSection

                Section("Storage") {
                    LabeledContent("Location", value: "iCloud Drive")
                }

                Section("Barcode Lookup") {
                    LabeledContent("API", value: "Open Library + Google Books")
                }
            }
            .navigationTitle("Settings")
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
    }

    // MARK: - Series section

    private var seriesSection: some View {
        Section {
            if library.allSeries.isEmpty {
                Text("No series yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(library.allSeries, id: \.self) { name in
                    let count = library.books.filter { $0.series == name }.count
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
                .onDelete { indexSet in
                    Task {
                        for index in indexSet {
                            await library.removeSeries(library.allSeries[index])
                        }
                    }
                }
            }
        } header: {
            Text("Series")
        } footer: {
            Text("Tap a series to rename it. Swipe to delete — this clears the series from all affected books.")
        }
    }
}

#Preview {
    SettingsView()
        .environment(BookLibrary())
}
