// Types at the real daemon and reads what comes out (`./tool e2e`).
//
//   shortcode-e2e DAEMON CONFIG_DIR typing|inserting|fast|settings|hotkey|websites|refusal
//
// Each group has its own process, daemon and settings folder, so they can run
// at the same time.
//
// This process is the app being typed into: an off-screen text view that
// never becomes active. It starts the daemon confined to its own pid
// (SHORTCODE_TARGET_PID), so nothing the user types is seen and nothing typed
// here reaches another app. The daemon quits when this process ends, however
// it ends.
//
// It judges the Swift package in shell/mac, so it shares no code with it.
//
// Exits 0 when every case passed, 1 when one failed, 77 when the Mac does not
// allow the test now.

import AppKit
import Carbon.HIToolbox

enum Group: String {
    case typing, inserting, fast, settings, hotkey, websites, refusal
}

final class QuietTextView: NSTextView {
    /// Escape would open the system's list of completions.
    override func complete(_ sender: Any?) {}
}

final class WebPage: NSView {
    var address = ""
    var role = NSAccessibility.Role(rawValue: "AXWebArea")
    private(set) var timesAsked = 0

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { role }
    override func accessibilityURL() -> URL? {
        timesAsked += 1
        return URL(string: address)
    }
}

final class TargetApp: NSApplication {
    var text: NSTextView?
    nonisolated(unsafe) var focus: NSView?
    private(set) var chordsReceived = 0

    nonisolated override var accessibilityFocusedUIElement: Any? { focus }

    /// The app is never active, so AppKit would drop its key events.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown where event.keyCode == kVK_Space && event.modifierFlags.contains(.control):
            chordsReceived += 1
        case .keyDown:
            text?.interpretKeyEvents([event])
        case .keyUp:
            break
        default:
            super.sendEvent(event)
        }
    }

    func pump(_ seconds: TimeInterval) {
        let end = Date(timeIntervalSinceNow: seconds)
        while let event = nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
            sendEvent(event)
        }
    }

    @discardableResult
    func pump(atMost seconds: TimeInterval, until isDone: () -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while !isDone() {
            if end.timeIntervalSinceNow <= 0 { return false }
            pump(0.01)
        }
        return true
    }
}

final class Daemon {
    /// macOS answers "is this process trusted" through these two services.
    /// Without them a daemon cannot watch the user's keyboard, whatever it
    /// tries.
    private static let noAccessibility = """
        (version 1)(allow default)(deny mach-lookup (global-name "com.apple.tccd") \
        (global-name "com.apple.tccd.system"))
        """

    private let app: TargetApp
    private let process = Process()

    init(
        _ program: String, config: URL, target: String, app: TargetApp, withoutAccessibility: Bool = false
    ) throws {
        self.app = app
        if withoutAccessibility {
            process.executableURL = URL(filePath: "/usr/bin/sandbox-exec")
            process.arguments = ["-p", Self.noAccessibility, program]
        } else {
            process.executableURL = URL(filePath: program)
        }
        var environment = ProcessInfo.processInfo.environment
        environment["SHORTCODE_TARGET_PID"] = target
        environment["SHORTCODE_CONFIG_DIR"] = config.path
        environment["SHORTCODE_BROWSE"] = "/usr/bin/false"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try process.run()
    }

    var isRunning: Bool { process.isRunning }
    var exitCode: Int32 { process.terminationStatus }

    var hasTap: Bool {
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: 256)
        var count: UInt32 = 0
        CGGetEventTapList(UInt32(taps.count), &taps, &count)
        return taps.prefix(Int(count)).contains { $0.tappingProcess == process.processIdentifier }
    }

    func stop() {
        if !isRunning { return }
        process.terminate()
        if !app.pump(atMost: 2, until: { !isRunning }) {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
        }
    }
}

final class Tester {
    private let app = TargetApp.shared as! TargetApp
    private let window = NSWindow(
        contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 200), styleMask: .borderless,
        backing: .buffered, defer: false)
    private let text = QuietTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    private let program: String
    private let config: URL
    private var typesAtOnce = false
    private(set) var passed = 0
    private(set) var failed = 0

    init(program: String, config: URL) {
        self.program = program
        self.config = config
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        window.contentView = text
        app.text = text
        app.focus = text
    }

    func run(_ group: Group) throws {
        try write("yes\n", to: "onboarded")
        try write(
            #"""
            trigger = :
            exclusions = none
            snippet :kaomoji: = ¯\\_(ツ)_/¯
            snippet :sig: = Best,\nSam
            snippet :shrug: = mine
            snippet :today: = Due {date+1}

            """#, to: "config.txt")
        switch group {
        case .typing: try withDaemon(typing)
        case .inserting: try withDaemon(inserting)
        case .fast:
            try addBigPack()
            try withDaemon(fast)
        case .settings: try withDaemon(settings)
        case .hotkey: try withDaemon(hotkey)
        case .websites: try withDaemon(websites)
        case .refusal: try refusal()
        }
    }

    private func withDaemon(_ cases: () throws -> Void) throws {
        let daemon = try Daemon(program, config: config, target: "\(getpid())", app: app)
        defer { daemon.stop() }
        app.pump(atMost: 5) { read("status.txt").contains("accessibility=granted") || !daemon.isRunning }
        app.pump(0.1)
        let isWatching = daemon.isRunning && daemon.hasTap
        report(isWatching, "the daemon watches this process")
        if isWatching {
            try cases()
            report(daemon.isRunning, "the daemon is still running")
        }
    }

    private func typing() {
        expect("closing trigger", ":smile:", "😄")
        expect("Enter", ":smi↵", "😄")
        expect("Tab", ":smi⇥", "😄")
        expect("Down twice, Enter", ":smi↓↓↵", "😃")
        expect("Down twice, Up, Enter", ":smi↓↓↑↵", "😏")
        expect("Escape closes the popup, Enter is the app's again", ":smi⎋↵", ":smi\n")
        expect("backspace edits the query", ":smx⌫i↵", "😄")
        expect("backspace over the trigger cancels", ":s⌫⌫a↵", "a\n")
        expect("Enter without a match is the app's", ":zzqxj↵", ":zzqxj\n")
        expect("plain text", "plain", "plain")
        expect("a colon inside a word", "10:30:", "10:30:")
    }

    private func inserting() {
        expect("the closing trigger", ":smile:", "😄")
        expect("text around it", "hi :tada:… you", "hi 🎉 you")
        expect("text straight after closing trigger", "hi :tada: you", "hi 🎉 you")
        expect("back-to-back triggers without a pause", ":smile: :tada:", "😄 🎉")
        expect("a flag of 14 code units", ":scotland:", "🏴󠁧󠁢󠁳󠁣󠁴󠁿")
        expect("custom snippet", ":kaomoji:", #"¯\_(ツ)_/¯"#)
        expect("custom snippet of two lines", ":sig:", "Best,\nSam")
        expect("a custom snippet wins over the built-in emoji of the same name", ":shrug:", "mine")

        let before = "Due \(tomorrow())"
        let got = result(of: ":today:", expecting: before)
        let after = "Due \(tomorrow())"
        report(got == before || got == after, "a snippet with tomorrow's date", ":today: gave \(got)")

        let stats = read("stats.txt")
        report(
            ["smile 2\n", "tada 3\n", "kaomoji 1\n"].allSatisfy(stats.contains), "uses are counted",
            stats.split(separator: "\n").joined(separator: ", "))
    }

    private func fast() {
        typesAtOnce = true
        expect("one shortcode", ":smile:", "😄")
        expect("two shortcodes", ":smile: :tada:", "😄 🎉")
        expect("three, and text after them", ":smile: :tada: :rocket: end", "😄 🎉 🚀 end")
        expect("text around a shortcode", "hi :tada: you there", "hi 🎉 you there")
        expect("text after Enter", ":smi↵ok", "😄ok")
        expect("Down, Enter and text", ":smi↓↓↵ok", "😃ok")
        expect("Escape, then Enter for the app", ":smi⎋↵ok", ":smi\nok")
        expect("lines of text with colons", "a: b↵c: d↵10:30↵", "a: b\nc: d\n10:30\n")
    }

    private func settings() throws {
        expect("the first settings", ":smile:", "😄")
        guard try changeSettings(
            "settings are reread", "trigger = :", "exclude_app = shortcode.target")
        else { return }
        expect("nothing happens in an excluded app", ":smile:", ":smile:")
        guard try changeSettings(
            "settings are reread again", "trigger = ;", "skin_tone = medium",
            "exclusions = none", "snippet :later: = added while running")
        else { return }
        expect("a new trigger, without a restart", ";smile;", "😄")
        expect("the old trigger is plain text", ":smile:", ":smile:")
        expect("a new skin tone", ";thumbsup;", "👍🏽")
        expect("a new snippet", ";later;", "added while running")
    }

    private func hotkey() throws {
        expectChord("without a hotkey the keys are the app's", opensWindow: false)
        guard try changeSettings(
            "settings are reread", "trigger = :", "exclusions = none", "hotkey = control-shift-space")
        else { return }
        text.string = ""
        type(" :smi")
        app.pump(0.12)
        expectChord("the hotkey opens the window, and the app does not get it", opensWindow: true)
        type("↵")
        app.pump(atMost: 1.5) { text.string == " :smi\n" }
        report(text.string == " :smi\n", "it closed the popup, so Enter is the app's", visible(text.string))
        expect("typing goes on as before", ":smile:", "😄")
        guard try changeSettings(
            "settings are reread again", "trigger = :", "exclude_app = shortcode.target",
            "hotkey = control-shift-space")
        else { return }
        expectChord("the hotkey works in an excluded app too", opensWindow: true)
    }

    private func websites() throws {
        let page = WebPage(frame: text.frame)
        window.contentView = page
        page.addSubview(text)
        page.address = "https://docs.example.com/a?b=c"

        expect("without sites to pause on", ":smile:", "😄")
        report(page.timesAsked == 0, "and then nobody asks which page it is", "asked \(page.timesAsked) times")
        guard try changeSettings(
            "settings are reread", "trigger = :", "exclusions = none", "exclude_site = example.com")
        else { return }
        expect("nothing happens on a paused website", ":smile:", ":smile:")
        expect("and Enter is the page's", ":smi↵", ":smi\n")
        report(page.timesAsked > 0, "the address came from the page", "asked \(page.timesAsked) times")
        page.address = "https://example.org/?from=example.com"
        expect("another website in the same browser", ":smile:", "😄")
        page.address = "https://example.com/"
        expect("back on the paused one", ":tada:", ":tada:")
        typesAtOnce = true
        expect("the same with all keys at once", "hi :tada: you", "hi :tada: you")
        typesAtOnce = false

        page.role = .group
        window.setAccessibilityDocument(page.address)
        app.focus = page
        expect("a page that shows no text field", ":tada:", ":tada:")
        app.focus = text
        expect("the address bar above a paused website", ":smile:", "😄")
    }

    private func refusal() throws {
        let daemons = try ["", "abc", "0", "-1", "1", "99999999"].map { target in
            let daemon = try Daemon(program, config: config, target: target, app: app, withoutAccessibility: true)
            return (target: target, daemon: daemon)
        }
        var targetsWithTap: Set<String> = []
        app.pump(atMost: 5) {
            for (target, daemon) in daemons where daemon.hasTap { targetsWithTap.insert(target) }
            return daemons.allSatisfy { !$0.daemon.isRunning }
        }
        for (target, daemon) in daemons {
            let what = "target \"\(target)\" is refused"
            if daemon.isRunning {
                daemon.stop()
                report(false, what, "the daemon kept running")
            } else if targetsWithTap.contains(target) {
                report(false, what, "it opened an event tap")
            } else {
                report(daemon.exitCode == 2, what, "exit \(daemon.exitCode), no event tap")
            }
        }
    }

    /// "…" is a pause, and ↵ ⇥ ⎋ ⌫ ↑ ↓ are the keys they show.
    private func type(_ keys: String) {
        for key in keys {
            if key == "…" {
                app.pump(0.3)
                continue
            }
            let named: (code: Int, character: Int)? =
                switch key {
                case "↵": (kVK_Return, 0x0D)
                case "⇥": (kVK_Tab, 0x09)
                case "⎋": (kVK_Escape, 0x1B)
                case "⌫": (kVK_Delete, 0x7F)
                case "↑": (kVK_UpArrow, NSUpArrowFunctionKey)
                case "↓": (kVK_DownArrow, NSDownArrowFunctionKey)
                default: nil
                }
            if named != nil && !typesAtOnce { app.pump(0.12) }
            press(named?.code ?? 0, typing: named.map { [UInt16($0.character)] } ?? Array(key.utf16))
            if !typesAtOnce { app.pump(0.02) }
        }
    }

    private func press(_ code: Int, _ flags: CGEventFlags = [], typing units: [UInt16]? = nil) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: isDown)!
            event.flags = flags
            if let units { event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units) }
            event.postToPid(getpid())
        }
    }

    private func result(of keys: String, expecting expected: String) -> String {
        text.string = ""
        type(" " + keys)
        app.pump(atMost: 1.5) { text.string == " " + expected }
        app.pump(0.15)
        return text.string.hasPrefix(" ") ? String(text.string.dropFirst()) : text.string
    }

    private func expect(_ what: String, _ keys: String, _ expected: String) {
        let got = result(of: keys, expecting: expected)
        let gave = got == expected ? visible(got) : "\"\(visible(got))\", not \"\(visible(expected))\""
        report(got == expected, what, "\(keys) gave \(gave)")
    }

    private func expectChord(_ what: String, opensWindow: Bool) {
        let before = app.chordsReceived
        press(kVK_Space, [.maskControl, .maskShift])
        app.pump(0.3)
        let reached = app.chordsReceived - before
        let tab = read("tab-request.txt").trimmingCharacters(in: .newlines)
        try? FileManager.default.removeItem(at: file("tab-request.txt"))
        report(
            tab == (opensWindow ? "emoji" : "") && reached == (opensWindow ? 0 : 1), what,
            "tab asked for \"\(tab)\", \(reached) reached the app")
    }

    private func report(_ isPass: Bool, _ what: String, _ detail: String = "") {
        if isPass { passed += 1 } else { failed += 1 }
        say("\(isPass ? "pass" : "FAIL")  \(what)\(detail.isEmpty ? "" : ": ")\(detail)")
    }

    private func visible(_ text: String) -> String {
        text.replacing("\n", with: "↵").replacing("\t", with: "⇥")
    }

    private func file(_ name: String) -> URL { config.appending(path: name) }

    private func read(_ name: String) -> String {
        (try? String(contentsOf: file(name), encoding: .utf8)) ?? ""
    }

    private func write(_ text: String, to name: String) throws {
        try text.write(to: file(name), atomically: true, encoding: .utf8)
    }

    private func modified(_ name: String) -> Date {
        let attributes = try? FileManager.default.attributesOfItem(atPath: file(name).path)
        return attributes?[.modificationDate] as? Date ?? .distantPast
    }

    private func changeSettings(_ what: String, _ lines: String...) throws -> Bool {
        try write(lines.joined(separator: "\n") + "\n", to: "config.txt")
        let written = modified("config.txt")
        let isRead = app.pump(atMost: 6) { modified("status.txt") > written }
        app.pump(0.1)
        if !isRead { report(false, what, "no sign of it within 6 s") }
        return isRead
    }

    private func addBigPack() throws {
        let pack = file("packs/big")
        try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        for i in 0..<5000 { try Data().write(to: pack.appending(path: "pack_picture_\(i).png")) }
        try write("trigger = :\nexclusions = none\npack = big\n", to: "config.txt")
    }

    private func tomorrow() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: Calendar.current.date(byAdding: .day, value: 1, to: .now)!)
    }
}

/// Without a buffer, so that what is said before a crash is there to read.
func say(_ line: String) { FileHandle.standardOutput.write(Data("\(line)\n".utf8)) }

@main
enum EndToEnd {
    private static let skipped: Int32 = 77

    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 4, let group = Group(rawValue: arguments[3]) else {
            FileHandle.standardError.write(Data("run this through ./tool e2e\n".utf8))
            exit(2)
        }
        skipIfNotAllowed()
        let config = URL(filePath: arguments[2], directoryHint: .isDirectory)
        let tester = Tester(program: arguments[1], config: config)
        try tester.run(group)
        if tester.failed > 0 { skipIfNotAllowed() }
        say("\(tester.passed) passed, \(tester.failed) failed")
        exit(tester.failed > 0 ? 1 : 0)
    }

    private static func skipIfNotAllowed() {
        if !AXIsProcessTrusted() {
            say("SKIPPED  this terminal or agent has no Accessibility permission")
            exit(skipped)
        }
        if IsSecureEventInputEnabled() {
            say(
                "SKIPPED  an app holds secure keyboard input (a password field, or Terminal's Secure "
                    + "Keyboard Entry); try again when it is closed")
            exit(skipped)
        }
    }
}
