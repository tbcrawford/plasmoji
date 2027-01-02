// pkg/ui builds the window's menu bar (app, Edit, View, Window) but leaves
// out the About item every Mac app menu starts with.

import AppKit

@c(shortcode_window_add_about) public func addAbout() {
    if let bar = NSApplication.shared.mainMenu { addAbout(to: bar) }
}

func addAbout(to bar: NSMenu) {
    guard let appMenu = bar.items.first?.submenu else { return }
    appMenu.insertItem(
        withTitle: "About Shortcode", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
        keyEquivalent: "", at: 0)
    appMenu.insertItem(.separator(), at: 1)
}
