import AppKit
import Foundation

// Use the exact same Flame mark as the menu bar. Render each icon size natively.
@main
struct AppIconGenerator {
    static func main() throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1])
        let flame = MenuBarIcon.flamePath()
        let bounds = flame.boundingBoxOfPath
        for dimension in [16,32,128,256,512] {
            for scale in [1,2] {
                let side = dimension * scale
                let buffer = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:buffer)
                let context = NSGraphicsContext.current!.cgContext
                let s = CGFloat(side)/1024
                context.scaleBy(x:s,y:s)
                context.setAllowsAntialiasing(true)

                let base = NSBezierPath(roundedRect:CGRect(x:100,y:100,width:824,height:824),xRadius:190,yRadius:190)
                NSGradient(starting:NSColor(srgbRed:0.20,green:0.20,blue:0.23,alpha:1),ending:NSColor(srgbRed:0.10,green:0.10,blue:0.12,alpha:1))!.draw(in:base,angle:-90)

                // The menu-bar path uses a flipped coordinate system.
                context.saveGState()
                let markScale = 552 / bounds.height
                context.translateBy(x:512,y:512)
                context.scaleBy(x:markScale,y:-markScale)
                context.translateBy(x:-bounds.midX,y:-bounds.midY)
                context.setFillColor(NSColor(srgbRed:1,green:0.49,blue:0.05,alpha:1).cgColor)
                context.addPath(flame)
                context.fillPath(using:.evenOdd)
                context.restoreGState()
                NSGraphicsContext.restoreGraphicsState()

                let filename = "icon_\(dimension)x\(dimension)" + (scale == 2 ? "@2x" : "") + ".png"
                try buffer.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent(filename))
            }
        }
    }
}
