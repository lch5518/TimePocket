// Run from mac/. Finder draws both draggable icons and their localized names.
// Only the optional documentation animation includes the icons and pointer.
import AppKit
import ImageIO

struct Layout: Decodable {
    let width, height, iconSize, iconY, appX, applicationsX: CGFloat
}

let layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: URL(fileURLWithPath: "script/dmg/layout.json")))
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let width = layout.width, height = layout.height
let center = width / 2
let orange = NSColor(srgbRed: 0.96, green: 0.365, blue: 0.045, alpha: 1)

func drawText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat,
              weight: NSFont.Weight, color: NSColor, tracking: CGFloat = 0) {
    let label = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color, .kern: tracking
    ])
    label.draw(at: CGPoint(x: x - label.size().width / 2, y: y - label.size().height / 2))
}

// A pair of cropped timer dials frames the artwork without touching the labels.
func dial(_ context: CGContext, x: CGFloat, y: CGFloat) {
    context.saveGState()
    context.translateBy(x: x, y: y)
    context.setLineCap(.round)
    for tick in 0..<120 {
        let major = tick % 5 == 0
        context.setStrokeColor(orange.withAlphaComponent(major ? 0.24 : 0.13).cgColor)
        context.setLineWidth(major ? 1.6 : 1)
        context.move(to: CGPoint(x: 128, y: 0))
        context.addLine(to: CGPoint(x: major ? 144 : 135, y: 0))
        context.strokePath()
        context.rotate(by: .pi / 60)
    }
    context.restoreGState()
}

func background(_ context: CGContext) {
    let paper = NSColor(srgbRed: 1, green: 0.99, blue: 0.975, alpha: 1)
    paper.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    for origin in [CGPoint(x: 0, y: height), CGPoint(x: width, y: 0)] {
        NSGradient(starting: orange.withAlphaComponent(0.15), ending: orange.withAlphaComponent(0))!
            .draw(fromCenter: origin, radius: 0, toCenter: origin, radius: 245, options: [])
    }
    dial(context, x: -48, y: height + 48)
    dial(context, x: width + 48, y: -48)
    drawText("Install Time Pocket", x: center, y: 46, size: 26, weight: .bold,
             color: NSColor(white: 0.12, alpha: 1), tracking: -0.65)
    drawText("Drag Time Pocket into Applications.", x: center, y: 76, size: 14,
             weight: .regular, color: NSColor(white: 0.32, alpha: 1), tracking: -0.15)

    // Accelerating trail with a solid arrowhead. Its midpoint follows the drag.
    let y = layout.iconY
    context.setLineCap(.round)
    context.setLineJoin(.round)
    func point(_ t: CGFloat) -> CGPoint {
        CGPoint(x: center - 65 + 130 * t, y: y + 1 - 66 * t * (1 - t))
    }
    for (start, end) in [(0.0, 0.001), (0.066, 0.084), (0.156, 0.204),
                         (0.28, 0.375), (0.45, 0.59), (0.66, 1.0)] {
        context.setStrokeColor(orange.withAlphaComponent(min(1, 0.24 + start * 1.2)).cgColor)
        context.setLineWidth(3 + 2 * start)
        context.move(to: point(start))
        for i in 1...16 { context.addLine(to: point(start + (end - start) * CGFloat(i) / 16)) }
        context.strokePath()
    }
    let tip = point(1)
    context.move(to: CGPoint(x: tip.x - 5, y: tip.y - 15))
    context.addLine(to: tip)
    context.addLine(to: CGPoint(x: tip.x - 15, y: tip.y + 5))
    context.strokePath()
}

func render(scale: Int, draw: (CGContext) -> Void) -> NSBitmapImageRep {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width) * scale,
        pixelsHigh: Int(height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: image)!.cgContext
    context.translateBy(x: 0, y: CGFloat(image.pixelsHigh))
    context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    draw(context)
    NSGraphicsContext.restoreGraphicsState()
    image.size = CGSize(width: width, height: height)
    return image
}

for scale in 1...2 {
    let rep = render(scale: scale, draw: background)
    let tiff = rep.representation(using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
    try tiff.write(to: output.appendingPathComponent("background-\(scale).tiff"))
}

// Regenerate the looping README guide with --guide. Never bake a second set
// of icons into the disk image. Finder needs to own the actual drop targets.
if CommandLine.arguments.contains("--guide") {
    let app = NSImage(contentsOfFile: "Resources/FlameIcon.icns")!
    let folder = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns")!
    let left = layout.appX, right = layout.applicationsX, y = layout.iconY
    let paper = NSImage(size: CGSize(width: width, height: height))
    paper.addRepresentation(render(scale: 2, draw: background))

    func icon(_ image: NSImage, x: CGFloat, y: CGFloat, scale: CGFloat = 1, opacity: CGFloat = 1) {
        let side = layout.iconSize * scale
        image.draw(in: NSRect(x: x - side/2, y: y - side/2, width: side, height: side),
                   from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true, hints: nil)
    }

    func cursor(_ context: CGContext, copying: Bool) {
        context.setLineWidth(1.4)
        context.setLineJoin(.round)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setFillColor(NSColor.black.cgColor)
        context.addLines(between: [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 20), CGPoint(x: 5, y: 15),
            CGPoint(x: 9, y: 24), CGPoint(x: 13, y: 22), CGPoint(x: 9, y: 14), CGPoint(x: 16, y: 14)])
        context.closePath()
        context.drawPath(using: .fillStroke)
        if copying {
            let badge = CGRect(x: 10, y: 10, width: 16, height: 16)
            context.setFillColor(NSColor(srgbRed: 0.12, green: 0.69, blue: 0.28, alpha: 1).cgColor)
            context.fillEllipse(in: badge)
            context.strokeEllipse(in: badge)
            context.strokeLineSegments(between: [CGPoint(x: 14, y: 18), CGPoint(x: 22, y: 18),
                                                 CGPoint(x: 18, y: 14), CGPoint(x: 18, y: 22)])
        }
    }

    func frame(_ context: CGContext, time: CGFloat) {
        func progress(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
            let t = min(1, max(0, (time - start) / (end - start)))
            return t * t * (3 - 2 * t)
        }
        let approach = 1 - progress(0, 0.45)
        let move = progress(0.65, 1.85)
        let drop = progress(1.95, 2.18)
        let pulse = sin(progress(1.94, 2.26) * .pi)
        let highlight = progress(1.53, 1.85) * (1 - drop)
        paper.draw(in: NSRect(x: 0, y: 0, width: width, height: height),
                   from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        let ink = NSColor(white: 0.12, alpha: 1)
        for (name, x) in [("Time Pocket", left), ("Applications", right)] {
            drawText(name, x: x, y: y + layout.iconSize/2 + 14, size: 13,
                     weight: .medium, color: ink)
        }
        icon(app, x: left, y: y, scale: 1 - 0.055 * sin(progress(0.45, 0.7) * .pi))
        NSColor.systemBlue.withAlphaComponent(highlight * 0.15).setFill()
        NSBezierPath(roundedRect: NSRect(x: right - 60, y: y - 60, width: 120, height: 120),
                     xRadius: 19, yRadius: 19).fill()
        icon(folder, x: right, y: y, scale: 1 + 0.075 * pulse)
        let x = left + (right - left) * move
        let dragY = y - 27 * sin(move * .pi)
        if time > 0.65 && drop < 1 {
            icon(app, x: x, y: dragY, scale: 0.84 - 0.4 * drop,
                 opacity: 0.82 * progress(0.65, 0.83) * (1 - drop))
        }
        context.saveGState()
        context.translateBy(x: x + 20 + 42 * approach, y: dragY + 14 + 56 * approach)
        context.setAlpha(progress(0, 0.16) * (1 - progress(2.12, 2.45)))
        cursor(context, copying: time > 0.68 && time < 1.95)
        context.restoreGState()
    }

    let frames = 50
    let url = output.appendingPathComponent("mac-install.gif")
    let gif = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, frames, nil)!
    CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for i in 0..<frames {
        try autoreleasepool {
            let rep = render(scale: 1) { frame($0, time: CGFloat(i) / 20) }
            let delay = i == 0 || i == frames - 1 ? 0.55 : 0.05
            let options = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
            CGImageDestinationAddImage(gif, rep.cgImage!, options as CFDictionary)
            if [0, 25, 38].contains(i) {
                try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("frame-\(i).png"))
            }
        }
    }
    precondition(CGImageDestinationFinalize(gif))
}
