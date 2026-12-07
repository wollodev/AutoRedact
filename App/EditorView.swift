import AutoRedactCore
import SwiftUI
#if os(iOS)
import VisionKit
#endif

/// Shown while a document is loaded: the pages with their markers, the list of findings and the export.
/// macOS uses a sidebar and the window toolbar, iOS a bottom bar and a sheet.
struct EditorView: View {
    @Bindable var model: AppModel
    #if os(macOS)
    /// Whether the list of findings is shown next to the pages. Remembered between launches.
    @AppStorage(EditorView.sidebarKey) private var showsSidebar = true
    static let sidebarKey = "showsFindingsSidebar"
    #endif
    #if os(iOS)
    @State private var showFindings = false
    @State private var drawMode = false
    #endif

    var body: some View {
        #if os(macOS)
        HSplitView {
            if showsSidebar {
                VStack(alignment: .leading, spacing: 0) {
                    FindingsList(model: model)
                    Divider()
                    Text("\(model.activeCount) areas will be redacted.\nClick a marker to toggle it, drag on the page to add your own.")
                        .font(.caption).foregroundStyle(.secondary).padding(10)
                }
                .frame(minWidth: 230, idealWidth: 270, maxWidth: 360)
            }
            PagesView(model: model, drawEnabled: true)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Sidebar", systemImage: "sidebar.left") { showsSidebar.toggle() }
                    .help("Show or hide the list of findings")
            }
            ToolbarItemGroup {
                Button("Add Pages", systemImage: "plus") { model.isImporting = true }
                    .help("Adds more files as further pages of this document")
                Toggle("Preview", systemImage: "eye", isOn: $model.previewFinal)
                    .help("Shows the result exactly as it will be exported")
                Button("Export", systemImage: "square.and.arrow.up") { model.export() }
            }
        }
        #else
        PagesView(model: model, drawEnabled: drawMode)
            .safeAreaInset(edge: .bottom) {
                Text(drawMode ? "Drag on the page to add a redaction." : "\(model.activeCount) areas will be redacted. Tap a marker to toggle it.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { model.close() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu("Add Pages", systemImage: "plus") {
                        if VNDocumentCameraViewController.isSupported {
                            Button("Scan Document", systemImage: "camera") { model.isScanning = true }
                        }
                        Button("Choose Photos", systemImage: "photo.on.rectangle") { model.isPickingPhotos = true }
                        Button("Choose Files", systemImage: "folder") { model.isImporting = true }
                    }
                    if model.isExporting {
                        ProgressView()
                    } else {
                        Button("Share", systemImage: "square.and.arrow.up") { model.share() }
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Findings", systemImage: "list.bullet") { showFindings = true }
                    Spacer()
                    Toggle("Draw", systemImage: "rectangle.dashed", isOn: $drawMode)
                    Spacer()
                    Toggle("Preview", systemImage: "eye", isOn: $model.previewFinal)
                }
            }
            .sheet(isPresented: $showFindings) {
                NavigationStack {
                    FindingsList(model: model)
                        .navigationTitle("Findings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { showFindings = false } }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $model.sharedFile) { ShareSheet(url: $0.url) }
        #endif
    }
}

/// Everything that was found, grouped by category, with a switch for each entry.
struct FindingsList: View {
    @Bindable var model: AppModel

    var body: some View {
        List {
            ForEach(RedactionCategory.allCases, id: \.self) { category in
                let items = model.findings.filter { $0.category == category }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { finding in
                            Toggle(isOn: Binding(get: { finding.enabled }, set: { _ in model.toggle(finding.id) })) {
                                HStack {
                                    Text(finding.text).lineLimit(1)
                                    Spacer()
                                    if model.pages.count > 1 {
                                        Text("p. \(finding.pageIndex + 1)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Circle().fill(category.color).frame(width: 8, height: 8)
                            Text(verbatim: "\(category.title) (\(items.count))")
                            Spacer()
                            if category != .manual {
                                let allOn = items.allSatisfy(\.enabled)
                                Button(LocalizedStringKey(allOn ? "None" : "All")) { model.setAll(category, enabled: !allOn) }
                                    .buttonStyle(.borderless).font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }
}
