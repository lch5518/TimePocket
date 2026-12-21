import AppKit
import XCTest
@testable import TimePocket

final class MenuBarIconTests: XCTestCase {
    func testOnlyRunningUsesOrangeAndReviewTakesPrecedence() {
        XCTAssertEqual(MenuBarIcon(running:nil, needsReview:false), .flame)
        XCTAssertEqual(MenuBarIcon(running:true, needsReview:false), .active)
        XCTAssertEqual(MenuBarIcon(running:false, needsReview:false), .flame)
        XCTAssertEqual(MenuBarIcon(running:false, needsReview:true), .review)
        XCTAssertEqual(MenuBarIcon(running:true, needsReview:true), .review)
    }

    func testRunningFlameActuallyDrawsOrange() throws {
        // AppKit's TIFF export can use the display profile. Sample an explicit sRGB surface.
        let context = try XCTUnwrap(CGContext(data:nil, width:32, height:32, bitsPerComponent:8,
            bytesPerRow:128, space:CGColorSpace(name:CGColorSpace.sRGB)!,
            bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext:context,flipped:false)
        MenuBarIcon.active.image().draw(in:CGRect(x:0,y:0,width:32,height:32))
        let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to:UInt8.self)
        let i = 11 * context.bytesPerRow + 16 * 4
        XCTAssertEqual(Int(pixels[i]),255,accuracy:2)
        XCTAssertEqual(Int(pixels[i+1]),125,accuracy:2)
        XCTAssertEqual(Int(pixels[i+2]),13,accuracy:2)
        XCTAssertEqual(Int(pixels[i+3]),255,accuracy:2)
    }

    func testTransparentCutoutAndSize() {
        let path = MenuBarIcon.flamePath()
        XCTAssertTrue(path.contains(CGPoint(x:10,y:7), using:.evenOdd))
        XCTAssertFalse(path.contains(CGPoint(x:10,y:14), using:.evenOdd))
        XCTAssertFalse(path.contains(CGPoint(x:2,y:2), using:.evenOdd))
        let flame = MenuBarIcon.flame.image()
        let active = MenuBarIcon.active.image()
        XCTAssertFalse(active.isTemplate)
        XCTAssertEqual(active.size, flame.size)
        XCTAssertEqual(MenuBarIcon(running:nil,needsReview:false,resting:true), .rest)
        XCTAssertEqual(MenuBarIcon(running:nil,needsReview:false,resting:true,ready:true), .ready)
        XCTAssertTrue(MenuBarIcon.ready.image().isTemplate && MenuBarIcon.rest.image().isTemplate)
        XCTAssertTrue(flame.isTemplate)
        XCTAssertEqual(flame.size, NSSize(width:16,height:16))
    }

    func testPausedAndIdleUseIdenticalTemplateWithoutPauseBars() {
        let paused = MenuBarIcon(running:false, needsReview:false)
        let idle = MenuBarIcon(running:nil, needsReview:false)
        XCTAssertEqual(paused, idle)
        XCTAssertTrue(paused.image().isTemplate)
        XCTAssertEqual(paused.image().size, NSSize(width:16,height:16))
    }
}

extension MenuBarIconTests {
    func testStackedFlamesRespectRunningCountAndNotchWidth() {
        for count in 0...5 {
            let icon = MenuBarIcon(running: count > 0, needsReview: false, runningCount: count)
            XCTAssertEqual(icon, count == 0 ? .flame : count == 1 ? .active : .parallel)
        }
        XCTAssertEqual(MenuBarIcon(running: true, needsReview: true, runningCount: 3), .review)
        let stacked = MenuBarIcon.parallel.image()
        XCTAssertFalse(stacked.isTemplate)
        XCTAssertEqual(stacked.size, MenuBarIcon.active.image().size)
        XCTAssertNotEqual(stacked.tiffRepresentation, MenuBarIcon.active.image().tiffRepresentation)
    }
}
