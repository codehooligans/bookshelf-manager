import SwiftUI

struct SettingsView: View {
    @Environment(BookLibrary.self) private var library

    var body: some View {
        NavigationStack {
            Form {
                // Series — summary row navigates to full management view
                Section("Series") {
                    NavigationLink(destination: SeriesManagementView().environment(library)) {
                        HStack {
                            Text("Manage Series")
                            Spacer()
                            let seriesCount = library.allSeries.count
                            let bookCount = library.books.filter { $0.series != nil }.count
                            Text(seriesCount == 0
                                 ? "None"
                                 : "\(seriesCount) series · \(bookCount) book\(bookCount == 1 ? "" : "s")")
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                        }
                    }
                }

                Section("Storage") {
                    LabeledContent("Location", value: "iCloud Drive")
                }

                Section("Barcode Lookup") {
                    LabeledContent("API", value: "Open Library + Google Books")
                }
            }
            .navigationTitle("Settings")
        }
    }
}

#Preview {
    SettingsView()
        .environment(BookLibrary())
}
