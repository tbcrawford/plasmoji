// An image goes into an app through the clipboard, which is the user's. What
// was on it comes back once the app has had time to read the image.

import AppKit
import UniformTypeIdentifiers

final class Clipboard {
    private struct Loan {
        let saved: [NSPasteboardItem]
        let changeCount: Int
    }

    private let board: NSPasteboard
    private var loan: Loan?

    init(_ board: NSPasteboard) { self.board = board }

    var isLent: Bool { loan != nil }

    func lend(_ image: Data, from file: URL, for seconds: TimeInterval) {
        let saved =
            if let loan, loan.changeCount == board.changeCount { loan.saved } else { contents() }
        let item = NSPasteboardItem()
        item.setString(file.absoluteString, forType: .fileURL)
        if let type = Self.imageType(of: file) { item.setData(image, forType: type) }
        board.clearContents()
        board.writeObjects([item])
        let changeCount = board.changeCount
        loan = Loan(saved: saved, changeCount: changeCount)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.restore(changeCount)
        }
    }

    private func restore(_ changeCount: Int) {
        guard let loan, loan.changeCount == changeCount else { return }
        self.loan = nil
        guard board.changeCount == changeCount else { return }
        board.clearContents()
        if !loan.saved.isEmpty { board.writeObjects(loan.saved) }
    }

    /// Copies: an item on a clipboard cannot be written to one again.
    private func contents() -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    static func imageType(of file: URL) -> NSPasteboard.PasteboardType? {
        guard let type = UTType(filenameExtension: file.pathExtension),
            [.gif, .png, .jpeg, .tiff].contains(type)
        else { return nil }
        return NSPasteboard.PasteboardType(type.identifier)
    }
}
