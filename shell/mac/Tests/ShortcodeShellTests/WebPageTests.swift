import AppKit
import Testing

@testable import ShortcodeShell

@Test(arguments: [
    ("https://docs.example.com:8080/a?secret=1", "docs.example.com"), ("http://example.com", "example.com"),
    ("https://bücher.example/a", "xn--bcher-kva.example"), ("file:///Users/sam/a.html", ""), ("about:blank", ""),
]) func `only the host of a web address is read`(address: String, host: String) {
    #expect(WebPage.host(of: URL(string: address)) == host)
}

@Test func `no process, or one without a window, is on no page`() {
    #expect(WebPage.host(of: nil) == "")
    #expect(WebPage.hostBeingTypedIn(pid: 0) == "")
    #expect(WebPage.hostBeingTypedIn(pid: -1) == "")
}

@Test func `an answer of another type than expected is no answer`() {
    let words: CFTypeRef = "https://example.com" as CFString
    #expect(words as? String != nil)
    #expect(words as? URL == nil)
    #expect(asElement(words) == nil)
    #expect(asAXValue(words) == nil)

    let element = AXUIElementCreateApplication(getpid())
    #expect(asElement(element) != nil)
    #expect(asAXValue(element) == nil)
    #expect((element as CFTypeRef) as? String == nil)
    #expect((NSURL(fileURLWithPath: "/tmp") as CFTypeRef) as? URL != nil)
}
