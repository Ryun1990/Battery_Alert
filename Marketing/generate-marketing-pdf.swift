import AppKit
import CoreGraphics
import Foundation

let outputURL: URL
if CommandLine.arguments.count > 1 {
    outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
} else {
    outputURL = URL(fileURLWithPath: "Marketing/Battery_Alert_Werbeinfo.pdf")
}

try FileManager.default.createDirectory(
    at: outputURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

let page = CGRect(x: 0, y: 0, width: 595, height: 842)
var mediaBox = page

guard let context = CGContext(outputURL as CFURL, mediaBox: &mediaBox, nil) else {
    fatalError("PDF-Kontext konnte nicht erstellt werden.")
}

let accent = NSColor(calibratedRed: 0.91, green: 0.10, blue: 0.13, alpha: 1.0)
let dark = NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.13, alpha: 1.0)
let muted = NSColor(calibratedRed: 0.36, green: 0.40, blue: 0.45, alpha: 1.0)
let panel = NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.98, alpha: 1.0)

func startPage() {
    context.beginPDFPage(nil)
    context.saveGState()
    context.translateBy(x: 0, y: page.height)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
}

func endPage() {
    context.restoreGState()
    context.endPDFPage()
}

func drawText(
    _ text: String,
    in rect: CGRect,
    font: NSFont,
    color: NSColor = dark,
    alignment: NSTextAlignment = .left,
    lineSpacing: CGFloat = 2
) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineSpacing = lineSpacing
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: paragraph
    ]
    (text as NSString).draw(in: rect, withAttributes: attributes)
}

func fillRoundedRect(_ rect: CGRect, color: NSColor, radius: CGFloat = 8) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func drawBullet(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat) {
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: x, y: y + 6, width: 6, height: 6)).fill()
    drawText(text, in: CGRect(x: x + 16, y: y, width: width - 16, height: 38), font: .systemFont(ofSize: 12), color: dark)
}

func drawFeatureCard(title: String, body: String, rect: CGRect) {
    fillRoundedRect(rect, color: panel)
    drawText(title, in: rect.insetBy(dx: 16, dy: 14), font: .boldSystemFont(ofSize: 14), color: dark)
    drawText(body, in: CGRect(x: rect.minX + 16, y: rect.minY + 42, width: rect.width - 32, height: rect.height - 52), font: .systemFont(ofSize: 11), color: muted)
}

startPage()

fillRoundedRect(CGRect(x: 0, y: 0, width: page.width, height: 210), color: dark, radius: 0)
drawText("Battery Alert", in: CGRect(x: 48, y: 46, width: 360, height: 54), font: .boldSystemFont(ofSize: 38), color: .white)
drawText(
    "Akkus im Blick. Alarme dort, wo du sie brauchst.",
    in: CGRect(x: 50, y: 104, width: 400, height: 42),
    font: .systemFont(ofSize: 18),
    color: NSColor.white.withAlphaComponent(0.88)
)
fillRoundedRect(CGRect(x: 470, y: 52, width: 64, height: 64), color: accent, radius: 14)
drawText("!", in: CGRect(x: 470, y: 57, width: 64, height: 54), font: .boldSystemFont(ofSize: 42), color: .white, alignment: .center)

drawText(
    "Battery Alert überwacht den Akkustand deines MacBooks direkt aus der Menüleiste. Sobald der Schwellwert unterschritten wird und kein Netzteil verbunden ist, meldet sich die App lokal und optional per Pushover auf dein Smartphone.",
    in: CGRect(x: 48, y: 244, width: 500, height: 86),
    font: .systemFont(ofSize: 14),
    color: dark,
    lineSpacing: 4
)

drawText("Wofür ist das gut?", in: CGRect(x: 48, y: 350, width: 300, height: 28), font: .boldSystemFont(ofSize: 22), color: dark)
let bullets = [
    "Verhindert unbemerkte Tiefentladung.",
    "Schützt laufende Arbeit vor unerwartetem Ausschalten.",
    "Erinnert zuverlässig an das Anschließen des Netzteils.",
    "Hilft bei Geräten, die nicht dauerhaft im Blick sind.",
    "Kann externe Displays am Sperrbildschirm länger sichtbar halten."
]
for (index, item) in bullets.enumerated() {
    drawBullet(item, x: 54, y: 392 + CGFloat(index * 42), width: 490)
}

drawText("Kurzprofil", in: CGRect(x: 48, y: 638, width: 250, height: 28), font: .boldSystemFont(ofSize: 20), color: dark)
drawFeatureCard(
    title: "Unauffällig",
    body: "Läuft als reine Menüleisten-App ohne Dock-Symbol.",
    rect: CGRect(x: 48, y: 680, width: 154, height: 86)
)
drawFeatureCard(
    title: "Direkt",
    body: "Warnt wiederholt, solange der kritische Akku-Zustand besteht.",
    rect: CGRect(x: 220, y: 680, width: 154, height: 86)
)
drawFeatureCard(
    title: "Flexibel",
    body: "Schwellwert, Prüfzyklus, Sounds, Pushover und Gerätename sind einstellbar.",
    rect: CGRect(x: 392, y: 680, width: 154, height: 86)
)

endPage()

startPage()

drawText("Funktionen im Überblick", in: CGRect(x: 48, y: 54, width: 420, height: 34), font: .boldSystemFont(ofSize: 28), color: dark)
drawText(
    "Für MacBooks, die zuverlässig auffallen sollen, bevor der Akku kritisch wird.",
    in: CGRect(x: 50, y: 96, width: 460, height: 34),
    font: .systemFont(ofSize: 14),
    color: muted
)

let features: [(String, String)] = [
    ("Akkualarm", "Frei einstellbarer Schwellwert und wiederholte Prüfung von 10 Sekunden bis 180 Minuten."),
    ("Menüleistensymbol", "Rotes blinkendes Symbol im Alarmfall, inklusive aktueller Akkuladung."),
    ("Lokale Meldung", "Benachrichtigung mit wählbarem Sound, längeren Alarmprofilen und eigener Lautstärke."),
    ("Pushover", "Optionaler Push aufs Smartphone, inklusive Gerätename und aktueller Batterieladung."),
    ("Geplantes Aufwecken", "Installer richtet einen Helper ein, damit stündliche Prüfungen auch per Wake geplant werden können."),
    ("Sperrbildschirm", "Display kann beim Sperren wach gehalten werden, optional nur im Netzbetrieb.")
]

for (index, feature) in features.enumerated() {
    let column = index % 2
    let row = index / 2
    let rect = CGRect(
        x: 48 + CGFloat(column) * 258,
        y: 156 + CGFloat(row) * 132,
        width: 228,
        height: 104
    )
    drawFeatureCard(title: feature.0, body: feature.1, rect: rect)
}

fillRoundedRect(CGRect(x: 48, y: 600, width: 499, height: 116), color: dark, radius: 10)
drawText("Typische Einsatzbereiche", in: CGRect(x: 72, y: 626, width: 300, height: 26), font: .boldSystemFont(ofSize: 20), color: .white)
drawText(
    "MacBook am externen Monitor • gesperrte Arbeitsplätze • Testgeräte • private und kleine professionelle Setups ohne zentrale Geräteüberwachung",
    in: CGRect(x: 72, y: 664, width: 430, height: 44),
    font: .systemFont(ofSize: 13),
    color: NSColor.white.withAlphaComponent(0.88),
    lineSpacing: 4
)

drawText(
    "Battery Alert bleibt leise, solange alles in Ordnung ist. Wenn Handlungsbedarf besteht, macht die App deutlich sichtbar und hörbar darauf aufmerksam.",
    in: CGRect(x: 58, y: 766, width: 480, height: 40),
    font: .systemFont(ofSize: 12),
    color: muted,
    alignment: .center
)

endPage()
context.closePDF()

print(outputURL.path)
