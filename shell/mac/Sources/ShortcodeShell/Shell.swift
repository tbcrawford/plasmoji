// The macOS shell: what shell.blood says, in Swift. All of it runs on the
// main thread, where the event loop is: `nextEvent` turns it, and so does an
// insert.

@preconcurrency import ApplicationServices
import AppKit
import Carbon.HIToolbox

final class Shell: NSObject {
    let target: Target
    let events: EventQueue
    let keys: Keys
    private let typist: Typist
    private lazy var popup = Popup(isOffScreen: target != .everyApp) { [events] in events.add("click\t\($0)") }
    private lazy var clipboard = Clipboard(.general)
    private var menu: StatusMenu?
    private var isSetUp = false
    private var hasAsked = false
    private var lastApp = ""

    init(target: Target, wakeUp: @escaping @MainActor () -> Void = EventQueue.wakeAppKit) {
        self.target = target
        events = EventQueue(wakeUp: wakeUp)
        keys = Keys(target: target, events: events)
        typist = Typist(target: target)
    }

    var frontmostApp: String {
        guard target == .everyApp else { return "shortcode.target" }
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    }

    private func setUp() {
        if isSetUp { return }
        isSetUp = true
        NSApplication.shared.setActivationPolicy(.accessory)
        if target == .everyApp {
            menu = StatusMenu(events: events)
            menu?.show()
            lastApp = frontmostApp
            watchAppSwitches(in: NSWorkspace.shared.notificationCenter)
        }
        NSApplication.shared.finishLaunching()
    }

    func start() -> Int32 {
        if target == .invalid { return -3 }
        setUp()
        if keys.isWatching { return 0 }
        let asks = target == .everyApp && !hasAsked
        hasAsked = true
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: asks]
        let isReady = AXIsProcessTrustedWithOptions(options as CFDictionary) && keys.watch()
        menu?.isWaiting = !isReady
        return isReady ? 0 : -1
    }

    /// "" when there is none in time.
    func nextEvent(within seconds: TimeInterval) -> String {
        setUp()
        if case .process(let pid) = target, kill(pid, 0) != 0 { return "quit" }
        if let event = events.next() { return event }
        keys.resume(isSecure: IsSecureEventInputEnabled())
        let deadline = Date(timeIntervalSinceNow: seconds)
        handleAppKitEvents(until: .distantPast)
        while events.waiting.isEmpty && deadline.timeIntervalSinceNow > 0 {
            handleAppKitEvents(until: deadline)
        }
        return events.next() ?? ""
    }

    /// Returns early when there is something to tell the daemon.
    private func handleAppKitEvents(until deadline: Date) {
        while events.waiting.isEmpty,
            let event = NSApplication.shared.nextEvent(
                matching: .any, until: deadline, inMode: .default, dequeue: true)
        {
            if !EventQueue.isWake(event) { NSApplication.shared.sendEvent(event) }
        }
    }

    func showPopup(_ lines: String, selected: Int) { keys.isPopupUp = popup.show(lines, selected: selected) }

    func hidePopup() {
        keys.isPopupUp = false
        popup.hide()
    }

    func insert(_ text: String, deleting count: Int) {
        keys.holdingAll {
            typist.delete(count)
            typist.type(text)
        }
    }

    func insertFile(at path: String, deleting count: Int) -> Bool {
        let wouldUseTheUsersClipboard = target != .everyApp
        guard !wouldUseTheUsersClipboard, let image = FileManager.default.contents(atPath: path) else {
            return false
        }
        keys.holdingAll {
            typist.delete(count)
            clipboard.lend(image, from: URL(filePath: path), for: 0.73)
            pump(0.030)
            typist.press(kVK_ANSI_V, .maskCommand)
        }
        return true
    }

    func setPaused(_ isPaused: Bool) {
        setUp()
        keys.isPaused = isPaused
        if isPaused { keys.dropHeld() }
        menu?.isPaused = isPaused
    }

    func watchAppSwitches(in center: NotificationCenter) {
        center.addObserver(
            self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc private func activated(_ notification: Notification) {
        keys.dropHeld()
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard let name = app?.bundleIdentifier, name != lastApp else { return }
        lastApp = name
        events.add("app\t\(name)")
    }
}
