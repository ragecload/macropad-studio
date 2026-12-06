import AppKit

let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// Fond : carré arrondi dégradé (marge standard macOS)
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let bg = CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(bg); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(bg); ctx.clip()
let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                   colors: [NSColor(red: 0.20, green: 0.22, blue: 0.40, alpha: 1).cgColor,
                            NSColor(red: 0.07, green: 0.08, blue: 0.16, alpha: 1).cgColor] as CFArray,
                   locations: [0, 1])!
ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

// Touches (grille 3 × 3 à gauche)
let keySize: CGFloat = 115, gap: CGFloat = 24
let gx: CGFloat = 175, gy: CGFloat = 316
let accent = [NSColor(red: 0.30, green: 0.80, blue: 1.0, alpha: 1), NSColor(red: 1.0, green: 0.45, blue: 0.70, alpha: 1)]
for r in 0..<3 {
    for c in 0..<3 {
        let x = gx + CGFloat(c) * (keySize + gap)
        let y = gy + CGFloat(2 - r) * (keySize + gap)
        let k = CGPath(roundedRect: CGRect(x: x, y: y, width: keySize, height: keySize), cornerWidth: 28, cornerHeight: 28, transform: nil)
        var fill = NSColor(white: 1, alpha: 0.14)
        if r == 0 && c == 0 { fill = accent[0] }
        if r == 1 && c == 2 { fill = accent[1] }
        ctx.addPath(k); ctx.setFillColor(fill.cgColor); ctx.fillPath()
        if fill.alphaComponent == 1 {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 30, color: fill.withAlphaComponent(0.8).cgColor)
            ctx.addPath(k); ctx.setFillColor(fill.cgColor); ctx.fillPath()
            ctx.restoreGState()
        }
    }
}

// Encodeur (molette) à droite
let cx: CGFloat = 755, cy: CGFloat = 512, R: CGFloat = 95
ctx.setFillColor(NSColor(white: 1, alpha: 0.14).cgColor)
ctx.fillEllipse(in: CGRect(x: cx - R - 22, y: cy - R - 22, width: 2 * (R + 22), height: 2 * (R + 22)))
let kg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [NSColor(white: 0.95, alpha: 1).cgColor, NSColor(white: 0.62, alpha: 1).cgColor] as CFArray,
                    locations: [0, 1])!
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: 2 * R, height: 2 * R)); ctx.clip()
ctx.drawLinearGradient(kg, start: CGPoint(x: cx, y: cy + R), end: CGPoint(x: cx, y: cy - R), options: [])
ctx.restoreGState()
// repère
ctx.setStrokeColor(NSColor(red: 0.07, green: 0.08, blue: 0.16, alpha: 1).cgColor)
ctx.setLineWidth(18); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: cx, y: cy + 30)); ctx.addLine(to: CGPoint(x: cx, y: cy + R - 20)); ctx.strokePath()

img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
