import SwiftUI

struct SearchView: View {
    @State private var query = ""
    @State private var scope = SearchScope.all

    enum SearchScope: String, CaseIterable {
        case all = "All"
        case title = "Title"
        case author = "Author"
        case series = "Series"
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Text("Enter a search term above")
                        .foregroundStyle(.secondary)
                } else {
                    Text("No results for \"\(query)\"")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Books, authors, series…")
            .searchScopes($scope) {
                ForEach(SearchScope.allCases, id: \.self) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
        }
    }
}

#Preview {
    SearchView()
}
