// What a row of the popup says, and where each part of it goes.

import AppKit

struct PopupRow {
    let emoji, alias, name, picturePath: String

    /// "emoji\talias\tname", and "\tpath" when there is a picture.
    init(_ line: Substring) {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        let field = { (i: Int) in i < fields.count ? fields[i] : "" }
        (emoji, alias, name, picturePath) = (field(0), field(1), field(2), field(3))
    }
}

/// Coordinates grow downwards.
package struct PopupText {
    package enum Column { case emoji, picture, alias, name }

    package let text: String
    package let frame: NSRect
    package let column: Column
    package let isChosen: Bool

    static func place(
        _ row: PopupRow, in frame: NSRect, isChosen: Bool, aliasNeeds: CGFloat, nameNeeds: CGFloat
    ) -> [PopupText] {
        let aliasX = frame.minX + 44
        let right = frame.maxX - 8
        let textY = frame.midY - 9
        let mostForAlias = max(right - aliasX - min(nameNeeds + 10, 120), 150)
        let aliasWidth = max(150, min(aliasNeeds, mostForAlias))
        let nameX = aliasX + aliasWidth + 8
        return [
            PopupText(
                text: row.emoji, frame: NSRect(x: frame.minX + 2, y: frame.minY + 4, width: 36, height: 26),
                column: .emoji, isChosen: isChosen),
            PopupText(
                text: row.alias, frame: NSRect(x: aliasX, y: textY, width: aliasWidth, height: 18),
                column: .alias, isChosen: isChosen),
            PopupText(
                text: row.name, frame: NSRect(x: nameX, y: textY + 1, width: max(0, right - nameX), height: 18),
                column: .name, isChosen: isChosen),
        ]
    }
}

extension PopupText.Column {
    package var points: CGFloat {
        switch self {
        case .emoji, .picture: 20
        case .alias: 13
        case .name: 12
        }
    }

    /// A busy Mac sometimes has none to give, although `NSFont.systemFont` is
    /// declared to always return one.
    var font: NSFont? {
        guard let system = CTFontCreateUIFontForLanguage(.system, points, nil) as NSFont? else { return nil }
        guard self == .alias else { return system }
        return system.fontDescriptor.withDesign(.monospaced).flatMap { NSFont(descriptor: $0, size: points) }
    }

    package func width(of text: String) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = font.map { [.font: $0] } ?? [:]
        return (text as NSString).size(withAttributes: attributes).width
    }
}
