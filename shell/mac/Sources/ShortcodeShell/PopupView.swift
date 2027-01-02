// The popup's one view, which draws every row itself.

import AppKit

package final class PopupView: NSView {
    static let width: CGFloat = 480
    static let rowHeight: CGFloat = 34
    static let padding: CGFloat = 6
    static let mostRows = 12

    private(set) var rows: [PopupRow] = []
    private var selected = 0
    private let pictures = Pictures()
    package private(set) var drawn: [PopupText] = []
    var onClick: (Int) -> Void = { _ in }

    package var sizeOfRows: NSSize {
        NSSize(width: Self.width, height: CGFloat(rows.count) * Self.rowHeight + 2 * Self.padding)
    }

    package func show(_ lines: String, selected: Int) {
        rows = lines.split(separator: "\n").prefix(Self.mostRows).map(PopupRow.init)
        self.selected = selected
        needsDisplay = true
    }

    private func frame(ofRow row: Int) -> NSRect {
        NSRect(
            x: Self.padding, y: Self.padding + CGFloat(row) * Self.rowHeight,
            width: bounds.width - 2 * Self.padding, height: Self.rowHeight)
    }

    package override var isFlipped: Bool { true }

    package override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    package override func mouseDown(with event: NSEvent) {
        let y = convert(event.locationInWindow, from: nil).y
        let row = Int(((y - Self.padding) / Self.rowHeight).rounded(.down))
        if rows.indices.contains(row) { onClick(row) }
    }

    package override func accessibilityRole() -> NSAccessibility.Role? { .list }

    package override func accessibilityLabel() -> String? { "Emoji suggestions" }

    package override func accessibilityChildren() -> [Any]? {
        rows.enumerated().map { i, row in
            let child = NSAccessibilityElement.element(
                withRole: .button, frame: frame(ofRow: i), label: "\(row.emoji) \(row.alias), \(row.name)",
                parent: self)
            (child as? NSAccessibilityElement)?.setAccessibilitySelected(i == selected)
            return child
        }
    }

    package override func draw(_ dirtyRect: NSRect) {
        let palette = Palette(effectiveAppearance)
        let chrome = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        palette.back.setFill()
        chrome.fill()
        palette.edge.setStroke()
        chrome.stroke()

        drawn = []
        for (i, row) in rows.enumerated() {
            let isChosen = i == selected
            if isChosen {
                Palette.chosen.setFill()
                NSBezierPath(roundedRect: frame(ofRow: i), xRadius: 6, yRadius: 6).fill()
            }
            let texts = PopupText.place(
                row, in: frame(ofRow: i), isChosen: isChosen,
                aliasNeeds: PopupText.Column.alias.width(of: row.alias).rounded(.up) + 2,
                nameNeeds: PopupText.Column.name.width(of: row.name).rounded(.up) + 2)
            for text in texts {
                if text.column == .emoji, let image = pictures.image(at: row.picturePath) {
                    drawn.append(draw(image, at: row.picturePath, insteadOf: text))
                } else {
                    draw(text, in: palette.ink(text.column, isChosen: isChosen))
                    drawn.append(text)
                }
            }
        }
    }

    private func draw(_ image: NSImage, at path: String, insteadOf emoji: PopupText) -> PopupText {
        let frame = Pictures.fit(image.size, in: emoji.frame)
        image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        let name = URL(filePath: path).lastPathComponent
        return PopupText(text: name, frame: frame, column: .picture, isChosen: emoji.isChosen)
    }

    private func draw(_ text: PopupText, in ink: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        switch text.column {
        case .emoji, .picture:
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byClipping
        case .alias, .name:
            paragraph.lineBreakMode = .byTruncatingTail
        }
        var attributes: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph, .foregroundColor: ink]
        attributes[.font] = text.column.font
        let string = NSAttributedString(string: text.text, attributes: attributes)

        guard text.column == .emoji, Palette.greyEmoji.contains(text.text),
            let context = NSGraphicsContext.current?.cgContext
        else {
            string.draw(in: text.frame)
            return
        }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        string.draw(in: text.frame)
        ink.setFill()
        text.frame.fill(using: .sourceAtop)
        context.endTransparencyLayer()
    }
}

private struct Palette {
    /// Apple draws these all in dark grey, whatever the color of the text, and
    /// a dark popup swallows that.
    static let greyEmoji: Set = [
        "✖️", "✔️", "➕", "➖", "➗", "➰", "➿", "〰️", "©️", "®️", "™️", "💱", "💲", "🔙", "🔚", "🔛", "🔜", "🔝",
    ]
    static let chosen = color(0x344ec4)

    let back, edge, strong, soft: NSColor

    init(_ appearance: NSAppearance) {
        if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
            (back, edge) = (Self.color(0x141824), Self.color(0x2b344a))
            (strong, soft) = (Self.color(0xf1f4fc), Self.color(0x9aa4bd))
        } else {
            (back, edge) = (Self.color(0xf8f9fc), Self.color(0xd6dce8))
            (strong, soft) = (Self.color(0x141824), Self.color(0x535e78))
        }
    }

    func ink(_ column: PopupText.Column, isChosen: Bool) -> NSColor {
        switch column {
        case .emoji, .picture, .alias: isChosen ? .white : strong
        case .name: isChosen ? .white.withAlphaComponent(0.75) : soft
        }
    }

    private static func color(_ hex: Int) -> NSColor {
        let channel = { (shift: Int) in CGFloat(hex >> shift & 0xff) / 255 }
        return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }
}
