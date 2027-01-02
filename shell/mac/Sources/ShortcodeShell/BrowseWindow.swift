// Opening the Shortcode window, which is a program of its own.

import AppKit
import os

final class BrowseWindow {
    private var running: Process?

    func open(waiting: Bool) -> Bool {
        let environment = ProcessInfo.processInfo.environment
        let given = environment["SHORTCODE_BROWSE"] ?? ""
        if given.isEmpty, let app = Self.app(in: .main) {
            return Self.launch(app, configDir: environment["SHORTCODE_CONFIG_DIR"] ?? "", waiting: waiting)
        }
        if let running, running.isRunning {
            NSRunningApplication(processIdentifier: running.processIdentifier)?.activate()
            return true
        }
        let beside = Bundle.main.executableURL?.deletingLastPathComponent().appending(path: "shortcode-browse")
        let process = Process()
        process.executableURL = given.isEmpty ? beside : URL(filePath: given)
        guard (try? process.run()) != nil else { return false }
        running = process
        return true
    }

    /// The window is an app of its own inside this one, so that macOS shows it
    /// in the menu bar and the Dock.
    static func app(in bundle: Bundle) -> URL? {
        guard let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String else { return nil }
        let app = bundle.bundleURL.appending(path: "Contents/Helpers/\(name).app")
        return FileManager.default.fileExists(atPath: app.path) ? app : nil
    }

    /// Through LaunchServices, which starts the window or brings the open one
    /// to the front. Since macOS 14 a background app cannot count on
    /// `activate()` for that.
    static func launch(_ app: URL, configDir: String, waiting: Bool) -> Bool {
        let configuration = NSWorkspace.OpenConfiguration()
        // The window does not inherit our variables.
        if !configDir.isEmpty { configuration.environment = ["SHORTCODE_CONFIG_DIR": configDir] }
        let isOpen = OSAllocatedUnfairLock<Bool?>(initialState: nil)
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { app, _ in
            let opened = app != nil
            isOpen.withLock { $0 = opened }
        }
        if !waiting { return true }
        let deadline = Date(timeIntervalSinceNow: 5)
        while deadline.timeIntervalSinceNow > 0 {
            if let answer = isOpen.withLock({ $0 }) { return answer }
            pump(0.020)
        }
        return false
    }
}
