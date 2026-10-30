import SwiftUI

func levelColor(_ percent: Double, base: NSColor = Level.defaultBase) -> Color { Color(nsColor: Level.color(for: percent, base: base)) }

struct RingsView: View {
    var outer: Double?
    var inner: Double?
    var palette = RingPalette()
    /// Where an even pace would be right now for each ring. Draws a small tick there.
    var outerPace: Double?
    var innerPace: Double?
    /// Glow slowly when a ring is at 85% or more.
    var pulses = false
    var lineWidth: CGFloat = 10
    var gap: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

    var body: some View {
        ZStack {
            ring(outer, pace: outerPace, inset: 0, base: palette.outerColor)
            ring(inner, pace: innerPace, inset: lineWidth + gap, base: palette.innerColor)
        }
        .onAppear {
            guard pulses, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private func ring(_ percent: Double?, pace: Double?, inset: CGFloat, base: NSColor) -> some View {
        let hot = pulses && (percent ?? 0) >= 85
        return ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            if let percent, percent > 0 {
                Circle()
                    .trim(from: 0, to: min(percent, 100) / 100)
                    .stroke(levelColor(percent, base: base), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: hot ? Color.red.opacity(glow ? 0.7 : 0) : .clear, radius: glow ? 7 : 0)
            }
            if let pace { paceTick(pace) }
        }
        .padding(inset + lineWidth / 2)
    }

    /// A short mark across the ring at the given percent of the way around.
    private func paceTick(_ pace: Double) -> some View {
        let height = lineWidth + 6
        return Color.clear
            .overlay(alignment: .top) {
                Capsule().fill(Color.primary)
                    .frame(width: 3.5, height: height)
                    .background(Capsule().fill(Color(nsColor: .windowBackgroundColor)).padding(-1.5))
                    .offset(y: -height / 2)
            }
            .rotationEffect(.degrees(min(max(pace, 0), 100) / 100 * 360))
    }
}
