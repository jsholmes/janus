import AppKit
import SwiftUI

/// Renders the custom Janus doorway / twin-profile emblem for the menu bar and UI.
enum JanusBranding {
    static func menuBarImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setStroke()
            NSColor.labelColor.setFill()

            // Outer Roman arch gateway
            let arch = NSBezierPath()
            arch.lineWidth = 1.6
            arch.lineCapStyle = .round
            arch.lineJoinStyle = .round

            let leftX: CGFloat = 3.0
            let rightX: CGFloat = 15.0
            let bottomY: CGFloat = 2.5
            let springY: CGFloat = 10.0
            let center = NSPoint(x: 9.0, y: springY)
            let radius: CGFloat = 6.0

            arch.move(to: NSPoint(x: leftX, y: bottomY))
            arch.line(to: NSPoint(x: leftX, y: springY))
            arch.appendArc(withCenter: center, radius: radius, startAngle: 180, endAngle: 0, clockwise: true)
            arch.line(to: NSPoint(x: rightX, y: bottomY))
            arch.stroke()

            // Center threshold pillar dividing the two faces/realms
            let pillar = NSBezierPath()
            pillar.lineWidth = 1.4
            pillar.lineCapStyle = .round
            pillar.move(to: NSPoint(x: 9.0, y: bottomY))
            pillar.line(to: NSPoint(x: 9.0, y: 15.2))
            pillar.stroke()

            // Left & right directional chevrons (Janus looking both ways)
            let chevrons = NSBezierPath()
            chevrons.lineWidth = 1.35
            chevrons.lineCapStyle = .round
            chevrons.lineJoinStyle = .round

            // Left arrow
            chevrons.move(to: NSPoint(x: 7.1, y: 10.2))
            chevrons.line(to: NSPoint(x: 5.2, y: 8.3))
            chevrons.line(to: NSPoint(x: 7.1, y: 6.4))

            // Right arrow
            chevrons.move(to: NSPoint(x: 10.9, y: 10.2))
            chevrons.line(to: NSPoint(x: 12.8, y: 8.3))
            chevrons.line(to: NSPoint(x: 10.9, y: 6.4))
            chevrons.stroke()

            // Base threshold line
            let base = NSBezierPath()
            base.lineWidth = 1.5
            base.lineCapStyle = .round
            base.move(to: NSPoint(x: 1.8, y: bottomY))
            base.line(to: NSPoint(x: 16.2, y: bottomY))
            base.stroke()

            return true
        }
        image.isTemplate = true
        return image
    }
}

struct JanusMarkView: View {
    var size: CGFloat = 16

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let scale = min(w, h) / 18.0

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * scale, y: (18.0 - y) * scale)
            }

            var arch = Path()
            arch.move(to: pt(3.0, 2.5))
            arch.addLine(to: pt(3.0, 10.0))
            arch.addArc(
                center: pt(9.0, 10.0),
                radius: 6.0 * scale,
                startAngle: .degrees(180),
                endAngle: .degrees(0),
                clockwise: false
            )
            arch.addLine(to: pt(15.0, 2.5))

            var pillar = Path()
            pillar.move(to: pt(9.0, 2.5))
            pillar.addLine(to: pt(9.0, 15.5))

            var base = Path()
            base.move(to: pt(1.8, 2.5))
            base.addLine(to: pt(16.2, 2.5))

            var arrows = Path()
            arrows.move(to: pt(7.0, 10.2))
            arrows.addLine(to: pt(5.1, 8.3))
            arrows.addLine(to: pt(7.0, 6.4))
            arrows.move(to: pt(11.0, 10.2))
            arrows.addLine(to: pt(12.9, 8.3))
            arrows.addLine(to: pt(11.0, 6.4))

            let strokeStyle = StrokeStyle(lineWidth: 1.5 * scale, lineCap: .round, lineJoin: .round)
            context.stroke(arch, with: .foreground, style: strokeStyle)
            context.stroke(pillar, with: .foreground, style: StrokeStyle(lineWidth: 1.3 * scale, lineCap: .round))
            context.stroke(base, with: .foreground, style: strokeStyle)
            context.stroke(arrows, with: .foreground, style: StrokeStyle(lineWidth: 1.3 * scale, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
    }
}
