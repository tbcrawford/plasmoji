import AppKit
import Testing

@testable import ShortcodeAbout

@Test func `About comes first in the app menu, which the app itself answers`() {
    let bar = NSMenu()
    let appMenu = NSMenu()
    bar.addItem(withTitle: "Shortcode", action: nil, keyEquivalent: "").submenu = appMenu
    appMenu.addItem(withTitle: "Quit", action: nil, keyEquivalent: "q")

    addAbout(to: bar)

    #expect(appMenu.items.map(\.title) == ["About Shortcode", "", "Quit"])
    #expect(appMenu.items[1].isSeparatorItem)
    let about = appMenu.items[0]
    #expect(about.target == nil)
    #expect(NSApplication.shared.responds(to: about.action))
}

@Test func `a menu bar without an app menu stays as it is`() {
    let bar = NSMenu()
    addAbout(to: bar)
    #expect(bar.items.isEmpty)
}
