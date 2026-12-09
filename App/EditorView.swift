import AutoRedactCore
import SwiftUI
#if os(iOS)
import VisionKit
#endif

/// Shown while a document is loaded: the pages with their markers, the list of findings and the export.
///
/// The Mac follows the layout of document apps such as Preview: a sidebar with the findings, the
/// document's name as the window title, and the main action at the trailing end of the toolbar.
/// The iPhone shows the findings in a sheet and keeps secondary actions in a More menu.
struct EditorView: View {
    @Bindable var model: AppModel
    #if os(macOS)
    /// Whether the sidebar with the findings is shown. Remembered between launches.
    @AppStorage("showsFindingsSidebar") private var showsSidebar = true
    @State private var columns = NavigationSplitViewVisibility.all
    #endif
    #if os(iOS)
    @State private var showFindings = false
    @State private var drawMode = false
    #endif

    /// "3 pages · 19 redactions", shown under the document's name.
    private var summary: Text {
        Text("^[\(model.pages.count) page](inflect: true) · ^[\(model.activeCount) redaction](inflect: true)")
    }

    var body: some View {
        #if os(macOS)
        NavigationSplitView(columnVisibility: $columns) {
            FindingsList(model: model)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Text("Click a marker to toggle it. Click any text to redact it, or drag on the page to add your own.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.bar)
                }
                .navigationSplitViewColumnWidth(min: 230, ideal: 270, max: 360)
        } detail: {
            PagesView(model: model, drawEnabled: true)
        }
        .navigationTitle(model.documentName)
        .navigationSubtitle(summary)
        .onAppear { columns = showsSidebar ? .all : .detailOnly }
        .onChange(of: columns) { _, visibility in showsSidebar = visibility != .detailOnly }
        .toolbar {
            // Secondary actions first, the main action last, as in Apple's document apps.
            ToolbarItemGroup {
                Button("Add Pages", systemImage: "plus") { model.isImporting = true }
                    .help("Adds more files as further pages of this document")
                Toggle("Preview", systemImage: "eye", isOn: $model.previewFinal)
                    .help("Shows the result exactly as it will be exported")
                Button("Detection", systemImage: "gearshape") { model.isShowingSettings = true }
                    .help("Choose which model finds personal data: Apple Intelligence or AutoRedact AI")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Export", systemImage: "square.and.arrow.up") { model.export() }
                    .help("Saves the redacted PDF")
            }
        }
        #else
        PagesView(model: model, drawEnabled: drawMode)
            .safeAreaInset(edge: .bottom) {
                Text(drawMode ? "Drag on the page to add a redaction." : "\(model.activeCount) areas will be redacted. Tap a marker to toggle it, tap any text to redact it.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            .navigationTitle(model.documentName)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) { model.close() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Secondary actions live in a More menu, so the bar keeps one clear main action.
                    Menu("More", systemImage: "ellipsis") {
                        Section("Add Pages") {
                            if VNDocumentCameraViewController.isSupported {
                                Button("Scan Document", systemImage: "camera") { model.isScanning = true }
                            }
                            Button("Choose Photos", systemImage: "photo.on.rectangle") { model.isPickingPhotos = true }
                            Button("Choose Files", systemImage: "folder") { model.isImporting = true }
                        }
                        Button("Settings…", systemImage: "gearshape") { model.isShowingSettings = true }
                    }
                    if model.isExporting {
                        ProgressView()
                    } else {
                        Button("Share", systemImage: "square.and.arrow.up") { model.share() }
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    // Words instead of symbols: a list, a dashed box and an eye alone do not say what they do.
                    Button("Findings") { showFindings = true }
                    Spacer()
                    Toggle("Draw", isOn: $drawMode)
                    Spacer()
                    Toggle("Preview", isOn: $model.previewFinal)
                }
            }
            .sheet(isPresented: $showFindings) {
                NavigationStack {
                    FindingsList(model: model)
                        .navigationTitle("Findings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { showFindings = false } }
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
