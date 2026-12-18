// Dessine l'icône de l'app (1024×1024) : trois cartes empilées sur fond sombre.
import Cocoa

let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.20, alpha: 1),
           ending: NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.07, alpha: 1))!.draw(in: bg, angle: -90)
let cards: [(NSColor, CGFloat)] = [
    (NSColor(calibratedRed: 0.20, green: 0.55, blue: 0.98, alpha: 1), 560),
    (NSColor(calibratedRed: 0.98, green: 0.62, blue: 0.10, alpha: 1), 440),
    (NSColor(calibratedRed: 0.20, green: 0.80, blue: 0.45, alpha: 1), 320),
]
for (c, y) in cards {
    let r = NSRect(x: 200, y: y, width: 624, height: 300)
    let sh = NSShadow(); sh.shadowBlurRadius = 30; sh.shadowOffset = NSSize(width: 0, height: -10)
    sh.shadowColor = NSColor.black.withAlphaComponent(0.45); sh.set()
    c.setFill(); NSBezierPath(roundedRect: r, xRadius: 46, yRadius: 46).fill()
}
NSShadow().set()
NSColor.white.withAlphaComponent(0.85).setFill()
NSBezierPath(roundedRect: NSRect(x: 250, y: 500, width: 220, height: 34), xRadius: 17, yRadius: 17).fill()
NSColor.white.withAlphaComponent(0.55).setFill()
NSBezierPath(roundedRect: NSRect(x: 250, y: 440, width: 360, height: 26), xRadius: 13, yRadius: 13).fill()
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
