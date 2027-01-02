// The keys here are made up: with an invalid target they are never posted.

import AppKit
import Carbon.HIToolbox
import Testing

@testable import ShortcodeShell

private func stroke(_ keyCode: Int, _ text: String, _ flags: CGEventFlags = []) -> CGEvent {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: true)!
    event.flags = flags
    event.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16))
    return event
}

private func nowhere() -> Keys {
    let keys = Keys(target: .invalid, events: EventQueue(wakeUp: {}))
    keys.trigger = ":"
    return keys
}

@Test func `typed text decodes UTF-16 and hides control and function keys`() {
    #expect(Key.typed([0x61]) == "a")
    #expect(Key.typed([0xE9]) == "é")
    #expect(Key.typed([0xD83D, 0xDE04]) == "😄")
    for units: [UInt16] in [[], [0x1B], [0x7F], [0xF700], [0x61, 0x09], [0x61, 0x0A], [0xD83D]] {
        #expect(Key.typed(units) == "other")
    }
}

@Test func `modifiers are shift, control, option and command, and not caps lock`() {
    func number(_ flags: CGEventFlags) -> UInt64 { stroke(kVK_ANSI_A, "a", flags).modifiers }
    #expect(number(.maskShift) == 1)
    #expect(number(.maskControl) == 2)
    #expect(number(.maskAlternate) == 4)
    #expect(number(.maskCommand) == 8)
    #expect(number(.maskAlphaShift) == 0)
}

@Test func `only another live process can be a target`() {
    #expect(Target(nil) == .everyApp)
    for value in ["", "abc", "0", "-5", "1", "99999999999", "\(getpid())"] {
        #expect(Target(value) == .invalid)
    }
    #expect(Target("\(getpid())", ownPID: 1) == .process(getpid()))
}

@Test func `an invalid target is never watched`() {
    let keys = nowhere()
    #expect(!keys.watch())
    #expect(!keys.isWatching)
}

@Test func `keys after one that can choose an emoji wait until it is handled`() {
    let keys = nowhere()
    let (letter, colon, space) = (stroke(kVK_ANSI_A, "a"), stroke(kVK_ANSI_Semicolon, ":"), stroke(kVK_Space, " "))
    #expect(!keys.take(letter, isBack: false))
    #expect(!keys.take(colon, isBack: false))
    #expect(keys.take(space, isBack: false))
    #expect(keys.take(letter, isBack: false))
    #expect(keys.events.next() == "key\ta\t0")
    #expect(keys.events.next() == "key\t:\t0")
    #expect(keys.events.next() == nil)

    keys.resume(isSecure: false)
    #expect(keys.held.count == 1)
    #expect(keys.take(letter, isBack: false))
    space.setMark(Keys.heldMark)
    let isBack = keys.endReplay(space)
    #expect(isBack)
    #expect(space.mark == 0)
    #expect(!keys.take(space, isBack: isBack))
    #expect(keys.events.next() == "key\t \t0")
    #expect(keys.held.count == 2)
}

@Test func `a held key gets back the mark another program gave it`() {
    let keys = nowhere()
    let key = stroke(kVK_ANSI_A, "é")
    key.setMark(77)
    keys.holdingAll { #expect(keys.take(key, isBack: false)) }
    keys.resume(isSecure: false)
    key.setMark(Keys.heldMark)
    #expect(keys.endReplay(key))
    #expect(key.mark == 77)
    #expect(!keys.take(key, isBack: true))
    #expect(keys.events.next() == "key\té\t0")
}

@Test func `ordinary typing is never held back`() {
    let keys = nowhere()
    #expect(!keys.take(stroke(kVK_ANSI_Semicolon, ":"), isBack: false))
    for _ in 0..<20 { #expect(!keys.take(stroke(kVK_ANSI_A, "a"), isBack: false)) }
    #expect(!keys.take(stroke(kVK_Delete, "\u{7F}"), isBack: false))
    #expect(keys.events.waiting.count == 22)
}

@Test func `the popup takes Enter only while it is up, and never Command-Enter`() {
    let keys = nowhere()
    #expect(!keys.take(stroke(kVK_Return, "\r"), isBack: false))
    #expect(keys.events.next() == "key\tenter\t0")
    keys.resume(isSecure: false)

    keys.isPopupUp = true
    #expect(keys.take(stroke(kVK_Return, "\r"), isBack: false))
    #expect(keys.events.next() == "key\tenter\t0")
    keys.resume(isSecure: false)

    #expect(!keys.take(stroke(kVK_Return, "\r", .maskCommand), isBack: false))
    #expect(keys.events.next() == "key\tenter\t8")
}

@Test func `keys typed during an insert wait for its end, and a password field drops them`() {
    let keys = nowhere()
    keys.holdingAll {
        #expect(keys.take(stroke(kVK_ANSI_A, "a"), isBack: false))
        #expect(keys.take(stroke(kVK_ANSI_B, "b"), isBack: false))
    }
    #expect(keys.events.next() == nil)
    keys.resume(isSecure: true)
    #expect(keys.held.isEmpty)
    #expect(!keys.take(stroke(kVK_ANSI_A, "a"), isBack: false))
}

@Test func `a held key that never comes back does not block the ones behind it`() {
    let keys = nowhere()
    keys.holdingAll {
        #expect(keys.take(stroke(kVK_ANSI_A, "a"), isBack: false))
        #expect(keys.take(stroke(kVK_ANSI_B, "b"), isBack: false))
    }
    let sent = SuspendingClock.now
    keys.resume(isSecure: false, now: sent)
    keys.resume(isSecure: false, now: sent + .milliseconds(999))
    #expect(keys.held.count == 1)
    keys.resume(isSecure: false, now: sent + Keys.replayIsLostAfter)
    #expect(keys.held.isEmpty)
}

@Test func `the hotkey is Space with exactly its modifiers, once while it is held`() {
    let keys = nowhere()
    let chord = stroke(kVK_Space, " ", [.maskShift, .maskControl, .maskAlphaShift])
    #expect(!keys.takeHotkey(chord))
    keys.hotkey = 3
    #expect(keys.takeHotkey(chord))
    chord.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
    #expect(keys.takeHotkey(chord))
    #expect(keys.events.waiting == ["hotkey"])

    #expect(!keys.takeHotkey(stroke(kVK_Space, " ")))
    #expect(!keys.takeHotkey(stroke(kVK_Space, " ", .maskShift)))
    #expect(!keys.takeHotkey(stroke(kVK_Space, " ", [.maskShift, .maskControl, .maskCommand])))
    #expect(!keys.takeHotkey(stroke(kVK_ANSI_A, "a", [.maskShift, .maskControl])))
    #expect(keys.events.waiting == ["hotkey"])
}

@Test func `text is typed in parts of at most 16 units that never split an emoji`() {
    #expect(Typist.parts(of: "").isEmpty)
    #expect(Typist.parts(of: "abc") == ["abc"])
    #expect(Typist.parts(of: "twenty characters it") == ["twenty character", "s it"])
    #expect(Typist.parts(of: "abcd🏴󠁧󠁢󠁳󠁣󠁴󠁿") == ["abcd", "🏴󠁧󠁢󠁳󠁣󠁴󠁿"])
}
