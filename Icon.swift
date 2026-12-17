import AppKit

let size = CGFloat(1024)
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let tile = NSBezierPath(roundedRect: NSRect(x: 72, y: 72, width: 880, height: 880), xRadius: 211, yRadius: 211)
    NSGradient(starting: NSColor(srgbRed: 0.45, green: 0.31, blue: 0.75, alpha: 1),
               ending: NSColor(srgbRed: 0.22, green: 0.13, blue: 0.43, alpha: 1))?.draw(in: tile, angle: -60)
    let rear = NSBezierPath(roundedRect: NSRect(x: 375, y: 390, width: 365, height: 305), xRadius: 66, yRadius: 66)
    NSColor(srgbRed: 0.72, green: 0.64, blue: 0.94, alpha: 1).setFill()
    rear.fill()
    let front = NSBezierPath(roundedRect: NSRect(x: 264, y: 310, width: 365, height: 305), xRadius: 66, yRadius: 66)
    NSColor(srgbRed: 0.98, green: 0.96, blue: 1, alpha: 1).setFill()
    front.fill()
    let prompt = NSBezierPath()
    prompt.move(to: NSPoint(x: 344, y: 526))
    prompt.line(to: NSPoint(x: 405, y: 466))
    prompt.line(to: NSPoint(x: 344, y: 406))
    prompt.move(to: NSPoint(x: 447, y: 410))
    prompt.line(to: NSPoint(x: 541, y: 410))
    prompt.lineWidth = 18
    prompt.lineCapStyle = .round
    prompt.lineJoinStyle = .round
    NSColor(srgbRed: 0.32, green: 0.19, blue: 0.59, alpha: 1).setStroke()
    prompt.stroke()
    return true
}
let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
