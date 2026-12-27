import AppKit
import CoreGraphics

/// Vector version of Brand/soundshare.svg; the transparent form is a menu-bar template.
enum SoundShareMark {
    static let appIconImage: NSImage = {
        guard let url = Bundle.main.url(forResource: "SoundShareIcon", withExtension: "icns"),
              let image = NSImage(contentsOf: url) else { return menuBarImage }
        return image
    }()

    static func draw(in context: CGContext, background: Bool) {
        context.saveGState()
        if background {
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: 224, cornerHeight: 224, transform: nil))
            context.fillPath()
        }
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(48); context.setLineCap(.round)
        context.addArc(center: CGPoint(x: 512, y: 560), radius: 300, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        context.strokePath()
        context.setFillColor(NSColor.white.cgColor)
        for x in [172, 768] {
            context.addPath(CGPath(roundedRect: CGRect(x: x, y: 520, width: 84, height: 190), cornerWidth: 42, cornerHeight: 42, transform: nil))
            context.fillPath()
        }
        context.addEllipse(in: CGRect(x: 282, y: 460, width: 300, height: 300))
        context.addEllipse(in: CGRect(x: 442, y: 460, width: 300, height: 300))
        context.drawPath(using: .eoFill)
        if background { context.setStrokeColor(NSColor.black.cgColor) }
        else { context.setBlendMode(.clear) }
        context.setLineWidth(18); context.setLineCap(.round)
        context.move(to: CGPoint(x: 335, y: 590))
        context.addQuadCurve(to: CGPoint(x: 389, y: 590), control: CGPoint(x: 362, y: 620))
        context.move(to: CGPoint(x: 635, y: 590))
        context.addQuadCurve(to: CGPoint(x: 689, y: 590), control: CGPoint(x: 662, y: 620))
        context.strokePath()
        context.restoreGState()
    }

    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: true) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.saveGState()
            // The SVG includes generous padding for an app icon. Crop that padding
            // for the status bar so the mark is legible at menu-bar size.
            let scale = min(rect.width / 750, rect.height / 650)
            cg.translateBy(x: rect.midX - 512 * scale, y: rect.midY - 500 * scale)
            cg.scaleBy(x: scale, y: scale)
            draw(in: cg, background: false)
            cg.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "SoundShare"
        return image
    }()
}
