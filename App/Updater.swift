#if os(macOS)
import Sparkle
import SwiftUI

/// Updates of the Mac app with Sparkle, the usual updater for apps outside the App Store. Once a day at
/// launch it asks whether a newer version is online and, if so, offers to download and install it.
///
/// Only a build made by `scripts/package-release.sh` knows where to ask (`SUFeedURL` in Info.plist). A
/// build from source has no address, so it has no updater and never replaces itself with a release.
final class Updater {
    fileprivate let controller: SPUStandardUpdaterController

    /// Starts the updater, or returns nil in a build without an update address. The checks themselves
    /// are scheduled by Sparkle.
    init?() {
        guard let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String, !feed.isEmpty else { return nil }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }
}

/// The "Check for Updates…" menu item. It is disabled while a check is already running.
struct CheckForUpdatesButton: View {
    @ObservedObject private var state: UpdaterState
    private let updater: SPUUpdater

    init(updater: Updater) {
        self.updater = updater.controller.updater
        state = UpdaterState(updater: self.updater)
    }

    var body: some View {
        Button("Check for Updates…", action: updater.checkForUpdates).disabled(!state.canCheckForUpdates)
    }
}

private final class UpdaterState: ObservableObject {
    @Published var canCheckForUpdates = false

    init(updater: SPUUpdater) {
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheckForUpdates)
    }
}
#endif
