import CaviardoCore
import SwiftUI
#if os(iOS)
import PhotosUI
#endif

/// The root view: start screen, progress or editor, plus everything that is the same on all platforms.
struct ContentView: View {
    @Bindable var model: AppModel
    #if os(iOS)
    @State private var photoItems: [PhotosPickerItem] = []
    #endif

    var body: some View {
        container
            .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { model.add(files: urls) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !urls.isEmpty else { return false }
                model.add(files: urls)
                return true
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $model.isScanning) {
                DocumentScanner { model.add(scans: $0) }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $model.isPickingPhotos, selection: $photoItems, maxSelectionCount: 30,
                          selectionBehavior: .ordered, matching: .images)
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                model.add(photos: items)
                photoItems = []
            }
            #endif
            .sheet(isPresented: $model.isShowingSettings) {
                #if os(macOS)
                SettingsView(model: model)
                #else
                NavigationStack { SettingsView(model: model) }
                #endif
            }
            .alert("Error", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
                Button("OK") {}
            } message: {
                Text(model.errorMessage ?? "")
            }
    }

    @ViewBuilder
    private var container: some View {
        #if os(iOS)
        NavigationStack {
            phaseView
                .navigationTitle(Bundle.appName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if model.phase != .ready {
                        ToolbarItem(placement: .topBarTrailing) { settingsButton }
                    }
                }
        }
        #else
        phaseView
            .toolbar {
                // With a document open, the editor places the gear among its own toolbar items.
                if model.phase != .ready {
                    ToolbarItem { settingsButton }
                }
            }
        #endif
    }

    /// The gear in the toolbar, on every screen: choose the detection method, whether text stays
    /// selectable in the exported PDF and, on iOS, whether photos are cropped.
    private var settingsButton: some View {
        #if os(iOS)
        Button("Settings", systemImage: "gearshape") { model.isShowingSettings = true }
        #else
        Button("Settings", systemImage: "gearshape") { model.isShowingSettings = true }
            .help("Choose which model finds personal data and whether text stays selectable")
        #endif
    }

    @ViewBuilder
    private var phaseView: some View {
        switch model.phase {
        case .empty: StartView(model: model)
        case .processing: AnalysisProgressView(progress: model.progress)
        case .ready: EditorView(model: model)
        }
    }
}
