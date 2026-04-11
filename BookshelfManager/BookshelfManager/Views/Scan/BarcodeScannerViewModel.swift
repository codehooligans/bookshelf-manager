@preconcurrency import AVFoundation
import Combine
import SwiftUI

@MainActor
final class BarcodeScannerViewModel: NSObject, ObservableObject {
    enum ScanState {
        case idle
        case permissionDenied
        case scanning
        case found(Book)
        case alreadyInCollection(Book)
        case added(Book)
        case notFound(String)
        case error(String)
    }

    @Published var state: ScanState = .idle

    nonisolated let session = AVCaptureSession()
    nonisolated private let metadataOutput = AVCaptureMetadataOutput()
    nonisolated private let sessionQueue = DispatchQueue(label: "com.paulmenard.bookshelfmanager.camera")

    private var autoResetTask: Task<Void, Never>?
    var library: BookLibrary?

    func startSession() {
        let s = session
        let output = metadataOutput
        let queue = sessionQueue
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !s.inputs.isEmpty {
                output.setMetadataObjectsDelegate(self, queue: queue)
                if !s.isRunning { s.startRunning() }
                return
            }
            Task { @MainActor in self.checkPermission() }
        }
    }

    func stopSession() {
        autoResetTask?.cancel()
        let s = session
        let output = metadataOutput
        sessionQueue.async {
            output.setMetadataObjectsDelegate(nil, queue: .main)
            s.stopRunning()
        }
    }

    func resetScan() {
        autoResetTask?.cancel()
        state = .idle
        let output = metadataOutput
        let queue = sessionQueue
        sessionQueue.async {
            output.setMetadataObjectsDelegate(self, queue: queue)
        }
    }

    func addBookToCollection(_ book: Book) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        state = .added(book)
        Task {
            await library?.add(book)
        }
        scheduleAutoReset(after: 1.5)
    }

    // MARK: - Private

    private func checkPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if granted {
                        self.configureSession()
                    } else {
                        self.state = .permissionDenied
                    }
                }
            }
        default:
            state = .permissionDenied
        }
    }

    private func configureSession() {
        let s = session
        let output = metadataOutput
        let queue = sessionQueue

        sessionQueue.async { [weak self] in
            guard let self else { return }

            s.beginConfiguration()

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                s.commitConfiguration()
                Task { @MainActor [weak self] in self?.state = .error("No camera found") }
                return
            }

            guard let input = try? AVCaptureDeviceInput(device: device) else {
                s.commitConfiguration()
                Task { @MainActor [weak self] in self?.state = .error("Could not create camera input") }
                return
            }

            guard s.canAddInput(input) else {
                s.commitConfiguration()
                Task { @MainActor [weak self] in self?.state = .error("Cannot add camera input") }
                return
            }

            s.addInput(input)

            guard s.canAddOutput(output) else {
                s.commitConfiguration()
                return
            }

            s.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: queue)
            output.metadataObjectTypes = [.ean13, .ean8, .upce]

            s.commitConfiguration()
            s.startRunning()
        }
    }

    private func handleBarcode(_ isbn: String) {
        let output = metadataOutput
        sessionQueue.async { output.setMetadataObjectsDelegate(nil, queue: .main) }
        state = .scanning

        Task {
            await lookup(isbn: isbn)
        }
    }

    private func lookup(isbn: String) async {
        do {
            let book = try await BookLookupService.lookup(isbn: isbn)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if library?.contains(isbn: isbn) == true {
                state = .alreadyInCollection(book)
            } else {
                state = .found(book)
            }
        } catch BookLookupError.notFound {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            state = .notFound(isbn)
            scheduleAutoReset(after: 2.0)
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            state = .error(error.localizedDescription)
        }
    }

    private func scheduleAutoReset(after seconds: Double) {
        autoResetTask?.cancel()
        autoResetTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            resetScan()
        }
    }
}

// MARK: - AVCaptureMetadataOutputObjectsDelegate

extension BarcodeScannerViewModel: AVCaptureMetadataOutputObjectsDelegate {
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let isbn = object.stringValue else { return }

        Task { @MainActor in
            self.handleBarcode(isbn)
        }
    }
}
