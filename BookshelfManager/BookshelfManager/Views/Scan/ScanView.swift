import SwiftUI
import AVFoundation

struct ScanView: View {
    @Environment(BookLibrary.self) private var library
    @StateObject private var scanner = BarcodeScannerViewModel()
    @AppStorage("scanDefaultStatus") private var addStatus: ReadingStatus = .unread
    @State private var showingAddSheet = false
    @State private var notFoundISBN = ""
    @State private var addBookScope = SearchScope.all
    @State private var addSeries: String? = nil

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    // Camera viewfinder — within the app frame, edge-to-edge
                    ZStack {
                        CameraPreviewView(session: scanner.session)
                            .frame(height: geometry.size.height * 0.42)
                            .clipped()

                        scannerReticle
                    }
                    .frame(height: geometry.size.height * 0.42)

                    Divider()

                    // Results panel
                    scanResultsPanel
                        .frame(maxWidth: .infinity)
                        .frame(height: geometry.size.height * 0.58)
                }
            }
            .navigationTitle("Scan")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                scanner.library = library
                scanner.startSession()
            }
            .onDisappear { scanner.stopSession() }
            .sheet(isPresented: $showingAddSheet) {
                AddBookSheet(query: $notFoundISBN, scope: $addBookScope)
                    .environment(library)
            }
        }
    }

    private var scannerReticle: some View {
        RoundedRectangle(cornerRadius: 8)
            .strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
            .frame(width: 220, height: 90)
    }

    private var scanResultsPanel: some View {
        Group {
            switch scanner.state {
            case .idle:
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "barcode")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Point the camera at a book barcode")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }

            case .permissionDenied:
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "camera.slash")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("Camera access is required to scan barcodes.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding()

            case .scanning:
                VStack {
                    Spacer()
                    ProgressView("Looking up book…")
                    Spacer()
                }

            case .found(let book):
                BookScanResultView(book: book, addStatus: $addStatus, addSeries: $addSeries, onAdd: {
                    var bookToAdd = book
                    bookToAdd.readingStatus = addStatus
                    if let series = addSeries { bookToAdd.series = series }
                    scanner.addBookToCollection(bookToAdd)
                }, onDismiss: {
                    scanner.resetScan()
                })

            case .added(let book):
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.green)
                    Text("Added!")
                        .font(.title2.bold())
                    Text(book.title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(book.primaryAuthor)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

            case .alreadyInCollection(let book):
                BookScanResultView(book: book, alreadyOwned: true, addStatus: $addStatus, addSeries: $addSeries, onAdd: nil, onDismiss: {
                    scanner.resetScan()
                })

            case .notFound(let isbn):
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 44))
                        .foregroundStyle(.orange)
                    Text("No book found")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(isbn)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Button("Add Manually") {
                        notFoundISBN = isbn
                        showingAddSheet = true
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }

            case .error(let message):
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 44))
                        .foregroundStyle(.orange)
                    Text(message)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try Again") { scanner.resetScan() }
                        .buttonStyle(.bordered)
                    Spacer()
                }
            }
        }
        .padding(.horizontal)
    }
}

#Preview {
    ScanView()
}
