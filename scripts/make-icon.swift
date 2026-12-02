import AppKit

let root = CommandLine.arguments[1]
let directory = URL(fileURLWithPath: root).appendingPathComponent("Nimbo.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSImage(size: NSSize(width: pixels, height: pixels))
        image.lockFocus()
        let s = CGFloat(pixels)
        NSColor(white: 0.04, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s), xRadius: s * 0.22, yRadius: s * 0.22).fill()
        NSColor(calibratedRed: 0.65, green: 0.94, blue: 0.77, alpha: 1).setFill()
        let cloud = NSBezierPath()
        cloud.appendOval(in: NSRect(x: s * 0.19, y: s * 0.29, width: s * 0.35, height: s * 0.35))
        cloud.appendOval(in: NSRect(x: s * 0.34, y: s * 0.36, width: s * 0.40, height: s * 0.40))
        cloud.appendOval(in: NSRect(x: s * 0.53, y: s * 0.29, width: s * 0.28, height: s * 0.28))
        cloud.appendRect(NSRect(x: s * 0.34, y: s * 0.29, width: s * 0.34, height: s * 0.22))
        cloud.windingRule = .nonZero
        cloud.fill()
        image.unlockFocus()
        let representation = NSBitmapImageRep(data: image.tiffRepresentation!)!
        let data = representation.representation(using: .png, properties: [:])!
        let suffix = scale == 2 ? "@2x" : ""
        try data.write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
