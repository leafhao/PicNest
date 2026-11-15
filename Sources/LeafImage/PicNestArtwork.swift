import AppKit

/// Shared vector artwork for the app icon, in-app brand and menu-bar template.
enum PicNestArtwork {
    static let menuImage: NSImage = image(size: 18, template: true)

    static func image(size: CGFloat, template: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            draw(in: rect, template: template)
            return true
        }
        image.isTemplate = template
        image.accessibilityDescription = "PicNest"
        return image
    }

    static func draw(in rect: NSRect, template: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let transform = NSAffineTransform(); transform.translateX(by: rect.minX, yBy: rect.minY)
        transform.scaleX(by: rect.width / 100, yBy: rect.height / 100); transform.concat()
        let forest = NSColor(calibratedRed: 0.09, green: 0.32, blue: 0.26, alpha: 1)
        if !template {
            NSColor(calibratedRed: 0.80, green: 0.92, blue: 0.85, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 6, y: 6, width: 88, height: 88), xRadius: 20, yRadius: 20).fill()
        }
        let card = NSBezierPath(roundedRect: NSRect(x: 27, y: 38, width: 46, height: 40), xRadius: 6, yRadius: 6)
        if template {
            NSColor.black.setStroke(); card.lineWidth = 6; card.stroke()
        } else {
            NSColor.white.setFill(); card.fill()
        }
        (template ? NSColor.black : forest).setFill()
        NSBezierPath(ovalIn: NSRect(x: 57, y: 64, width: 7, height: 7)).fill()
        let hill = NSBezierPath()
        hill.move(to: NSPoint(x: 35, y: 46))
        hill.line(to: NSPoint(x: 46, y: 60))
        hill.line(to: NSPoint(x: 62, y: 46))
        if template {
            NSColor.black.setStroke(); hill.lineWidth = 5; hill.lineCapStyle = .round; hill.lineJoinStyle = .round; hill.stroke()
        } else {
            hill.close(); hill.fill()
        }
        // One clean curve suggests a nest without adding layers or a pedestal.
        let nest = NSBezierPath(); nest.lineWidth = 6; nest.lineCapStyle = .round
        nest.move(to: NSPoint(x: 25, y: 31))
        nest.curve(to: NSPoint(x: 75, y: 31), controlPoint1: NSPoint(x: 38, y: 20), controlPoint2: NSPoint(x: 62, y: 20))
        (template ? NSColor.black : forest).setStroke(); nest.stroke()
    }
}
