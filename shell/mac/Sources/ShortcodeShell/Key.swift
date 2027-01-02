// A key press, as the daemon hears of it.

import Carbon.HIToolbox
import CoreGraphics

struct Key {
    let name: String
    /// The popup takes this key while it is up.
    let isForPopup: Bool

    init(_ event: CGEvent) {
        switch event.keyCode {
        case kVK_Return, kVK_ANSI_KeypadEnter: (name, isForPopup) = ("enter", true)
        case kVK_Tab: (name, isForPopup) = ("tab", true)
        case kVK_Escape: (name, isForPopup) = ("escape", true)
        case kVK_UpArrow: (name, isForPopup) = ("up", true)
        case kVK_DownArrow: (name, isForPopup) = ("down", true)
        case kVK_Delete: (name, isForPopup) = ("backspace", false)
        default: (name, isForPopup) = (Self.typed(event.units), false)
        }
    }

    static func typed(_ units: [UInt16]) -> String {
        let functionKeys: ClosedRange<UInt16> = 0xF700...0xF8FF
        let (tab, newline, delete): (UInt16, UInt16, UInt16) = (0x09, 0x0A, 0x7F)
        guard let first = units.first, first >= 0x20, first != delete, !functionKeys.contains(first),
            !units.contains(tab), !units.contains(newline)
        else { return "other" }
        return String(validating: units, as: UTF16.self) ?? "other"
    }
}

extension CGEvent {
    var keyCode: Int { Int(getIntegerValueField(.keyboardEventKeycode)) }

    /// Shift, Control, Option and Command as the event format's 1, 2, 4 and 8.
    var modifiers: UInt64 { flags.rawValue >> 17 & 15 }

    fileprivate var units: [UInt16] {
        var units = [UInt16](repeating: 0, count: 8)
        var count = 0
        keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &count, unicodeString: &units)
        return Array(units.prefix(count))
    }

    /// Whatever the program that made the event wrote in it.
    var mark: Int64 { getIntegerValueField(.eventSourceUserData) }

    /// An event's own field for this can only be set once.
    func setMark(_ mark: Int64) {
        guard let source = CGEventSource(event: self) else { return }
        source.userData = mark
        setSource(source)
    }
}
