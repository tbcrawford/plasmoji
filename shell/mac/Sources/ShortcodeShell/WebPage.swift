// Which web page is being typed in, as Accessibility tells it. A browser can
// be slow or wrong, so this stops after a moment. Only the host of an address
// is ever read.

import AppKit

struct WebPage {
    private static let mostTime: Duration = .milliseconds(150)
    private static let mostParents = 60

    private let deadline = SuspendingClock.now + mostTime

    static func hostBeingTypedIn(pid: pid_t) -> String {
        pid > 0 ? WebPage().host(in: AXUIElementCreateApplication(pid)) : ""
    }

    private func host(in app: AXUIElement) -> String {
        let focused = asElement(ask(app, kAXFocusedUIElementAttribute))
        var isInTextField = false
        var outermostHost = ""
        var window: AXUIElement?
        var next = focused
        for depth in 0..<Self.mostParents {
            guard let element = next else { break }
            let role = ask(element, kAXRoleAttribute) as? String
            if depth == 0 { isInTextField = Self.textFields.contains(role) }
            if role == "AXWebArea" {
                let host = Self.host(of: ask(element, kAXURLAttribute) as? URL)
                if !host.isEmpty { outermostHost = host }
            }
            if role == kAXWindowRole {
                window = element
                break
            }
            next = asElement(ask(element, kAXParentAttribute))
        }
        // Outside a page, a text field is the browser's own, such as the address bar.
        if !outermostHost.isEmpty || isInTextField { return outermostHost }
        guard let window = window ?? asElement(ask(app, kAXFocusedWindowAttribute)),
            let document = ask(window, kAXDocumentAttribute) as? String
        else { return "" }
        return Self.host(of: URL(string: document))
    }

    private func ask(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        let left = SuspendingClock.now.duration(to: deadline)
        guard left > .zero else { return nil }
        AXUIElementSetMessagingTimeout(element, Float(left / .seconds(1)))
        return element.value(of: attribute)
    }

    private static let textFields: Set<String?> = [
        kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField",
    ]

    static func host(of url: URL?) -> String {
        guard let url, url.scheme == "http" || url.scheme == "https" else { return "" }
        return url.host(percentEncoded: false) ?? ""
    }
}
