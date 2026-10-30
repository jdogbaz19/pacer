import SwiftUI

func levelColor(_ percent: Double) -> Color { Color(nsColor: Level.color(for: percent)) }

struct RingsView: View {
    var outer: Double?
    var inner: Double?

    var body: some View {
        ZStack {
            ring(outer, inset: 0)
            ring(inner, inset: 18)
        }
    }

    private func ring(_ percent: Double?, inset: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 10)
            if let percent, percent > 0 {
                Circle()
                    .trim(from: 0, to: min(percent, 100) / 100)
                    .stroke(levelColor(percent), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(inset + 5)
    }
}
