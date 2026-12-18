import Foundation

/// The app used to be called "SteelSeries Have Fun". Sparkle installs updates in place, so an
/// updated copy keeps its old file name. On launch, rename such a copy to "Have Fun.app" in the
/// same folder. The running app is unaffected by the rename, and its bundle ID (which settings,
/// Input Monitoring and updates go by) doesn't change. Skipped if "Have Fun.app" already exists
/// there or the folder isn't writable.
enum BundleRename {
    static let oldNames: Set<String> = ["SteelSeries Have Fun.app", "Steel Series Have Fun.app"]

    static func renameIfNeeded(bundleURL: URL = Bundle.main.bundleURL, fileManager: FileManager = .default) {
        guard oldNames.contains(bundleURL.lastPathComponent) else { return }
        let target = bundleURL.deletingLastPathComponent().appendingPathComponent("Have Fun.app")
        guard !fileManager.fileExists(atPath: target.path) else { return }
        do {
            try fileManager.moveItem(at: bundleURL, to: target)
        } catch {
            NSLog("Have Fun: couldn't rename %@ to %@: %@", bundleURL.path, target.path, "\(error)")
        }
    }
}
