import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "AppIcon-1024.png"
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)

image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else { exit(1) }
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

let frame = CGRect(x: 72, y: 72, width: 880, height: 880)
let cut: CGFloat = 92
let path = NSBezierPath()
path.move(to: CGPoint(x: frame.minX + cut, y: frame.minY))
path.line(to: CGPoint(x: frame.maxX - cut, y: frame.minY))
path.line(to: CGPoint(x: frame.maxX, y: frame.minY + cut))
path.line(to: CGPoint(x: frame.maxX, y: frame.maxY - cut))
path.line(to: CGPoint(x: frame.maxX - cut, y: frame.maxY))
path.line(to: CGPoint(x: frame.minX + cut, y: frame.maxY))
path.line(to: CGPoint(x: frame.minX, y: frame.maxY - cut))
path.line(to: CGPoint(x: frame.minX, y: frame.minY + cut))
path.close()

NSColor.black.setFill()
path.fill()
NSColor(calibratedWhite: 1, alpha: 0.78).setStroke()
path.lineWidth = 8
path.stroke()

let signal = NSColor(calibratedRed: 0.776, green: 1.0, blue: 0.29, alpha: 1)
let inactive = NSColor(calibratedWhite: 1, alpha: 0.13)
let barWidth: CGFloat = 38
let gap: CGFloat = 18
let startX: CGFloat = 190
let baseY: CGFloat = 325

for index in 0..<12 {
    let height: CGFloat = index % 4 == 3 ? 210 : 142
    let rect = CGRect(
        x: startX + CGFloat(index) * (barWidth + gap),
        y: baseY,
        width: barWidth,
        height: height
    )
    (index < 8 ? signal : inactive).setFill()
    NSBezierPath(rect: rect).fill()
}

let title = "CM"
let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 150, weight: .light),
    .foregroundColor: NSColor(calibratedWhite: 1, alpha: 0.92),
    .kern: 18
]
let titleSize = title.size(withAttributes: attributes)
title.draw(
    at: CGPoint(x: (1024 - titleSize.width) / 2, y: 650),
    withAttributes: attributes
)

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    exit(1)
}
try png.write(to: URL(fileURLWithPath: output))
