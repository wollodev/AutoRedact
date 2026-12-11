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

extension Bundle {
    /// The app's name, for the texts that mention it. It is set in one place, as the display name in
    /// the Xcode project, so the translations do not repeat it.
    static let appName = main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Caviardo"
}

@main
struct CaviardoApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    /// Nil in a build from source, which does not update itself. See `Updater`.
    private let updater = Updater()
    #endif
    @State private var model = AppModel.shared

    var body: some Scene {
        #if os(macOS)
        Window(Bundle.appName, id: "main") {
            content.frame(minWidth: 900, minHeight: 620)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                if let updater { CheckForUpdatesButton(updater: updater) }
            }
            CommandGroup(replacing: .newItem) {
                Button("New") { model.close() }.keyboardShortcut("n").disabled(!model.hasDocument)
                Button("Open…") { model.isImporting = true }.keyboardShortcut("o")
                Button("Export Redacted PDF…") { model.export() }
                    .keyboardShortcut("e")
                    .disabled(!model.hasDocument)
            }
            SidebarCommands()
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.isShowingSettings = true }.keyboardShortcut(",")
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
