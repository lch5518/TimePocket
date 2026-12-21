import XCTest
@testable import TimePocket

final class MenuBarLayoutTests: XCTestCase {
    private func layout(x: CGFloat, width: CGFloat, offset: CGFloat = 0,
                        visible: Bool = true, notch: Bool = true) -> MenuBarLayout {
        let screen = CGRect(x:offset,y:0,width:1512,height:982)
        let right = CGRect(x:offset+850,y:945,width:662,height:37)
        return MenuBarLayout(frame:CGRect(x:offset+x,y:949,width:width,height:29),
                             screen:screen, rightArea:notch ? right : nil, visible:visible)
    }

    func testCrowdedNotchDropsProjectThenHoursThenTime() {
        func title(_ n: CGFloat) -> String {
            let layout = layout(x:858 + n - 36, width:36)
            return MenuBarLayout.title(time:"00:01:11",project:"cactus",width:layout.availableWidth) {
                36 + CGFloat($0.count) * 7
            }
        }
        XCTAssertEqual(title(180)," cactus 00:01:11")
        XCTAssertEqual(title(110)," 00:01:11")
        XCTAssertEqual(title(85)," 01:11")
        XCTAssertEqual(title(55),"")
    }

    func testTitleDoesNotChangeTheMeasuredRightEdge() {
        let long = layout(x:812,width:126)
        let short = layout(x:902,width:36)
        XCTAssertFalse(long.canAnchor)
        XCTAssertTrue(short.canAnchor)
        XCTAssertEqual(long.availableWidth,short.availableWidth)
        XCTAssertEqual(short.availableWidth,80)
    }

    func testHiddenOrObscuredItemNeedsFallbackAnchor() {
        for situation in [layout(x:752,width:35),layout(x:-500,width:80),
                          layout(x:950,width:50,visible:false),layout(x:1513,width:35)] {
            XCTAssertFalse(situation.canAnchor)
            XCTAssertEqual(situation.availableWidth,0)
        }
        XCTAssertFalse(layout(x:840,width:50).canAnchor)
        XCTAssertTrue(layout(x:850,width:50).canAnchor)
    }

    func testSecondaryScreenUsesGlobalCoordinatesAndNoNotchKeepsTimer() {
        XCTAssertEqual(layout(x:875,width:48,offset:-1512).availableWidth,65)
        XCTAssertTrue(layout(x:875,width:48,offset:-1512).canAnchor)
        XCTAssertEqual(layout(x:830,width:100,notch:false).availableWidth,.infinity)
        XCTAssertTrue(layout(x:830,width:100,notch:false).canAnchor)
    }

    func testMacBookCameraEdgeWithHalfPointBoundary() {
        let layout = MenuBarLayout(frame:CGRect(x:872,y:949,width:32,height:33),
                                   screen:CGRect(x:0,y:0,width:1512,height:982),
                                   rightArea:CGRect(x:848.5,y:950,width:663.5,height:32),visible:true)
        XCTAssertTrue(layout.canAnchor)
        XCTAssertEqual(layout.availableWidth,47.5)
        XCTAssertEqual(MenuBarLayout.title(time:"00:01:11",project:nil,width:layout.availableWidth) {
            36 + CGFloat($0.count) * 7
        },"")
    }

    func testOneHourCannotBeTruncatedAndCountdownIsPreserved() {
        func label(_ value:String, width:CGFloat) -> String {
            MenuBarLayout.title(time:value,project:nil,width:width) { CGFloat($0.count) }
        }
        XCTAssertEqual(label("01:01:30",width:6),"")
        XCTAssertEqual(label("25:00",width:6)," 25:00")
        XCTAssertEqual(label("01:01:30",width:9)," 01:01:30")
        XCTAssertEqual(label("25:00",width:0),"")
        XCTAssertEqual(label("",width:100),"")
    }
}

extension MenuBarLayoutTests {
    func testClickedButtonWinsOverConservativeNotchEstimate() {
        let nearNotch = layout(x: 840, width: 50, visible: false)
        XCTAssertFalse(nearNotch.canPresent(at: nil))
        XCTAssertTrue(nearNotch.canPresent(at: CGPoint(x: 866, y: 965)))
        XCTAssertFalse(nearNotch.canPresent(at: CGPoint(x: -344, y: 965)))
    }

    func testHiddenItemUsesTopEdgeOnCorrectScreen() {
        let screen = CGRect(x: -1512, y: 50, width: 1512, height: 982)
        let visible = CGRect(x: -1512, y: 120, width: 1512, height: 875)
        let frame = MenuBarLayout.anchorFrame(screen: screen, visible: visible, barHeight: 24, click: nil)
        XCTAssertEqual(frame.minY, 995)
        XCTAssertEqual(frame.midX, -48)
        let clicked = MenuBarLayout.anchorFrame(screen: screen, visible: screen, barHeight: 24,
                                                click: CGPoint(x: -250, y: 1022))
        XCTAssertEqual(clicked.midX, -250)
        XCTAssertEqual(clicked.minY, 1008)
    }
}
