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
    var isScanning = false
    var isPickingPhotos = false
    var isExporting = false
    var errorMessage: String?
    var sharedFile: SharedFile?
    var isShowingSettings = false
    /// How far the running analysis has come.
    var progress: PipelineProgress?

    /// The words of every page, so that any of them can be redacted with a click.
    private(set) var words: [[TextWord]] = []

    /// Which model supports the rules. The choice is remembered and applied to the open document at once.
    var detectionMethod: DetectionMethod = AppModel.storedDetectionMethod {
        didSet {
            guard detectionMethod != oldValue else { return }
            UserDefaults.standard.set(detectionMethod.rawValue, forKey: AppModel.detectionMethodKey)
            analyzeAgain()
        }
    }

    /// Whether the user has been asked which model to use. That happens once, in a dialog on the
    /// start screen the first time the app is opened.
    var hasChosenDetectionMethod: Bool = UserDefaults.standard.bool(forKey: AppModel.hasChosenDetectionMethodKey) {
        didSet { UserDefaults.standard.set(hasChosenDetectionMethod, forKey: AppModel.hasChosenDetectionMethodKey) }
    }

    /// Whether to ask now: not asked before, and there really are two models to choose from.
    var shouldAskForDetectionMethod: Bool {
        !hasChosenDetectionMethod && DetectionMethod.allCases.allSatisfy(\.isAvailable)
    }

    /// Whether a photo of a page is cropped to the page and straightened when it is added, as the
    /// document camera does with its own pictures. Used on iOS, where the photos come from. Switching
    /// it changes nothing about the pages that are already open.
    var cropsPhotos: Bool = UserDefaults.standard.object(forKey: AppModel.cropsPhotosKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(cropsPhotos, forKey: AppModel.cropsPhotosKey) }
    }

    /// Whether the text of a PDF that has text can still be selected, copied and searched in the
    /// exported PDF, as far as it is not redacted. Scans and photos are exported as pictures either way.
    var keepsText: Bool = UserDefaults.standard.object(forKey: AppModel.keepsTextKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(keepsText, forKey: AppModel.keepsTextKey) }
    }

    private static let keepsTextKey = "keepsText"
    private static let cropsPhotosKey = "cropsPhotos"
    private static let hasChosenDetectionMethodKey = "hasChosenDetectionMethod"
    private static let detectionMethodKey = "nameDetection" // the name it had when only names were covered
    /// The model chosen last time. Without a choice, or if that model is gone: the more thorough
    /// one where the device has it.
    private static var storedDetectionMethod: DetectionMethod {
        let stored = UserDefaults.standard.string(forKey: detectionMethodKey).flatMap(DetectionMethod.init(rawValue:))
        return DetectionMethod.usable(preferring: stored ?? .systemModel) ?? .standard
    }

    /// The name of the open document, shown as the title of the window or navigation bar.
    private(set) var documentName = "Scan"
    /// The files and images of the open document, kept to analyze it again.
    private var inputs: [DocumentInput] = []
    /// The folders with the temporary copies of the opened files.
    private var folders: [URL] = []

    var hasDocument: Bool { phase == .ready }
    var activeCount: Int { findings.filter(\.enabled).count }

    private var exportFileName: String {
        "\(documentName)_\(NSLocalizedString("redacted", comment: "File name suffix")).pdf"
    }

    // MARK: Loading

    /// Opens files as a new document, replacing the current one. Used for "Open With".
    func open(files urls: [URL]) {
        load(files: urls, append: false)
    }

    /// Adds files from a picker or drag and drop. While a document is open they are appended as further
    /// pages, so several files, photos and scans end up in one PDF.
    func add(files urls: [URL]) {
        load(files: urls, append: hasDocument)
    }

    private func load(files urls: [URL], append: Bool) {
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
        folders.append(folder)
        start(inputs, name: first.deletingPathExtension().lastPathComponent, append: append, folder: folder, mayBePhotos: true)
    }

    /// - Parameter mayBePhotos: Whether there may be photos of pages among the inputs, to be cropped
    ///   first (see `cropsPhotos`). Not the pages from the document camera, which crops them itself.
    private func start(_ newInputs: [DocumentInput], name: String, append: Bool, folder: URL? = nil, mayBePhotos: Bool = false) {
        guard !newInputs.isEmpty else {
            errorMessage = LoadError.unreadable.localizedDescription
            phase = pages.isEmpty ? .empty : .ready
            return
        }
        #if os(iOS)
        if mayBePhotos, cropsPhotos {
            phase = .processing
            progress = nil
            Task {
                // The cropped pictures take the place of the photos, also when the document is analyzed again.
                let cropped = await Task.detached(priority: .userInitiated) {
                    newInputs.map { input in autoreleasepool { DocumentCropper.cropped(input) } }
                }.value
                start(cropped, name: name, append: append, folder: folder)
            }
            return
        }
        #endif
        analyze(newInputs) { [self] document in
            if append {
                // Findings of the new pages point behind the pages that are already there.
                let offset = pages.count
                findings += document.findings.map { finding in
                    var finding = finding
                    finding.pageIndex += offset
                    return finding
                }
                pages += document.pages
                words += document.words
                inputs += newInputs
            } else {
                pages = document.pages
                words = document.words
                findings = document.findings
                inputs = newInputs
                documentName = name
                previewFinal = false
                // The copies of the document this one replaces are no longer needed.
                removeFolders(except: folder)
            }
        }
    }

    /// Analyzes the open document again, for example after the detection method was changed.
    /// Redactions the user drew by hand or picked word by word are kept.
    private func analyzeAgain() {
        guard hasDocument, !inputs.isEmpty else { return }
        let drawnByHand = findings.filter { $0.category == .manual }
        analyze(inputs) { [self] document in
            pages = document.pages
            words = document.words
            findings = document.findings + drawnByHand
        }
    }

    private func analyze(_ inputs: [DocumentInput], then use: @escaping (RedactionDocument) -> Void) {
        phase = .processing
        progress = nil
        let method = detectionMethod
        Task {
            do {
                let document = try await Task.detached(priority: .userInitiated) {
                    try await Pipeline.process(inputs: inputs, method: method) { progress in
                        // The updates hop to the main actor one by one and may overtake each other.
                        Task { @MainActor in
                            if progress.fraction >= (AppModel.shared.progress?.fraction ?? 0) { AppModel.shared.progress = progress }
                        }
                    }
                }.value
                use(document)
                phase = .ready
            } catch {
                errorMessage = error.localizedDescription
                phase = pages.isEmpty ? .empty : .ready
            }
        }
    }

    /// Deletes the temporary copies of files that belong to no open document any more. The pages of
    /// the open document are drawn from their copies, so those stay until it is closed or replaced.
    private func removeFolders(except kept: URL?) {
        for folder in folders where folder != kept { try? FileManager.default.removeItem(at: folder) }
        folders = kept.map { [$0] } ?? []
    }

    // MARK: Editing

    func close() {
        pages = []; words = []; findings = []; inputs = []; phase = .empty
        removeFolders(except: nil)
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

    /// Redacts one word that the user picked on the page. Like a redaction drawn by hand, it goes
    /// away again with a click on it.
    func redact(_ word: TextWord, onPage page: Int) {
        findings.append(Finding(pageIndex: page, word: word))
    }

    // MARK: Export

    /// Writes the redacted PDF in the background and reports errors to the user.
    private func write(to url: URL, then completion: @escaping () -> Void) {
        guard !isExporting else { return }
        isExporting = true
        let document = RedactionDocument(pages: pages, findings: findings)
        let keepsText = keepsText
        Task {
            defer { isExporting = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Exporter.exportPDF(document, to: url, keepsText: keepsText)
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
    func add(photos items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        let append = hasDocument
        phase = .processing
        Task {
            var inputs: [DocumentInput] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) { inputs.append(.imageData(data)) }
            }
            start(inputs, name: defaultName, append: append, mayBePhotos: true)
        }
    }

    /// Pages captured with the document camera.
    func add(scans images: [UIImage]) {
        guard !images.isEmpty else { return }
        start(images.compactMap { $0.jpegData(compressionQuality: 0.9) }.map(DocumentInput.imageData),
              name: defaultName, append: hasDocument)
    }

    private var defaultName: String { NSLocalizedString("Scan", comment: "Default document name") }
    #endif
}
