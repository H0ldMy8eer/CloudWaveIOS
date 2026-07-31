import SwiftUI

/// Три столбика, отмечающие играющий трек в списке.
///
/// Рисуется в `Canvas` внутри `TimelineView`: столбики двигаются без хранения
/// состояния и без перерисовки всего ряда.
struct EqualizerBars: View {

    var isAnimating: Bool
    var barCount: Int = 3
    var color: Color = .accentColor

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let phases: [Double] = [0, 0.45, 0.85, 0.2, 0.62]

    var body: some View {
        Group {
            if reduceMotion || !isAnimating {
                staticBars
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    Canvas { context, size in
                        draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .frame(width: 14, height: 14)
        .accessibilityHidden(true)
    }

    /// На паузе и при выключенном движении столбики просто замирают.
    private var staticBars: some View {
        Canvas { context, size in
            draw(in: &context, size: size, time: nil)
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval?) {
        let count = max(1, barCount)
        let spacing = size.width * 0.18
        let barWidth = (size.width - spacing * CGFloat(count - 1)) / CGFloat(count)

        for index in 0..<count {
            let fraction: Double
            if let time {
                let phase = phases[index % phases.count]
                fraction = 0.35 + 0.65 * abs(sin(time * 3.1 + phase * .pi * 2))
            } else {
                fraction = 0.35
            }

            let height = size.height * fraction
            let x = CGFloat(index) * (barWidth + spacing)
            let rect = CGRect(x: x, y: size.height - height, width: barWidth, height: height)
            context.fill(
                Path(roundedRect: rect, cornerRadius: barWidth / 2),
                with: .color(color)
            )
        }
    }
}

#if DEBUG
#Preview("Эквалайзер") {
    HStack(spacing: 24) {
        EqualizerBars(isAnimating: true)
        EqualizerBars(isAnimating: false)
    }
    .padding()
}
#endif
