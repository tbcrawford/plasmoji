// Which apps are watched and typed into. SHORTCODE_TARGET_PID confines both
// to one process, for tests.

import AppKit

enum Target: Equatable {
    case everyApp
    case process(pid_t)
    /// SHORTCODE_TARGET_PID is set, but names no other live process.
    case invalid

    init(_ value: String?, ownPID: pid_t = getpid()) {
        guard let value else {
            self = .everyApp
            return
        }
        guard let pid = pid_t(value), pid > 1, pid != ownPID, kill(pid, 0) == 0 else {
            self = .invalid
            return
        }
        self = .process(pid)
    }

    var frontmostPID: pid_t {
        switch self {
        case .everyApp: NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        case .process(let pid): pid
        case .invalid: 0
        }
    }

    func post(_ event: CGEvent) {
        switch self {
        case .everyApp: event.post(tap: .cghidEventTap)
        case .process(let pid): event.postToPid(pid)
        case .invalid: break
        }
    }
}
