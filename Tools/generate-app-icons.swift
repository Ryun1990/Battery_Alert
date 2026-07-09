import AppKit
import Foundation

let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconSetURL = rootURL
    .appendingPathComponent("Battery_Alert")
    .appendingPathComponent("Assets.xcassets")
    .appendingPathComponent("AppIcon.appiconset")

try FileManager.default.createDirectory(at: iconSetURL, withIntermediateDirectories: true)

struct IconSlot {
    let pointSize: Int
    let scale: Int

    var pixelSize: Int { pointSize * scale }
    var filename: String { "AppIcon-\(pointSize)x\(pointSize)@\(scale)x.png" }
}

let slots = [
    IconSlot(pointSize: 16, scale: 1),
    IconSlot(pointSize: 16, scale: 2),
    IconSlot(pointSize: 32, scale: 1),
    IconSlot(pointSize: 32, scale: 2),
    IconSlot(pointSize: 128, scale: 1),
    IconSlot(pointSize: 128, scale: 2),
    IconSlot(pointSize: 256, scale: 1),
    IconSlot(pointSize: 256, scale: 2),
    IconSlot(pointSize: 512, scale: 1),
    IconSlot(pointSize: 512, scale: 2)
]

func drawIcon(size: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    defer { image.unlockFocus() }

    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    let scale = CGFloat(size) / 1024.0

    NSColor.clear.setFill()
    bounds.fill()

    let backgroundRect = bounds.insetBy(dx: 48 * scale, dy: 48 * scale)
    let backgroundPath = NSBezierPath(roundedRect: backgroundRect, xRadius: 210 * scale, yRadius: 210 * scale)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.06, green: 0.11, blue: 0.16, alpha: 1),
        NSColor(calibratedRed: 0.12, green: 0.21, blue: 0.29, alpha: 1)
    ])
    gradient?.draw(in: backgroundPath, angle: 315)

    NSColor(calibratedWhite: 1, alpha: 0.10).setStroke()
    backgroundPath.lineWidth = 10 * scale
    backgroundPath.stroke()

    let batteryBody = NSRect(x: 206 * scale, y: 332 * scale, width: 560 * scale, height: 314 * scale)
    let bodyPath = NSBezierPath(roundedRect: batteryBody, xRadius: 54 * scale, yRadius: 54 * scale)
    NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 1).setFill()
    bodyPath.fill()

    NSColor(calibratedRed: 0.72, green: 0.80, blue: 0.88, alpha: 1).setStroke()
    bodyPath.lineWidth = 14 * scale
    bodyPath.stroke()

    let capRect = NSRect(x: 778 * scale, y: 422 * scale, width: 76 * scale, height: 134 * scale)
    let capPath = NSBezierPath(roundedRect: capRect, xRadius: 26 * scale, yRadius: 26 * scale)
    NSColor(calibratedRed: 0.82, green: 0.88, blue: 0.94, alpha: 1).setFill()
    capPath.fill()

    let fillRect = NSRect(x: 240 * scale, y: 370 * scale, width: 372 * scale, height: 238 * scale)
    let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 36 * scale, yRadius: 36 * scale)
    NSColor(calibratedRed: 0.16, green: 0.72, blue: 0.45, alpha: 1).setFill()
    fillPath.fill()

    let boltPath = NSBezierPath()
    boltPath.move(to: NSPoint(x: 552 * scale, y: 628 * scale))
    boltPath.line(to: NSPoint(x: 460 * scale, y: 500 * scale))
    boltPath.line(to: NSPoint(x: 540 * scale, y: 500 * scale))
    boltPath.line(to: NSPoint(x: 466 * scale, y: 350 * scale))
    boltPath.line(to: NSPoint(x: 636 * scale, y: 538 * scale))
    boltPath.line(to: NSPoint(x: 548 * scale, y: 538 * scale))
    boltPath.close()
    NSColor(calibratedRed: 1.0, green: 0.79, blue: 0.18, alpha: 1).setFill()
    boltPath.fill()

    let alertRect = NSRect(x: 638 * scale, y: 604 * scale, width: 214 * scale, height: 214 * scale)
    let alertPath = NSBezierPath(ovalIn: alertRect)
    NSColor(calibratedRed: 0.92, green: 0.10, blue: 0.13, alpha: 1).setFill()
    alertPath.fill()
    NSColor.white.setStroke()
    alertPath.lineWidth = 12 * scale
    alertPath.stroke()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: 152 * scale),
        .foregroundColor: NSColor.white,
        .paragraphStyle: paragraph
    ]
    ("!" as NSString).draw(in: NSRect(x: 638 * scale, y: 620 * scale, width: 214 * scale, height: 176 * scale), withAttributes: attributes)

    return image
}

func writePNG(_ image: NSImage, size: Int, to url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG konnte nicht erzeugt werden."])
    }

    try data.write(to: url, options: .atomic)
}

for slot in slots {
    let image = drawIcon(size: slot.pixelSize)
    try writePNG(image, size: slot.pixelSize, to: iconSetURL.appendingPathComponent(slot.filename))
}

let images = slots.map { slot -> [String: String] in
    [
        "filename": slot.filename,
        "idiom": "mac",
        "scale": "\(slot.scale)x",
        "size": "\(slot.pointSize)x\(slot.pointSize)"
    ]
}

let contents: [String: Any] = [
    "images": images,
    "info": [
        "author": "xcode",
        "version": 1
    ]
]

let jsonData = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try jsonData.write(to: iconSetURL.appendingPathComponent("Contents.json"), options: .atomic)

print("Generated \(slots.count) app icons in \(iconSetURL.path)")
