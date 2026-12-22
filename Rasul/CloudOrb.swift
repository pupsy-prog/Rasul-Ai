import SwiftUI

struct CloudOrb: View {
    var size: CGFloat = 64

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.05, green: 0.50, blue: 0.42),
                             Color(red: 0.30, green: 0.85, blue: 0.62)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                cloud(0.62, x: CGFloat(sin(t * 0.8) * 0.20), y: -0.10, a: 0.95)
                cloud(0.42, x: CGFloat(cos(t * 0.6 + 1.0) * 0.26), y: 0.16, a: 0.80)
                cloud(0.32, x: CGFloat(sin(t * 1.1 + 2.0) * 0.24), y: -0.26, a: 0.70)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5))
            .shadow(color: Color.green.opacity(0.45), radius: size * 0.22)
            .scaleEffect(1 + 0.04 * CGFloat(sin(t * 2)))
        }
        .frame(width: size * 1.1, height: size * 1.1)
    }

    private func cloud(_ scale: CGFloat, x: CGFloat, y: CGFloat, a: Double) -> some View {
        Image(systemName: "cloud.fill")
            .font(.system(size: size * scale))
            .foregroundStyle(Color.white.opacity(a))
            .offset(x: size * x, y: size * y)
    }
}
