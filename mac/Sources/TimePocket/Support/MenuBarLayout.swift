import AppKit

/// Global screen coordinates. Status items grow left from their right edge.
/// A hidden status item can still report isVisible, so check the actual frame.
struct MenuBarLayout {
    let frame: CGRect
    let screen: CGRect
    let rightArea: CGRect?
    let visible: Bool

    var canAnchor: Bool {
        guard visible, !frame.isEmpty, screen.contains(frame) else { return false }
        guard let rightArea, !rightArea.isEmpty else { return true }
        return frame.minX >= rightArea.minX && frame.maxX <= rightArea.maxX
    }

    func canPresent(at click: CGPoint?) -> Bool {
        guard let click else { return canAnchor }
        return !frame.isEmpty && screen.intersects(frame) && frame.insetBy(dx: -3, dy: -3).contains(click)
    }

    static func anchorFrame(screen: CGRect, visible: CGRect, barHeight: CGFloat, click: CGPoint?) -> CGRect {
        let x = min(max(click?.x ?? visible.maxX - 48, visible.minX + 1), visible.maxX - 1)
        let bottom = min(visible.maxY, screen.maxY - barHeight)
        return CGRect(x: x - 1, y: bottom, width: 2, height: 2)
    }

    var availableWidth: CGFloat {
        guard visible, !frame.isEmpty, screen.intersects(frame), frame.maxX <= screen.maxX else { return 0 }
        guard let rightArea, !rightArea.isEmpty else { return .infinity }
        // Leave room for the rounded corner next to the camera housing.
        return max(0, min(rightArea.maxX, frame.maxX) - rightArea.minX - 8)
    }

    static func title(time: String, project: String?, width: CGFloat,
                      measure: (String) -> CGFloat) -> String {
        guard !time.isEmpty, width > 0 else { return "" }
        if let project {
            let full = " " + project + " " + time
            if measure(full) <= width { return full }
        }
        if measure(" " + time) <= width { return " " + time }
        // Drop a zero hour only. "01:15:30" must never look like 15 minutes.
        if time.hasPrefix("00:"), time.count == 8 {
            let short = " " + time.dropFirst(3)
            if measure(short) <= width { return short }
        }
        return ""
    }

    @MainActor static func current(for button: NSStatusBarButton) -> Self? {
        guard let window = button.window, let screen = window.screen else { return nil }
        // The menu bar hosts the button separately. The local window can report
        // occlusion even for an on-screen item. Overflow items have no screen.
        return Self(frame:window.frame, screen:screen.frame, rightArea:screen.auxiliaryTopRightArea,
                    visible:window.isVisible)
    }
}
