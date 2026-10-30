import AppKit

/// Shared ring colors: the ring's base color under 60%, orange under 85%, red above.
enum Level {
    static let defaultBase = NSColor(srgbRed: 0.10, green: 0.50, blue: 0.22, alpha: 1)

    static func color(for percent: Double, base: NSColor = defaultBase) -> NSColor {
        switch percent {
        case ..<60: base
        case ..<85: NSColor(srgbRed: 0.80, green: 0.42, blue: 0.04, alpha: 1)
        default: NSColor(srgbRed: 0.70, green: 0.13, blue: 0.13, alpha: 1)
        }
    }
}

/// The base (low-usage) color of each ring, as hex strings so it can be saved and shared with the widget.
struct RingPalette: Codable, Equatable {
    static let defaultHex = "1A8038"
    /// Colors offered in settings: name and hex.
    static let swatches: [(name: String, hex: String)] = [
        ("Green", defaultHex), ("Blue", "1F6FD1"), ("Teal", "0F8A8A"), ("Purple", "7B3FC4"),
        ("Pink", "D1347F"), ("Gray", "6B7280"),
    ]

    var outer = defaultHex
    var inner = defaultHex

    var outerColor: NSColor { NSColor(hex: outer) }
    var innerColor: NSColor { NSColor(hex: inner) }
}

extension NSColor {
    convenience init(hex: String) {
        let value = UInt32(hex, radix: 16) ?? 0x1A8038
        self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
