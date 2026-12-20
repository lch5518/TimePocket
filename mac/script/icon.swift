import AppKit
import Foundation

// Original pocket-shaped clock. Render each size at its native scale.
let root = URL(fileURLWithPath:CommandLine.arguments[1])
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
        NSGradient(starting:NSColor(srgbRed:0.24,green:0.23,blue:0.28,alpha:1),ending:NSColor(srgbRed:0.08,green:0.08,blue:0.11,alpha:1))!.draw(in:base, angle:-90)
        NSColor.white.withAlphaComponent(0.2).setStroke()
        base.lineWidth = 4; base.stroke()
        let arc = NSBezierPath()
        arc.appendArc(withCenter:CGPoint(x:512,y:535),radius:224,startAngle:162,endAngle:18,clockwise:true)
        arc.lineWidth = 60; arc.lineCapStyle = .round
        NSColor(srgbRed:1,green:0.95,blue:0.84,alpha:1).setStroke()
        arc.stroke()
        let hands = NSBezierPath()
        hands.move(to:CGPoint(x:512,y:669))
        hands.line(to:CGPoint(x:512,y:535))
        hands.line(to:CGPoint(x:622,y:593))
        hands.lineCapStyle = .round; hands.lineJoinStyle = .round; hands.lineWidth = 49; hands.stroke()
        let pocket = NSBezierPath()
        pocket.move(to:CGPoint(x:254,y:478))
        pocket.curve(to:CGPoint(x:770,y:478),controlPoint1:CGPoint(x:420,y:425),controlPoint2:CGPoint(x:604,y:425))
        pocket.curve(to:CGPoint(x:512,y:237),controlPoint1:CGPoint(x:770,y:343),controlPoint2:CGPoint(x:646,y:265))
        pocket.curve(to:CGPoint(x:254,y:478),controlPoint1:CGPoint(x:378,y:265),controlPoint2:CGPoint(x:254,y:343))
        pocket.close()
        NSGradient(starting:NSColor(srgbRed:1,green:0.78,blue:0.38,alpha:1),ending:NSColor(srgbRed:1,green:0.46,blue:0.08,alpha:1))!.draw(in:pocket,angle:-90)
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(dimension)x\(dimension)" + (scale == 2 ? "@2x" : "") + ".png"
        try buffer.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent(filename))
    }
}
