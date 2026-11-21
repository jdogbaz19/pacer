import AppKit

/// Menu bar icon: two concentric progress rings. Outer = 5-hour limit, inner = weekly limit.
/// Colored by level (green, orange, red). Not a template image, so the track is a translucent gray
/// that reads on both light and dark menu bars.
enum RingIcon {
    /// One ring pair: outer = 5-hour limit, inner = weekly limit, in the service's colors.
    struct Pair {
        var outer: Double?
        var inner: Double?
        var palette = RingPalette()
        /// A small colored bar under the pair, to tell several pairs apart. Nil draws the plain rings.
        var tag: NSColor?
    }

    /// `alert` adds a small red dot in the top right corner, for when an account is near its limit.
    static func image(outer: Double?, inner: Double?, palette: RingPalette = RingPalette(), alert: Bool = false) -> NSImage {
        image(pairs: [Pair(outer: outer, inner: inner, palette: palette)], alert: alert)
    }

    /// One ring pair per entry, side by side (e.g. one per Gemini model group or Claude account). When any pair has a
    /// tag the rings shrink a little to make room for it under each pair.
    static func image(pairs: [Pair], alert: Bool = false) -> NSImage {
        let tagged = pairs.contains { $0.tag != nil }
        let side: CGFloat = tagged ? 16 : 18, gap: CGFloat = 3
        let scale = side / 18
        let height: CGFloat = tagged ? 22 : side
        let count = max(pairs.count, 1)
        let size = NSSize(width: side * CGFloat(count) + gap * CGFloat(count - 1), height: height)
        let image = NSImage(size: size, flipped: false) { rect in
            let centerY = tagged ? height - side / 2 - 0.5 : rect.midY
            for (index, pair) in pairs.enumerated() {
                let center = NSPoint(x: CGFloat(index) * (side + gap) + side / 2, y: centerY)
                drawRing(center: center, radius: 7.5 * scale, width: 2 * scale, fraction: pair.outer, base: pair.palette.outerColor)
                drawRing(center: center, radius: 4.0 * scale, width: 2 * scale, fraction: pair.inner, base: pair.palette.innerColor)
                if let tag = pair.tag {
                    let bar = NSRect(x: center.x - 4.5, y: 0.5, width: 9, height: 3)
                    tag.setFill()
                    NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
                }
            }
            if alert {
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: NSRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 6, height: 6)).fill()
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func drawRing(center: NSPoint, radius: CGFloat, width: CGFloat = 2, fraction: Double?, base: NSColor) {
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
