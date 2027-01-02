// What the daemon has not been told yet, in the format of shell.blood.

import AppKit

final class EventQueue {
    private(set) var waiting: [String] = []
    private let wakeUp: @MainActor () -> Void

    init(wakeUp: @escaping @MainActor () -> Void) { self.wakeUp = wakeUp }

    func add(_ event: String) {
        waiting.append(event)
        wakeUp()
    }

    func next() -> String? { waiting.isEmpty ? nil : waiting.removeFirst() }

    private static let wakeSubtype: Int16 = 0x504D

    /// `NSApplication.nextEvent` only returns for events of AppKit's own.
    static func wakeAppKit() {
        let wake = NSEvent.otherEvent(
            with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, subtype: wakeSubtype, data1: 0, data2: 0)
        if let wake { NSApplication.shared.postEvent(wake, atStart: false) }
    }

    static func isWake(_ event: NSEvent) -> Bool {
        event.type == .applicationDefined && event.subtype.rawValue == wakeSubtype
    }
}
