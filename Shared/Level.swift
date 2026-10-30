import AppKit

/// Shared ring colors: green under 60%, orange under 85%, red above.
enum Level {
    static func color(for percent: Double) -> NSColor {
        switch percent {
        case ..<60: NSColor(srgbRed: 0.10, green: 0.50, blue: 0.22, alpha: 1)
        case ..<85: NSColor(srgbRed: 0.80, green: 0.42, blue: 0.04, alpha: 1)
        default: NSColor(srgbRed: 0.70, green: 0.13, blue: 0.13, alpha: 1)
        }
    }
}
