import AppKit

/// Menu bar icon: two concentric progress rings. Outer = 5-hour limit, inner = weekly limit.
/// Colored by level (green, orange, red). Not a template image, so the track is a translucent gray
/// that reads on both light and dark menu bars.
enum RingIcon {
    /// `alert` adds a small red dot in the top right corner, for when an account is near its limit.
    static func image(outer: Double?, inner: Double?, palette: RingPalette = RingPalette(), alert: Bool = false) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            drawRing(center: center, radius: 7.5, fraction: outer, base: palette.outerColor)
            drawRing(center: center, radius: 4.0, fraction: inner, base: palette.innerColor)
            if alert {
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: NSRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 6, height: 6)).fill()
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func drawRing(center: NSPoint, radius: CGFloat, fraction: Double?, base: NSColor) {
        let width: CGFloat = 2
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = width
        NSColor.gray.withAlphaComponent(0.4).setStroke()
        track.stroke()

        guard let fraction else { return }
        let clamped = min(max(fraction, 0), 100) / 100
        guard clamped > 0 else { return }
        // Start at 12 o'clock, fill clockwise.
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: 90,
                      endAngle: 90 - 360 * clamped, clockwise: true)
        arc.lineWidth = width
        arc.lineCapStyle = .round
        Level.color(for: clamped * 100, base: base).setStroke()
        arc.stroke()
    }
}
