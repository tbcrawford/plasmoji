// Draws the pictures in the README around what the app itself rendered:
//
//   media frame IN.png OUT.png       the window's picture as a macOS window
//   media film DIR light|dark OUT    DIR/steps.tsv (shots/demo.blood) as frames
//                                    in OUT, with OUT/frames.txt for ffmpeg
//
// Nothing is put on the screen and nothing is read from it. `./tool media`
// runs it.
import AppKit

let scale: CGFloat = 2

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    let part = { (shift: Int) in CGFloat((hex >> shift) & 0xff) / 255 }
    return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: alpha)
}

func picture(_ path: String) -> NSImage {
    guard let bitmap = NSImage(contentsOfFile: path)?.representations.first else {
        fatalError("cannot read \(path)")
    }
    bitmap.size = NSSize(width: CGFloat(bitmap.pixelsWide) / scale, height: CGFloat(bitmap.pixelsHigh) / scale)
    let image = NSImage(size: bitmap.size)
    image.addRepresentation(bitmap)
    return image
}

/// Draws with the origin at the top left, in points.
func write(_ path: String, _ size: NSSize, _ draw: () -> Void) {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    context.cgContext.translateBy(x: 0, y: size.height * scale)
    context.cgContext.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    draw()
    NSGraphicsContext.current = nil
    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func withShadow(_ blur: CGFloat, _ down: CGFloat, _ alpha: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = blur * scale
    shadow.shadowOffset = NSSize(width: 0, height: -down * scale)
    shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

/// Where macOS puts them in a window without a toolbar.
func trafficLights(_ window: NSRect) {
    for (i, hex) in [0xff5f57, 0xfebc2e, 0x28c840].enumerated() {
        color(hex).setFill()
        let x = window.minX + 9 + CGFloat(i) * 23
        NSBezierPath(ovalIn: NSRect(x: x, y: window.minY + 9, width: 14, height: 14)).fill()
    }
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

/// White on the window's edge, which its own dark colors would lose on a dark page.
func edge(_ rect: NSRect, _ radius: CGFloat, _ ink: NSColor) {
    ink.setStroke()
    let path = rounded(rect.insetBy(dx: 0.5, dy: 0.5), radius - 0.5)
    path.lineWidth = 1
    path.stroke()
}

func frame(_ from: String, _ to: String) {
    let shot = picture(from)
    let margin = NSSize(width: 28, height: 20)
    let window = NSRect(origin: NSPoint(x: margin.width, y: margin.height), size: shot.size)
    write(to, NSSize(width: shot.size.width + 56, height: shot.size.height + 60)) {
        withShadow(12, 8, 0.4) {
            NSColor.black.setFill()
            rounded(window, 14).fill()
        }
        NSGraphicsContext.saveGraphicsState()
        rounded(window, 14).addClip()
        shot.draw(in: window, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        edge(window, 14, color(0xffffff, 0.16))
        trafficLights(window)
    }
}

struct Look {
    let desk, paper, bar, line, ink, faint, caption: NSColor
    static let light = Look(
        desk: color(0xf7dde2), paper: color(0xffffff), bar: color(0xf4f4f5), line: color(0xe0e0e2),
        ink: color(0x1d1d1f), faint: color(0x7a7a7e), caption: color(0x6d1428))
    static let dark = Look(
        desk: color(0x35101b), paper: color(0x1e1e20), bar: color(0x2a2a2d), line: color(0x3a3a3e),
        ink: color(0xf5f5f7), faint: color(0x9a9a9f), caption: color(0xffc9d4))
}

func text(_ s: String, _ font: NSFont, _ ink: NSColor) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink])
}

func film(_ dir: String, _ look: Look, _ out: String) {
    let size = NSSize(width: 800, height: 560)
    let window = NSRect(x: 40, y: 28, width: 720, height: 460)
    let body = NSFont.systemFont(ofSize: 19)
    let lineHeight: CGFloat = 29
    let steps = try! String(contentsOfFile: "\(dir)/steps.tsv", encoding: .utf8)
    var list = "ffconcat version 1.0\n"
    var last = ""
    for (i, step) in steps.split(separator: "\n").enumerated() {
        let fields = step.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        let lines = fields[3].components(separatedBy: "\\n")
        let name = String(format: "frame-%03d.png", i)
        write("\(out)/\(name)", size) {
            look.desk.setFill()
            NSRect(origin: .zero, size: size).fill()
            withShadow(12, 8, 0.3) {
                look.paper.setFill()
                rounded(window, 14).fill()
            }
            NSGraphicsContext.saveGraphicsState()
            rounded(window, 14).addClip()
            look.bar.setFill()
            NSRect(x: window.minX, y: window.minY, width: window.width, height: 32).fill()
            look.line.setFill()
            NSRect(x: window.minX, y: window.minY + 32, width: window.width, height: 1).fill()
            NSGraphicsContext.restoreGraphicsState()
            edge(window, 14, look.line)
            trafficLights(window)
            let title = text("Untitled", .systemFont(ofSize: 13, weight: .semibold), look.faint)
            title.draw(at: NSPoint(x: window.midX - title.size().width / 2, y: window.minY + 8))

            let start = NSPoint(x: window.minX + 26, y: window.minY + 54)
            for (n, line) in lines.enumerated() {
                text(line, body, look.ink).draw(at: NSPoint(x: start.x, y: start.y + CGFloat(n) * lineHeight))
            }
            let caret = NSRect(
                x: start.x + text(lines.last!, body, look.ink).size().width,
                y: start.y + CGFloat(lines.count - 1) * lineHeight, width: 2, height: 23)
            color(0xff2d55).setFill()
            caret.fill()

            let caption = text(fields[1], .systemFont(ofSize: 17, weight: .medium), look.caption)
            caption.draw(at: NSPoint(x: size.width / 2 - caption.size().width / 2, y: 514))

            if !fields[2].isEmpty {
                // Four points below the caret, as shell/mac/panel.blood places it.
                let popup = picture("\(dir)/\(fields[2])")
                let at = NSRect(origin: NSPoint(x: caret.minX, y: caret.maxY + 4), size: popup.size)
                withShadow(10, 5, 0.35) {
                    popup.draw(in: at, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            }
        }
        last = "file \(name)\n"
        list += last + "duration \(Double(fields[0])! / 1000)\n"
    }
    // The demuxer only keeps a duration when another file follows.
    try! (list + last).write(toFile: "\(out)/frames.txt", atomically: true, encoding: .utf8)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch (arguments.first, arguments.count) {
case ("frame", 3): frame(arguments[1], arguments[2])
case ("film", 4): film(arguments[1], arguments[2] == "dark" ? .dark : .light, arguments[3])
default:
    print("run this through ./tool media")
    exit(2)
}
