import AppKit
import Testing

@testable import ShortcodeShell

private func threeRows(selected: Int = 0) -> PopupView {
    let view = PopupView()
    view.show(
        "😄\t:smile:\tgrinning face\n😏\t:smirk:\tsmirking face\n😃\t:smiley:\tbig eyes", selected: selected)
    view.setFrameSize(view.sizeOfRows)
    return view
}

@Test func `a click on the popup names the row under it`() throws {
    let view = threeRows()
    var clicked: [Int] = []
    view.onClick = { clicked.append($0) }
    func click(fromTop y: CGFloat) throws {
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 240, y: view.frame.height - y), modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        view.mouseDown(with: try #require(event))
    }

    try click(fromTop: PopupView.padding + 1)
    try click(fromTop: PopupView.padding + PopupView.rowHeight - 1)
    try click(fromTop: PopupView.padding + PopupView.rowHeight + 1)
    try click(fromTop: view.frame.height - PopupView.padding - 1)
    #expect(clicked == [0, 0, 1, 2])

    try click(fromTop: 1)
    try click(fromTop: view.frame.height - 1)
    #expect(clicked.count == 4)
}

@Test func `a screen reader finds a list with every row, and which one is chosen`() throws {
    let view = threeRows(selected: 1)
    #expect(view.accessibilityRole() == .list)
    #expect(view.accessibilityLabel() == "Emoji suggestions")
    let rows = try #require(view.accessibilityChildren() as? [NSAccessibilityElement])
    #expect(rows.count == 3)
    #expect(rows[0].accessibilityLabel() == "😄 :smile:, grinning face")
    #expect(rows.map { $0.isAccessibilitySelected() } == [false, true, false])
}

@Test func `a long shortcode leaves room for the name, a short one keeps the column`() {
    let row = PopupRow("📝\t:x:\tcustom")
    let frame = NSRect(x: 6, y: 6, width: 468, height: 34)
    let short = PopupText.place(row, in: frame, isChosen: false, aliasNeeds: 30, nameNeeds: 50)
    #expect(short[1].frame.width == 150)
    #expect(short[2].frame.minX == 208)
    let long = PopupText.place(row, in: frame, isChosen: false, aliasNeeds: 900, nameNeeds: 900)
    #expect(long[1].frame.width == 296)
    #expect(long[2].frame.width == 112)
}

@Test func `lines become rows, without empty ones and no more than fit`() {
    let view = PopupView()
    view.show("", selected: 0)
    #expect(view.rows.isEmpty)
    view.show("a\tb\tc\n\nd\te\tf", selected: 0)
    #expect(view.rows.map(\.name) == ["c", "f"])
    view.show(Array(repeating: "a\tb\tc", count: 40).joined(separator: "\n"), selected: 0)
    #expect(view.rows.count == PopupView.mostRows)
}

@Test func `a picture keeps its shape, in the middle of its place`() {
    let room = NSRect(x: 10, y: 0, width: 36, height: 26)
    let wide = Pictures.fit(NSSize(width: 72, height: 26), in: room)
    #expect(wide == NSRect(x: 10, y: 6.5, width: 36, height: 13))
    let square = Pictures.fit(NSSize(width: 128, height: 128), in: room)
    #expect(square == NSRect(x: 15, y: 0, width: 26, height: 26))
    #expect(Pictures.fit(.zero, in: room) == room)
}

@Test func `pictures are kept a while, and a file without one only has its emoji`() {
    let pictures = Pictures()
    #expect(pictures.image(at: "") == nil)
    for i in 0..<Pictures.most + 5 { #expect(pictures.image(at: "/nowhere/\(i).gif") == nil) }
    #expect(pictures.known.count == Pictures.most)
    #expect(pictures.image(at: "/nowhere/20.gif") == nil)
    #expect(pictures.known.count == Pictures.most)
}

@Test func `the fonts are the ones the system gives for text and code`() {
    #expect(PopupText.Column.name.font == NSFont.systemFont(ofSize: 12))
    #expect(PopupText.Column.alias.font == NSFont.monospacedSystemFont(ofSize: 13, weight: .regular))
}

@Test func `the popup stays below the caret, flips near the bottom and keeps to the screen`() {
    let size = NSSize(width: PopupView.width, height: 80)
    func place(caretAt x: CGFloat, _ y: CGFloat, on screen: NSRect) -> NSPoint {
        Popup.place(size, at: NSRect(x: x, y: y, width: 1, height: 18), on: screen)
    }
    let first = NSRect(x: 0, y: 0, width: 1440, height: 900)
    #expect(place(caretAt: 100, 500, on: first) == NSPoint(x: 100, y: 416))
    #expect(place(caretAt: 1400, 20, on: first) == NSPoint(x: 960, y: 42))
    let second = NSRect(x: -1000, y: 0, width: 1000, height: 600)
    #expect(place(caretAt: -1200, 590, on: second) == NSPoint(x: -1000, y: 506))
}
