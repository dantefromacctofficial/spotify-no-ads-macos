import Cocoa

// vẽ icon 1024x1024: nền tối bo góc + vòng tròn đồng tâm (spotify-ish) + gạch chéo "no ads"
let size = 1024.0
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()

let ctx = NSGraphicsContext.current!.cgContext
let rect = CGRect(x: 0, y: 0, width: size, height: size)
let radius = size * 0.2237

// nền
let path = CGPath(roundedRect: rect.insetBy(dx: 12, dy: 12), cornerWidth: radius, cornerHeight: radius, transform: nil)
ctx.saveGState()
ctx.addPath(path)
ctx.clip()
let colors = [NSColor(calibratedWhite: 0.10, alpha: 1).cgColor,
              NSColor(calibratedWhite: 0.02, alpha: 1).cgColor] as CFArray
let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
ctx.restoreGState()

// vòng tròn
ctx.setStrokeColor(NSColor(calibratedWhite: 0.80, alpha: 1).cgColor)
ctx.setLineWidth(size * 0.052)
ctx.strokeEllipse(in: rect.insetBy(dx: size * 0.235, dy: size * 0.235))

// 3 vạch sóng
ctx.setLineCap(.round)
ctx.setStrokeColor(NSColor(calibratedWhite: 0.80, alpha: 1).cgColor)
ctx.setLineWidth(size * 0.045)
func arc(_ r: CGFloat, _ from: CGFloat, _ to: CGFloat) {
    ctx.addArc(center: CGPoint(x: size / 2, y: size / 2), radius: size * r,
               startAngle: from, endAngle: to, clockwise: false)
    ctx.strokePath()
}
arc(0.165, .pi * 1.18, .pi * 1.86)
arc(0.115, .pi * 1.16, .pi * 1.88)
arc(0.068, .pi * 1.14, .pi * 1.90)

// gạch chéo "no ads" đỏ nhạt
ctx.setStrokeColor(NSColor(calibratedRed: 0.86, green: 0.38, blue: 0.38, alpha: 1).cgColor)
ctx.setLineWidth(size * 0.055)
ctx.move(to: CGPoint(x: size * 0.30, y: size * 0.30))
ctx.addLine(to: CGPoint(x: size * 0.70, y: size * 0.70))
ctx.strokePath()

img.unlockFocus()

guard let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else { exit(1) }

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
