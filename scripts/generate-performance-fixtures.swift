import AppKit
let root = CommandLine.arguments[1]
for (name, width, height) in [("document", 1600, 2200), ("screenshot", 2560, 1440)] {
    let image = NSImage(size: NSSize(width: width, height: height))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    for row in 0..<18 {
        let text = row == 0 ? "ConCopy Performance Reference" : "Invoice 2026 - Project Atlas - Total EUR 1234.56 - Line \(row)"
        (text as NSString).draw(at: NSPoint(x: 80, y: height - 130 - row * 65), withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
    }
    image.unlockFocus()
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "fixture", code: 1) }
    try png.write(to: URL(fileURLWithPath: root).appendingPathComponent(name + ".png"))
}
