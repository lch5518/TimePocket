import AppKit

enum MenuBarIcon: Equatable {
    case flame, active, rest, ready, review

    init(running: Bool?, needsReview: Bool, resting: Bool = false, ready: Bool = false) {
        if needsReview { self = .review }
        else if ready { self = .ready }
        else if resting { self = .rest }
        else { self = running == true ? .active : .flame }
    }

    // Design/TimePocket-Menu-Icons.html, option 05. Coordinates use the SVG's
    // 20 × 20 viewBox. The lower-left elliptical arc is a cubic Bézier.
    static func flamePath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 11.4, y: 0.75))
        p.addCurve(to: CGPoint(x: 2.9, y: 12.45),
                   control1: CGPoint(x: 11, y: 5), control2: CGPoint(x: 2.9, y: 6.4))
        p.addCurve(to: CGPoint(x: 9.95, y: 19.1),
                   control1: CGPoint(x: 3.0114, y: 16.1548), control2: CGPoint(x: 6.1354, y: 19.1016))
        p.addCurve(to: CGPoint(x: 16.5, y: 7.9),
                   control1: CGPoint(x: 15.8, y: 19.1), control2: CGPoint(x: 18.95, y: 12.9))
        p.addQuadCurve(to: CGPoint(x: 13.57, y: 10.55), control: CGPoint(x: 15.38, y: 10.25))
        p.addCurve(to: CGPoint(x: 11.4, y: 0.75),
                   control1: CGPoint(x: 15.07, y: 6.6), control2: CGPoint(x: 14.4, y: 3.54))
        p.closeSubpath()

        p.move(to: CGPoint(x: 9.88, y: 9.6))
        p.addCurve(to: CGPoint(x: 7.13, y: 14.81),
                   control1: CGPoint(x: 8.4, y: 11.13), control2: CGPoint(x: 7.13, y: 13.12))
        p.addCurve(to: CGPoint(x: 12.65, y: 14.81),
                   control1: CGPoint(x: 7.13, y: 18.17), control2: CGPoint(x: 12.65, y: 18.17))
        p.addCurve(to: CGPoint(x: 9.88, y: 9.6),
                   control1: CGPoint(x: 12.65, y: 12.73), control2: CGPoint(x: 10.03, y: 11.55))
        p.closeSubpath()
        return p
    }

    func image() -> NSImage {
        let symbols: [Self:String] = [.review:"exclamationmark.triangle", .rest:"cup.and.saucer.fill", .ready:"checkmark.circle"]
        if let symbol = symbols[self],
           let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium)) {
            image.isTemplate = true
            return image
        }

        let ink = self == .active ? NSColor(srgbRed: 1, green: 0.49, blue: 0.05, alpha: 1) : .black
        let size = NSSize(width: 16, height: 16)
        let path = Self.flamePath()
        let icon = NSImage(size: size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            context.setFillColor(ink.cgColor)
            context.scaleBy(x: 0.8, y: 0.8)
            context.addPath(path)
            context.fillPath(using: .evenOdd)
            context.restoreGState()
            return true
        }
        icon.isTemplate = self != .active
        return icon
    }
}
