// The window the popup is in, and where it goes. It never takes focus from
// the app being typed in.

import AppKit

final class Popup {
    private let isOffScreen: Bool
    private let onClick: (Int) -> Void
    private var panel: NSPanel?
    private lazy var view = {
        let view = PopupView()
        view.onClick = onClick
        return view
    }()

    init(isOffScreen: Bool, onClick: @escaping (Int) -> Void) {
        self.isOffScreen = isOffScreen
        self.onClick = onClick
    }

    /// False when there is nothing to show.
    func show(_ lines: String, selected: Int) -> Bool {
        view.show(lines, selected: selected)
        if view.rows.isEmpty {
            hide()
            return false
        }
        let panel = panel ?? makePanel()
        self.panel = panel
        let size = view.sizeOfRows
        panel.setContentSize(size)
        panel.setFrameOrigin(isOffScreen ? NSPoint(x: -10000, y: -10000) : Self.place(size))
        panel.orderFrontRegardless()
        return true
    }

    func hide() { panel?.orderOut(nil) }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: view.sizeOfRows), styleMask: .nonactivatingPanel,
            backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = view
        return panel
    }

    private static func place(_ size: NSSize) -> NSPoint {
        let anchor = caret() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: size.width, height: 800)
        return place(size, at: anchor, on: visible)
    }

    static func place(_ size: NSSize, at caret: NSRect, on visible: NSRect) -> NSPoint {
        let x = max(visible.minX, min(caret.minX, visible.maxX - size.width))
        let below = caret.minY - size.height - 4
        let y = below < visible.minY ? caret.maxY + 4 : below
        return NSPoint(x: x, y: min(y, visible.maxY - size.height))
    }

    private static func caret() -> NSRect? {
        var bounds = CGRect.zero
        guard let focused = asElement(AXUIElementCreateSystemWide().value(of: kAXFocusedUIElementAttribute)),
            let selection = asAXValue(focused.value(of: kAXSelectedTextRangeAttribute)),
            let value = asAXValue(
                focused.value(of: kAXBoundsForRangeParameterizedAttribute, for: selection)),
            AXValueGetValue(value, .cgRect, &bounds),
            bounds.width > 0, bounds.height > 0, bounds.minX.isFinite, bounds.minY.isFinite,
            let first = NSScreen.screens.first
        else { return nil }
        // Accessibility counts from the top of the first screen, AppKit from its bottom.
        bounds.origin.y = first.frame.height - bounds.maxY
        return bounds
    }
}
