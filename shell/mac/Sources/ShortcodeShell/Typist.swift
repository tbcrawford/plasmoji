// Typing into the app in front.

import AppKit
import Carbon.HIToolbox

struct Typist {
    let target: Target

    func delete(_ count: Int) {
        if count <= 0 { return }
        for _ in 0..<count {
            press(kVK_Delete)
            pump(0.0015)
        }
        pump(0.020)  // Electron, browsers and terminals need to settle
    }

    func type(_ text: String) {
        for part in Self.parts(of: text) {
            press(0, typing: part)
            pump(0.002)
        }
    }

    func press(_ keyCode: Int, _ flags: CGEventFlags = [], typing text: String = "") {
        let source = CGEventSource(stateID: .privateState)  // the user may hold Shift
        for isDown in [true, false] {
            guard
                let event = CGEvent(
                    keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: isDown)
            else { continue }
            event.flags = flags
            if isDown && !text.isEmpty {
                event.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16))
            }
            event.setIntegerValueField(.eventSourceUserData, value: Keys.ours)
            target.post(event)
        }
    }

    /// At most 16 UTF-16 units each, because an event has room for few, but
    /// never half an emoji.
    static func parts(of text: String) -> [String] {
        var parts: [String] = []
        for character in text {
            if let last = parts.last, last.utf16.count + character.utf16.count <= 16 {
                parts[parts.endIndex - 1].append(character)
            } else {
                parts.append(String(character))
            }
        }
        return parts
    }
}

/// Waits, while the tap and the main queue go on.
func pump(_ seconds: TimeInterval) {
    let until = Date(timeIntervalSinceNow: seconds)
    while until.timeIntervalSinceNow > 0 {
        CFRunLoopRunInMode(.defaultMode, until.timeIntervalSinceNow, true)
    }
}
