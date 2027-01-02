// Watching the keyboard.
//
// A shortcode is already in the app when the daemon hears of it, so the
// daemon deletes it by counting characters. That is only right if no later
// key has reached the app. macOS can hand the tap many keys before the daemon
// gets to look at the first, so some are held back:
//
// - all keys after one that can choose an emoji, until the daemon has handled
//   that one: Enter, Tab or the trigger, with the popup up or with earlier
//   keys unhandled;
// - Enter, Tab, Escape, Up and Down while an earlier key is unhandled: only
//   then is it known whether the popup is up to take them;
// - all keys while we type.
//
// Held keys are sent again one by one, each when the daemon has handled the
// one before. Until the last one is through, newer keys queue up behind it.

import AppKit
import Carbon.HIToolbox

final class Keys {
    static let ours: Int64 = 0x504C_4153_4D4F_4A49
    static let heldMark: Int64 = 0x504C_4153_4D4F_4A4A

    private struct Replay {
        let mark: Int64
        let sent: SuspendingClock.Instant
    }

    /// A replay can only get lost when the tap is off, and then the keys
    /// behind it must not wait forever.
    static let replayIsLostAfter: Duration = .seconds(1)

    let target: Target
    let events: EventQueue
    var trigger = ""
    var hotkey: UInt64 = 0
    var isPaused = false
    var isPopupUp = false
    private var isInserting = false
    private var isUndecided = false
    private(set) var held: [CGEvent] = []
    private var heldFor: pid_t = 0
    private var replay: Replay?
    private var tap: CFMachPort?

    init(target: Target, events: EventQueue) {
        self.target = target
        self.events = events
    }

    var isWatching: Bool { tap != nil }

    func watch() -> Bool {
        let keyDown: CGEventMask = 1 << CGEventType.keyDown.rawValue
        let onKey: CGEventTapCallBack = { _, type, event, keys in
            guard let keys else { return Unmanaged.passUnretained(event) }
            let isTaken = MainActor.assumeIsolated {
                Unmanaged<Keys>.fromOpaque(keys).takeUnretainedValue().takes(event, type)
            }
            return isTaken ? nil : Unmanaged.passUnretained(event)
        }
        let me = Unmanaged.passUnretained(self).toOpaque()
        let made: CFMachPort?
        switch target {
        case .everyApp:
            made = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: keyDown, callback: onKey, userInfo: me)
        case .process(let pid):
            made = CGEvent.tapCreateForPid(
                pid: pid, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: keyDown, callback: onKey, userInfo: me)
        case .invalid:
            made = nil
        }
        guard let made, let source = CFMachPortCreateRunLoopSource(nil, made, 0) else { return false }
        tap = made
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: made, enable: true)
        return true
    }

    private func takes(_ event: CGEvent, _ type: CGEventType) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        if type != .keyDown || event.mark == Self.ours { return false }
        let isBack = endReplay(event)
        let isPasswordField = IsSecureEventInputEnabled()
        if isPasswordField { return false }
        return takeHotkey(event) || (!isPaused && take(event, isBack: isBack))
    }

    func takeHotkey(_ event: CGEvent) -> Bool {
        guard hotkey != 0, event.keyCode == kVK_Space, event.modifiers == hotkey else { return false }
        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { events.add("hotkey") }
        return true
    }

    func endReplay(_ event: CGEvent) -> Bool {
        guard event.mark == Self.heldMark else { return false }
        event.setMark(replay?.mark ?? 0)
        replay = nil
        return true
    }

    func take(_ event: CGEvent, isBack: Bool) -> Bool {
        let key = Key(event)
        let isBehind = !events.waiting.isEmpty
        let isCatchingUp = replay != nil || !held.isEmpty
        if isInserting || isUndecided || (isBehind && key.isForPopup) || (isCatchingUp && !isBack) {
            return hold(event, isBack: isBack)
        }
        if isPopupUp || isBehind { isUndecided = ["enter", "tab", trigger].contains(key.name) }
        events.add("key\t\(key.name)\t\(event.modifiers)")
        let isPlain = event.modifiers & 14 == 0
        return key.isForPopup && isPopupUp && isPlain
    }

    private func hold(_ event: CGEvent, isBack: Bool) -> Bool {
        let pid = target.frontmostPID
        if !isInserting && !isBack && held.isEmpty && replay == nil { heldFor = pid }
        guard heldFor == pid else {
            dropHeld()
            return false
        }
        guard let copy = event.copy() else { return false }
        held.insert(copy, at: isBack ? 0 : held.endIndex)
        return true
    }

    /// The daemon has handled every key it was told of.
    func resume(isSecure: Bool, now: SuspendingClock.Instant = .now) {
        isUndecided = false
        if let replay, replay.sent.duration(to: now) < Self.replayIsLostAfter { return }
        replay = nil
        if held.isEmpty { return }
        let event = held.removeFirst()
        if isPaused || isSecure || target.frontmostPID != heldFor {
            dropHeld()
            return
        }
        replay = Replay(mark: event.mark, sent: now)
        event.setMark(Self.heldMark)
        target.post(event)
    }

    func dropHeld() { held = [] }

    func holdingAll(_ insert: () -> Void) {
        heldFor = target.frontmostPID
        isInserting = true
        insert()
        isInserting = false
    }
}
