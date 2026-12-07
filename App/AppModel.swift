import AutoRedactCore
import SwiftUI
#if os(iOS)
import PhotosUI
#endif

/// A file handed to the share sheet.
struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// The state of the app: the loaded document and what will be redacted. Shared by macOS and iOS.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    enum Phase { case empty, processing, ready }

    var phase: Phase = .empty
    var pages: [PageImage] = []
    var findings: [Finding] = []
    var previewFinal = false
    var isImporting = false
    var isExporting = false
    var errorMessage: String?
    var sharedFile: SharedFile?

    private var documentName = "Scan"

    var hasDocument: Bool { phase == .ready }
    var activeCount: Int { findings.filter(\.enabled).count }

    private var exportFileName: String {
        "\(documentName)_\(NSLocalizedString("redacted", comment: "File name suffix")).pdf"
    }

    // MARK: Loading

    /// PDFs and images from a file picker, drag and drop or "Open With". Several files become one document.
    func load(files urls: [URL]) {
        guard let first = urls.first else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Copy while access is granted, so the work can continue in the background.
        let inputs: [DocumentInput] = urls.compactMap { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let copy = folder.appendingPathComponent(url.lastPathComponent)
            return (try? FileManager.default.copyItem(at: url, to: copy)) != nil ? .file(copy) : nil
        }
        start(inputs, name: first.deletingPathExtension().lastPathComponent)
    }

    private func start(_ inputs: [DocumentInput], name: String) {
        guard !inputs.isEmpty else {
            errorMessage = LoadError.unreadable.localizedDescription
            phase = pages.isEmpty ? .empty : .ready
            return
        }
        phase = .processing
        Task {
            do {
                let document = try await Task.detached(priority: .userInitiated) { try Pipeline.process(inputs: inputs) }.value
                pages = document.pages
                findings = document.findings
                documentName = name
                previewFinal = false
                phase = .ready
            } catch {
                errorMessage = error.localizedDescription
                phase = pages.isEmpty ? .empty : .ready
            }
        }
    }

    // MARK: Editing

    func close() {
        pages = []; findings = []; phase = .empty
    }

    func toggle(_ id: Finding.ID) {
        guard let i = findings.firstIndex(where: { $0.id == id }) else { return }
        if findings[i].category == .manual { findings.remove(at: i) } else { findings[i].enabled.toggle() }
    }

    func setAll(_ category: RedactionCategory, enabled: Bool) {
        for i in findings.indices where findings[i].category == category { findings[i].enabled = enabled }
    }

    func addManual(page: Int, rect: CGRect) {
        findings.append(Finding(pageIndex: page, rect: rect, category: .manual,
                                text: NSLocalizedString("Manual redaction", comment: "List label")))
    }

    // MARK: Export

    /// Writes the redacted PDF in the background and reports errors to the user.
    private func write(to url: URL, then completion: @escaping () -> Void) {
        guard !isExporting else { return }
        isExporting = true
        let document = RedactionDocument(pages: pages, findings: findings)
        Task {
            defer { isExporting = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Exporter.exportPDF(document, to: url)
                }.value
                completion()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    #if os(macOS)
    /// Asks where to save the redacted PDF and shows it in the Finder afterwards.
    func export() {
        guard hasDocument else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = exportFileName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        write(to: url) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
    #endif

    #if os(iOS)
    /// Writes the redacted PDF to a temporary file and opens the share sheet for it.
    func share() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = folder.appendingPathComponent(exportFileName)
        write(to: url) { self.sharedFile = SharedFile(url: url) }
    }

    /// Images picked from the photo library.
    func load(photos items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        phase = .processing
        Task {
            var inputs: [DocumentInput] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) { inputs.append(.imageData(data)) }
            }
            start(inputs, name: defaultName)
        }
    }

    /// Pages captured with the document camera.
    func load(scans images: [UIImage]) {
        guard !images.isEmpty else { return }
        start(images.compactMap { $0.jpegData(compressionQuality: 0.9) }.map(DocumentInput.imageData), name: defaultName)
    }

    private var defaultName: String { NSLocalizedString("Scan", comment: "Default document name") }
    #endif
}
