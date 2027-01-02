// What Blood calls, declared there in shell/mac/shell.blood. Blood has no
// autorelease pool, so each call brings its own.

import AppKit

private let shell = Shell(target: Target(ProcessInfo.processInfo.environment["SHORTCODE_TARGET_PID"]))
private let window = BrowseWindow()

@c(shortcode_shell_init) public func initialize() -> Int32 {
    autoreleasepool { shell.start() }
}

@c(shortcode_shell_set_trigger) public func setTrigger(_ text: UnsafePointer<UInt8>?, _ length: Int) {
    shell.keys.trigger = String(text, length)
}

@c(shortcode_shell_set_hotkey) public func setHotkey(_ modifiers: UInt64) {
    shell.keys.hotkey = modifiers
}

@c(shortcode_shell_next_event)
public func nextEvent(_ milliseconds: Int32, _ buffer: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
    autoreleasepool { shell.nextEvent(within: Double(milliseconds) / 1000).copy(to: buffer, size) }
}

@c(shortcode_shell_show_popup)
public func showPopup(_ lines: UnsafePointer<UInt8>?, _ length: Int, _ selected: Int32) {
    autoreleasepool { shell.showPopup(String(lines, length), selected: Int(selected)) }
}

@c(shortcode_shell_hide_popup) public func hidePopup() {
    autoreleasepool { shell.hidePopup() }
}

@c(shortcode_shell_insert)
public func insert(_ text: UnsafePointer<UInt8>?, _ length: Int, _ deleteCount: Int32) {
    autoreleasepool { shell.insert(String(text, length), deleting: Int(deleteCount)) }
}

@c(shortcode_shell_insert_file)
public func insertFile(_ path: UnsafePointer<UInt8>?, _ length: Int, _ deleteCount: Int32) -> Int32 {
    autoreleasepool { shell.insertFile(at: String(path, length), deleting: Int(deleteCount)) ? 0 : -1 }
}

@c(shortcode_shell_set_paused) public func setPaused(_ isPaused: Int32) {
    autoreleasepool { shell.setPaused(isPaused != 0) }
}

@c(shortcode_shell_frontmost_app)
public func frontmostApp(_ buffer: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
    autoreleasepool { shell.frontmostApp.copy(to: buffer, size) }
}

@c(shortcode_shell_page_host)
public func pageHost(_ buffer: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
    autoreleasepool { WebPage.hostBeingTypedIn(pid: shell.target.frontmostPID).copy(to: buffer, size) }
}

@c(shortcode_shell_config_dir)
public func configDir(_ buffer: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
    autoreleasepool {
        let given = ProcessInfo.processInfo.environment["SHORTCODE_CONFIG_DIR"] ?? ""
        let folder = given.isEmpty ? NSHomeDirectory() + "/Library/Application Support/Shortcode" : given
        return folder.copy(to: buffer, size)
    }
}

@c(shortcode_shell_open_browse) public func openBrowse(_ waiting: Int32) -> Int32 {
    autoreleasepool { window.open(waiting: waiting != 0) ? 0 : -1 }
}
