// On clipboards of their own, never the user's.

import AppKit
import Testing
import UniformTypeIdentifiers

@testable import ShortcodeShell

private final class PrivateBoard {
    let board = NSPasteboard.withUniqueName()

    isolated deinit { board.releaseGlobally() }

    var text: String? { board.string(forType: .string) }

    func copy(_ text: String) {
        board.clearContents()
        board.setString(text, forType: .string)
    }

    func holds(_ type: UTType) -> Bool { board.data(forType: .init(type.identifier)) != nil }
}

extension Clipboard {
    fileprivate func lend(_ name: String, for seconds: TimeInterval) {
        lend(Data(name.utf8), from: URL(filePath: "/tmp/\(name)"), for: seconds)
    }

    fileprivate func waitForReturn() async throws {
        while isLent { try await Task.sleep(for: .milliseconds(5)) }
    }
}

@Test(.timeLimit(.minutes(1))) func `the clipboard comes back after an image`() async throws {
    let mine = PrivateBoard()
    let clipboard = Clipboard(mine.board)
    mine.copy("the user's")
    clipboard.lend("a cat.GIF", for: 0.02)
    #expect(mine.text == nil)
    #expect(mine.holds(.gif))
    #expect(mine.board.string(forType: .fileURL) == "file:///tmp/a%20cat.GIF")
    try await clipboard.waitForReturn()
    #expect(mine.text == "the user's")
}

@Test(.timeLimit(.minutes(1)))
func `two images in a row still bring back what the user had, not the first image`() async throws {
    let mine = PrivateBoard()
    let clipboard = Clipboard(mine.board)
    mine.copy("the user's")
    clipboard.lend("one.png", for: 0.02)
    clipboard.lend("two.png", for: 3600)
    try await Task.sleep(for: .milliseconds(100))
    #expect(clipboard.isLent)
    #expect(mine.holds(.png))
    clipboard.lend("three.png", for: 0.02)
    try await clipboard.waitForReturn()
    #expect(mine.text == "the user's")
}

@Test(.timeLimit(.minutes(1))) func `what the user copies after an image stays`() async throws {
    let mine = PrivateBoard()
    let clipboard = Clipboard(mine.board)
    mine.copy("old")
    clipboard.lend("one.png", for: 0.02)
    mine.copy("new")
    clipboard.lend("two.png", for: 0.04)
    try await clipboard.waitForReturn()
    #expect(mine.text == "new")
    clipboard.lend("three.png", for: 0.02)
    mine.copy("newer")
    try await clipboard.waitForReturn()
    #expect(mine.text == "newer")
}

@Test(arguments: [
    ("/a/B.GIF", "com.compuserve.gif"), ("a.png", "public.png"), ("a.jpg", "public.jpeg"), ("a.jpeg", "public.jpeg"),
    ("a.tif", "public.tiff"), ("a.tiff", "public.tiff"), ("a.webp", nil), ("a", nil),
]) func `images go by the system's names for their types`(path: String, name: String?) {
    #expect(Clipboard.imageType(of: URL(filePath: path))?.rawValue == name)
}
