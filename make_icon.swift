// Zeichnet das App-Icon (1024×1024 PNG). Aufruf: make_icon <ausgabe.png>
import Cocoa

let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Hintergrund (abgerundetes Quadrat im macOS-Raster)
let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(calibratedRed: 0.13, green: 0.36, blue: 0.86, alpha: 1),
           ending: NSColor(calibratedRed: 0.33, green: 0.62, blue: 1.0, alpha: 1))!.draw(in: bg, angle: 90)

// Blatt Papier mit Schatten
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.30)
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.shadowBlurRadius = 30
shadow.set()
NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: 290, y: 220, width: 444, height: 584), xRadius: 34, yRadius: 34).fill()
NSGraphicsContext.restoreGraphicsState()

// Textzeilen
NSColor(calibratedRed: 0.72, green: 0.78, blue: 0.88, alpha: 1).setFill()
let widths: [CGFloat] = [324, 290, 324, 250, 324, 300, 170]
for (i, w) in widths.enumerated() {
    let y = CGFloat(700 - i * 64)
    NSBezierPath(roundedRect: NSRect(x: 350, y: y, width: w, height: 22), xRadius: 11, yRadius: 11).fill()
}

NSGraphicsContext.restoreGraphicsState()
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
