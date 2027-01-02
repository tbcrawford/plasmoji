// The pictures of packs and image shortcodes that the popup showed last.

import AppKit

final class Pictures {
    static let most = 48
    private(set) var known: [(path: String, image: NSImage?)] = []

    func image(at path: String) -> NSImage? {
        if path.isEmpty { return nil }
        if let found = known.first(where: { $0.path == path }) { return found.image }
        let file = NSImage(contentsOfFile: path)
        let image = file?.isValid == true ? file : nil
        known.append((path, image))
        if known.count > Self.most { known.removeFirst() }
        return image
    }

    static func fit(_ size: NSSize, in room: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return room }
        let scale = min(room.width / size.width, room.height / size.height)
        let (width, height) = (size.width * scale, size.height * scale)
        return NSRect(x: room.midX - width / 2, y: room.midY - height / 2, width: width, height: height)
    }
}
