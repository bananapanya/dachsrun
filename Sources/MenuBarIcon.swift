import AppKit

// The app icon's windswept profile and search field, in menu bar points.
let dachsMenuIcon: NSImage = {
    let image = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
        guard let c = NSGraphicsContext.current?.cgContext else { return false }
        c.setFillColor(CGColor(gray: 0, alpha: 1))
        c.move(to: CGPoint(x: 1, y: 5))
        c.addCurve(to: CGPoint(x: 9, y: 1), control1: CGPoint(x: 5, y: 6), control2: CGPoint(x: 5, y: 1))
        c.addCurve(to: CGPoint(x: 14.5, y: 4.5), control1: CGPoint(x: 12.5, y: 1), control2: CGPoint(x: 13, y: 2.5))
        c.addLine(to: CGPoint(x: 17.5, y: 5.5))
        c.addQuadCurve(to: CGPoint(x: 19.5, y: 6), control: CGPoint(x: 20, y: 4.5))
        c.addCurve(to: CGPoint(x: 14, y: 9.5), control1: CGPoint(x: 19.5, y: 8), control2: CGPoint(x: 17, y: 9.5))
        c.addLine(to: CGPoint(x: 12, y: 9.5))
        c.addLine(to: CGPoint(x: 11, y: 11))
        c.addLine(to: CGPoint(x: 3, y: 11))
        c.addCurve(to: CGPoint(x: 10, y: 4), control1: CGPoint(x: 7, y: 10), control2: CGPoint(x: 9, y: 7))
        c.addCurve(to: CGPoint(x: 0.5, y: 8), control1: CGPoint(x: 8, y: 9), control2: CGPoint(x: 4, y: 10.5))
        c.addQuadCurve(to: CGPoint(x: 6, y: 5.5), control: CGPoint(x: 4, y: 8))
        c.addQuadCurve(to: CGPoint(x: 1, y: 5), control: CGPoint(x: 3, y: 7))
        c.closePath()
        c.addEllipse(in: CGRect(x: 11, y: 4, width: 1.8, height: 1.8))
        c.fillPath(using: .evenOdd)

        c.addPath(CGPath(roundedRect: CGRect(x: 1, y: 12, width: 18, height: 5),
                         cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
        c.addRect(CGRect(x: 4, y: 13, width: 1.5, height: 3))
        c.fillPath(using: .evenOdd)
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "DachsRun"
    return image
}()
