import SwiftUI

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Files dropped on the Dock icon or opened via "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        AppModel.shared.open(files: urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif

@main
struct AutoRedactApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    #endif
    @State private var model = AppModel.shared
    #if os(macOS)
    @AppStorage(EditorView.sidebarKey) private var showsSidebar = true
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("AutoRedact", id: "main") {
            content.frame(minWidth: 900, minHeight: 620)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New") { model.close() }.keyboardShortcut("n").disabled(!model.hasDocument)
                Button("Open …") { model.isImporting = true }.keyboardShortcut("o")
                Button("Export Redacted PDF …") { model.export() }
                    .keyboardShortcut("e")
                    .disabled(!model.hasDocument)
            }
            CommandGroup(replacing: .sidebar) {
                Button(showsSidebar ? "Hide Sidebar" : "Show Sidebar") { showsSidebar.toggle() }
                    .keyboardShortcut("s", modifiers: [.control, .command])
                    .disabled(!model.hasDocument)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Detection …") { model.isShowingSettings = true }.keyboardShortcut(",")
            }
        }
        #else
        WindowGroup {
            content.onOpenURL { model.open(files: [$0]) }
        }
        #endif
    }

    private var content: some View {
        ContentView(model: model)
            #if DEBUG
            // For automated screenshots: launch with `-openFile <path>`, optionally `-addFile <path>`.
            .task {
                guard let path = UserDefaults.standard.string(forKey: "openFile") else { return }
                model.open(files: [URL(fileURLWithPath: path)])
                guard let second = UserDefaults.standard.string(forKey: "addFile") else { return }
                while !model.hasDocument { try? await Task.sleep(for: .milliseconds(200)) }
                model.add(files: [URL(fileURLWithPath: second)])
            }
            #endif
    }
}
