import AppKit
import Testing

@testable import ShortcodeShell

@Test func `the window is the app inside the bundle, when there is one`() throws {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appending(path: "shortcode-\(UUID())")
    defer { try? files.removeItem(at: folder) }
    let app = folder.appending(path: "Try.app")
    try files.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
    try (["CFBundleName": "Try"] as NSDictionary).write(to: app.appending(path: "Contents/Info.plist"))
    let bundle = try #require(Bundle(url: app))
    #expect(BrowseWindow.app(in: bundle) == nil)

    let window = app.appending(path: "Contents/Helpers/Try.app")
    try files.createDirectory(at: window, withIntermediateDirectories: true)
    #expect(BrowseWindow.app(in: bundle)?.path.hasSuffix("/Try.app/Contents/Helpers/Try.app") == true)
    #expect(BrowseWindow.app(in: .main) == nil)
}

@Test func `an app that cannot be opened is reported, without waiting out the clock`() {
    let missing = URL(filePath: "/nonexistent/Shortcode.app")
    let took = SuspendingClock().measure {
        #expect(!BrowseWindow.launch(missing, configDir: "/tmp", waiting: true))
    }
    #expect(took < .seconds(4))
    #expect(BrowseWindow.launch(missing, configDir: "", waiting: false))
}
