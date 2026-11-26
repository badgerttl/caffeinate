import AppKit

let green = NSColor(calibratedRed: 0.02, green: 0.34, blue: 0.25, alpha: 1)
let cream = NSColor(calibratedRed: 0.98, green: 0.95, blue: 0.85, alpha: 1)
let coffee = NSColor(calibratedRed: 0.43, green: 0.24, blue: 0.13, alpha: 1)
let gold = NSColor(calibratedRed: 0.82, green: 0.62, blue: 0.31, alpha: 1)

guard CommandLine.arguments.count == 2,
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: 1024,
        pixelsHigh: 1024,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      ),
      let graphics = NSGraphicsContext(bitmapImageRep: bitmap)
else { fatalError("Could not create icon bitmap") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
graphics.imageInterpolation = .high

let background = NSBezierPath(roundedRect: NSRect(x: 36, y: 36, width: 952, height: 952), xRadius: 224, yRadius: 224)
green.setFill()
background.fill()

func ring(radius: CGFloat, width: CGFloat) {
    let path = NSBezierPath(ovalIn: NSRect(x: 512 - radius, y: 512 - radius, width: radius * 2, height: radius * 2))
    path.lineWidth = width
    cream.setStroke()
    path.stroke()
}

ring(radius: 417, width: 14)
ring(radius: 298, width: 10)

func arcText(_ text: String, centerAngle: CGFloat, step: CGFloat, radius: CGFloat, size: CGFloat, bottom: Bool = false) {
    let font = NSFont.systemFont(ofSize: size, weight: .heavy)
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: cream,
        .kern: 1.5
    ]
    let characters = Array(text)
    let middle = CGFloat(characters.count - 1) / 2
    for (index, character) in characters.enumerated() {
        let angle = centerAngle + (middle - CGFloat(index)) * step
        let glyph = String(character) as NSString
        let glyphSize = glyph.size(withAttributes: attributes)
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: 512 + cos(angle) * radius, yBy: 512 + sin(angle) * radius)
        let rotation = bottom ? angle + .pi / 2 : angle - .pi / 2
        transform.rotate(byDegrees: rotation * 180 / .pi)
        transform.concat()
        glyph.draw(at: NSPoint(x: -glyphSize.width / 2, y: -glyphSize.height / 2), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }
}

arcText("CAFFEINATE", centerAngle: .pi / 2, step: 0.15, radius: 355, size: 56)
arcText("STAY AWAKE", centerAngle: -.pi / 2, step: -0.155, radius: 355, size: 47, bottom: true)

for x in [160.0, 864.0] {
    let star = NSBezierPath()
    let center = NSPoint(x: x, y: 512)
    for point in 0..<10 {
        let angle = CGFloat(point) * .pi / 5 + .pi / 2
        let radius: CGFloat = point.isMultiple(of: 2) ? 22 : 10
        let position = NSPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        if point == 0 { star.move(to: position) } else { star.line(to: position) }
    }
    star.close()
    cream.setFill()
    star.fill()
}

let center = NSBezierPath(ovalIn: NSRect(x: 228, y: 228, width: 568, height: 568))
cream.setFill()
center.fill()

let mug = NSBezierPath()
mug.move(to: NSPoint(x: 354, y: 573))
mug.line(to: NSPoint(x: 636, y: 573))
mug.line(to: NSPoint(x: 611, y: 394))
mug.curve(to: NSPoint(x: 581, y: 363), controlPoint1: NSPoint(x: 609, y: 374), controlPoint2: NSPoint(x: 598, y: 363))
mug.line(to: NSPoint(x: 409, y: 363))
mug.curve(to: NSPoint(x: 379, y: 394), controlPoint1: NSPoint(x: 392, y: 363), controlPoint2: NSPoint(x: 381, y: 374))
mug.close()
green.setFill()
mug.fill()

let handle = NSBezierPath()
handle.move(to: NSPoint(x: 635, y: 547))
handle.curve(to: NSPoint(x: 619, y: 405), controlPoint1: NSPoint(x: 794, y: 591), controlPoint2: NSPoint(x: 786, y: 416))
handle.lineWidth = 32
handle.lineCapStyle = .round
green.setStroke()
handle.stroke()

let coffeeTop = NSBezierPath(ovalIn: NSRect(x: 355, y: 555, width: 280, height: 40))
coffee.setFill()
coffeeTop.fill()

let saucer = NSBezierPath()
saucer.move(to: NSPoint(x: 366, y: 334))
saucer.curve(to: NSPoint(x: 662, y: 334), controlPoint1: NSPoint(x: 447, y: 311), controlPoint2: NSPoint(x: 582, y: 311))
saucer.lineWidth = 20
saucer.lineCapStyle = .round
green.setStroke()
saucer.stroke()

for (x, offset) in [(447.0, 0.0), (535.0, 15.0)] {
    let steam = NSBezierPath()
    steam.move(to: NSPoint(x: x, y: 623))
    steam.curve(to: NSPoint(x: x + offset, y: 736), controlPoint1: NSPoint(x: x - 48, y: 660), controlPoint2: NSPoint(x: x + 53, y: 693))
    steam.lineWidth = 19
    steam.lineCapStyle = .round
    gold.setStroke()
    steam.stroke()
}

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode icon") }
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
