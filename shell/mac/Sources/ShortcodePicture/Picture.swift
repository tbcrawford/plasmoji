// Draws the daemon's real popup view into a PNG and describes what it drew,
// for shots/. No window, no permissions.

import AppKit
import ShortcodeShell

/// Fills `description` and returns its length, or -1.
@c(shortcode_popup_draw)
public func drawPopup(
    _ lines: UnsafePointer<UInt8>?, _ linesLength: Int, _ selected: Int32, _ isDark: Int32,
    _ path: UnsafePointer<UInt8>?, _ pathLength: Int, _ description: UnsafeMutablePointer<UInt8>, _ size: Int
) -> Int32 {
    autoreleasepool {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let view = PopupView()
        view.show(String(lines, linesLength), selected: Int(selected))
        view.setFrameSize(view.sizeOfRows)
        view.appearance = NSAppearance(named: isDark != 0 ? .darkAqua : .aqua)
        guard let image = picture(of: view), let png = image.representation(using: .png, properties: [:]),
            (try? png.write(to: URL(filePath: String(path, pathLength)))) != nil
        else { return -1 }
        return describe(view, image).copy(to: description, size)
    }
}

private func picture(of view: NSView) -> NSBitmapImageRep? {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)
    image?.size = view.bounds.size
    if let image { view.cacheDisplay(in: view.bounds, to: image) }
    return image
}

private func describe(_ view: PopupView, _ image: NSBitmapImageRep) -> String {
    let elements = view.drawn.map { text in
        let frame = text.frame
        let kind = text.column == .picture ? "picture" : "text"
        let place = "\(number(frame.minX)),\(number(frame.minY)) \(number(frame.width))x\(number(frame.height))"
        let selected = text.isChosen && text.column == .alias ? " selected" : ""
        return "  \(kind) \"\(text.text)\" \(place) \(number(text.column.points))pt\(selected)\n"
    }
    let findings = findings(view, image)
    return """
        elements (x,y wxh in points)
        popup 0,0 \(number(view.bounds.width))x\(number(view.bounds.height))
        \(elements.joined())
        lint
        \(findings.isEmpty ? "nothing found" : findings.joined(separator: "\n"))
        """
}

private func findings(_ view: PopupView, _ image: NSBitmapImageRep) -> [String] {
    let leastContrastForSymbols: CGFloat = 3
    var findings: [String] = []
    for text in view.drawn {
        let needs = text.column.width(of: text.text)
        if text.column != .picture && needs > text.frame.width {
            let (whole, room) = (number(needs.rounded(.up)), number(text.frame.width))
            findings.append("truncated: \"\(text.text)\" needs \(whole) of \(room) points")
        }
        if contrast(in: text.frame, of: image) < leastContrastForSymbols {
            findings.append("faint: \"\(text.text)\" hardly stands out from what is behind it")
        }
    }
    if view.accessibilityChildren()?.isEmpty ?? true {
        findings.append("silent: a screen reader finds nothing in the popup")
    }
    return findings
}

private func number(_ value: CGFloat) -> String {
    value == value.rounded(.down) ? "\(Int(value))" : "\(value)"
}

private func contrast(in frame: NSRect, of image: NSBitmapImageRep) -> CGFloat {
    let (left, top) = (Int(frame.minX * 2), Int(frame.minY * 2))
    let behind = luminance(of: image, left, top)
    var most: CGFloat = 1
    for y in top..<top + Int(frame.height * 2) {
        for x in left..<left + Int(frame.width * 2) {
            let ink = luminance(of: image, x, y)
            most = max(most, (max(ink, behind) + 0.05) / (min(ink, behind) + 0.05))
        }
    }
    return most
}

private func luminance(of image: NSBitmapImageRep, _ x: Int, _ y: Int) -> CGFloat {
    guard let color = image.colorAt(x: x, y: y) else { return 0 }
    let linear = { (c: CGFloat) in c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent)
        + 0.0722 * linear(color.blueComponent)
}
