import AutoRedactCore
import SwiftUI

/// The root view: start screen, progress or editor, plus everything that is the same on all platforms.
struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        container
            .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { model.load(files: urls) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !urls.isEmpty else { return false }
                model.load(files: urls)
                return true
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
                .navigationTitle("AutoRedact")
                .navigationBarTitleDisplayMode(.inline)
        }
        #else
        phaseView
        #endif
    }

    @ViewBuilder
    private var phaseView: some View {
        switch model.phase {
        case .empty: StartView(model: model)
        case .processing: ProgressView("Analyzing …").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready: EditorView(model: model)
        }
    }
}
