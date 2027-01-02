import AppKit
import Testing

@testable import ShortcodeShell

@Test func `every menu item leaves its event, and Pause turns into Resume`() {
    _ = NSApplication.shared  // it passes the choice on
    let events = EventQueue(wakeUp: {})
    let status = StatusMenu(events: events)
    #expect(
        status.menu.items.map(\.title) == [
            "Open Shortcode…", "Settings…", "", "Pause", "", "Accessibility Settings…", "Quit Shortcode",
        ])
    for item in [0, 1, 3] { status.menu.performActionForItem(at: item) }
    status.isPaused = true
    #expect(status.menu.items[3].title == "Resume")
    for item in [3, 6] { status.menu.performActionForItem(at: item) }
    #expect(events.waiting == ["menu\tbrowse", "menu\tsettings", "menu\tpause", "menu\tresume", "menu\tquit"])
}

@Test func `the menu bar item says when it is waiting or paused`() {
    #expect(StatusMenu.look(hasMark: true, isWaiting: false, isPaused: false).title == "")
    #expect(StatusMenu.look(hasMark: true, isWaiting: true, isPaused: false).title == "!")
    #expect(StatusMenu.look(hasMark: true, isWaiting: true, isPaused: true).title == "!")
    #expect(StatusMenu.look(hasMark: true, isWaiting: false, isPaused: true).title == "⏸")
    #expect(StatusMenu.look(hasMark: false, isWaiting: false, isPaused: false).title == ":")
    #expect(StatusMenu.look(hasMark: false, isWaiting: true, isPaused: false).title == ":!")
    #expect(StatusMenu.look(hasMark: true, isWaiting: true, isPaused: false).tip.contains("Accessibility"))
}

private nonisolated final class OtherApp: NSRunningApplication, @unchecked Sendable {
    override var bundleIdentifier: String? { "com.example.other" }
}

@Test func `an app switch is told once, and forgets the keys held for the app before`() throws {
    let shell = Shell(target: .invalid, wakeUp: {})
    let center = NotificationCenter()
    shell.watchAppSwitches(in: center)
    func switchApps() {
        center.post(
            name: NSWorkspace.didActivateApplicationNotification, object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: OtherApp()])
    }
    let key = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
    shell.keys.holdingAll { #expect(shell.keys.take(key, isBack: false)) }

    switchApps()
    #expect(shell.keys.held.isEmpty)
    #expect(shell.events.next() == "app\tcom.example.other")
    switchApps()
    #expect(shell.events.next() == nil)
}

@Test func `a shell with an invalid target does not start`() {
    #expect(Shell(target: .invalid, wakeUp: {}).start() == -3)
}

@Test func `a confined shell never pastes`() {
    for target in [Target.invalid, .process(getpid())] {
        #expect(!Shell(target: target, wakeUp: {}).insertFile(at: "/etc/hosts", deleting: 0))
    }
}

@Test func `text crosses to Blood only when it fits`() {
    var buffer = [UInt8](repeating: 0, count: 4)
    #expect("😄".copy(to: &buffer, buffer.count) == 4)
    #expect(String(buffer, 4) == "😄")
    #expect("12345".copy(to: &buffer, buffer.count) == -1)
    #expect("".copy(to: &buffer, buffer.count) == 0)
    #expect(String(nil, 0) == "")
}
