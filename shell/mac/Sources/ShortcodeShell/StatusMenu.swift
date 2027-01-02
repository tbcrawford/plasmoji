// The menu bar item and its menu.

import AppKit

final class StatusMenu: NSObject {
    private static let accessibilitySettings =
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

    private let events: EventQueue
    private let mark = loadMark()
    private var item: NSStatusItem?
    let menu = NSMenu(title: "Shortcode")
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(pauseOrResume), keyEquivalent: "")
    var isPaused = false { didSet { refresh() } }
    var isWaiting = false { didSet { refresh() } }

    init(events: EventQueue) {
        self.events = events
        super.init()
        add("Open Shortcode…", #selector(browse))
        add("Settings…", #selector(settings))
        menu.addItem(.separator())
        menu.addItem(pauseItem)
        pauseItem.target = self
        menu.addItem(.separator())
        add("Accessibility Settings…", #selector(accessibility))
        add("Quit Shortcode", #selector(quit), key: "q")
    }

    private func add(_ title: String, _ action: Selector, key: String = "") {
        menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
    }

    func show() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item?.menu = menu
        refresh()
    }

    @objc private func browse() { events.add("menu\tbrowse") }
    @objc private func settings() { events.add("menu\tsettings") }
    @objc private func pauseOrResume() { events.add(isPaused ? "menu\tresume" : "menu\tpause") }
    @objc private func quit() { events.add("menu\tquit") }
    @objc private func accessibility() {
        if let url = URL(string: Self.accessibilitySettings) { NSWorkspace.shared.open(url) }
    }

    private func refresh() {
        pauseItem.title = isPaused ? "Resume" : "Pause"
        guard let button = item?.button else { return }
        let look = Self.look(hasMark: mark != nil, isWaiting: isWaiting, isPaused: isPaused)
        button.image = mark
        button.title = look.title
        if mark != nil { button.imagePosition = look.title.isEmpty ? .imageOnly : .imageLeft }
        button.toolTip = look.tip
    }

    static func look(hasMark: Bool, isWaiting: Bool, isPaused: Bool) -> (title: String, tip: String) {
        if isWaiting { return (hasMark ? "!" : ":!", "Shortcode — waiting for Accessibility permission") }
        if isPaused { return ("⏸", "Shortcode — paused") }
        return (hasMark ? "" : ":", "Shortcode")
    }

    private static func loadMark() -> NSImage? {
        let file = Bundle.main.path(forResource: "menubar", ofType: "png")
        let mark = NSImage(named: "menubar") ?? file.flatMap(NSImage.init(contentsOfFile:))
        mark?.size = NSSize(width: 18, height: 18)
        mark?.isTemplate = true
        return mark
    }
}
