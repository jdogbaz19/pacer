import SwiftUI

func levelColor(_ percent: Double, base: NSColor = Level.defaultBase) -> Color { Color(nsColor: Level.color(for: percent, base: base)) }

struct RingsView: View {
    var outer: Double?
    var inner: Double?
    var palette = RingPalette()

    var body: some View {
        ZStack {
            ring(outer, inset: 0, base: palette.outerColor)
            ring(inner, inset: 18, base: palette.innerColor)
        }
    }

    private func ring(_ percent: Double?, inset: CGFloat, base: NSColor) -> some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 10)
            if let percent, percent > 0 {
                Circle()
                    .trim(from: 0, to: min(percent, 100) / 100)
                    .stroke(levelColor(percent, base: base), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(inset + 5)
    }
}
