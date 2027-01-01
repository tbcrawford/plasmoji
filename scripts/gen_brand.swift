// Draws the app icon and the menu bar icon from assets/*.svg, each size from
// the SVG itself. WebKit does it, because AppKit's own SVG images leave out
// some effects, such as blur. Nothing is put on the screen.
//
//     ./tool gen brand
import AppKit
import WebKit

struct Picture {
    let svg: String
    let size: Int
    let png: String
}

let iconset = "build/Shortcode.iconset"
let pictures =
    [16, 32, 128, 256, 512].flatMap { size in
        [
            Picture(svg: "assets/icon.svg", size: size, png: "\(iconset)/icon_\(size)x\(size).png"),
            Picture(svg: "assets/icon.svg", size: size * 2, png: "\(iconset)/icon_\(size)x\(size)@2x.png"),
        ]
    } + [
        Picture(svg: "assets/icon.svg", size: 1024, png: "assets/icon-1024.png"),
        Picture(svg: "assets/icon.svg", size: 256, png: "assets/icon-256.png"),
        Picture(svg: "assets/menubar.svg", size: 18, png: "assets/menubar.png"),
        Picture(svg: "assets/menubar.svg", size: 36, png: "assets/menubar@2x.png"),
    ]

let draw = """
    const image = new Image();
    image.src = "data:image/svg+xml;base64," + svg;
    await image.decode();
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = size;
    canvas.getContext("2d").drawImage(image, 0, 0, size, size);
    return canvas.toDataURL("image/png").split(",")[1];
    """

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

@MainActor
func drawAll() async throws {
    try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
    let page = WKWebView()
    for picture in pictures {
        let svg = try Data(contentsOf: URL(fileURLWithPath: picture.svg)).base64EncodedString()
        let answer = try await page.callAsyncJavaScript(
            draw, arguments: ["svg": svg, "size": picture.size], contentWorld: .page)
        guard let text = answer as? String, let png = Data(base64Encoded: text) else {
            fail("no picture for \(picture.png)")
        }
        try png.write(to: URL(fileURLWithPath: picture.png))
    }
    let iconutil = try Process.run(
        URL(fileURLWithPath: "/usr/bin/iconutil"),
        arguments: ["-c", "icns", iconset, "-o", "assets/Shortcode.icns"])
    iconutil.waitUntilExit()
    if iconutil.terminationStatus != 0 { fail("iconutil failed") }
}

Task { @MainActor in
    do { try await drawAll() } catch { fail("\(error)") }
    exit(0)
}
RunLoop.main.run()
