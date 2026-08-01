import SwiftUI

/// Полоса перемотки в духе плеера iOS 26: тонкая капсула, которая при захвате
/// вырастает и слегка расширяется по краям.
///
/// Во время перетаскивания время ведёт сам компонент, а `seek` уходит только на
/// отпускании — иначе сеть захлебнётся запросами диапазонов.
struct ScrubBar: View {

    let elapsed: TimeInterval
    let duration: TimeInterval
    let onScrubbingChanged: (Bool) -> Void
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var dragProgress: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard duration > 0 else { return 0 }
        return isDragging ? dragProgress : min(1, max(0, elapsed / duration))
    }

    private var displayedElapsed: TimeInterval {
        isDragging ? dragProgress * duration : elapsed
    }

    private var barHeight: CGFloat {
        isDragging ? 12 : 7
    }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.2))

                    Capsule()
                        .fill(.white.opacity(0.85))
                        .frame(width: max(barHeight, proxy.size.width * progress))
                }
                .frame(height: barHeight)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(dragGesture(width: proxy.size.width))
            }
            .frame(height: 22)
            .animation(reduceMotion ? Motion.gentle : Motion.snappy, value: isDragging)

            HStack {
                Text(TimeFormatter.clock(seconds: displayedElapsed))
                Spacer()
                Text(TimeFormatter.remaining(elapsed: displayedElapsed, duration: duration))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.white.opacity(0.55))
            .contentTransition(.numericText())
        }
        .sensoryFeedback(.selection, trigger: isDragging)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Позиция воспроизведения"))
        .accessibilityValue(TimeFormatter.clock(seconds: displayedElapsed))
        .accessibilityAdjustableAction { direction in
            guard duration > 0 else { return }
            let step: TimeInterval = 15
            switch direction {
            case .increment:
                onSeek(min(duration, elapsed + step))
            case .decrement:
                onSeek(max(0, elapsed - step))
            @unknown default:
                break
            }
        }
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard duration > 0, width > 0 else { return }
                if !isDragging {
                    isDragging = true
                    onScrubbingChanged(true)
                }
                dragProgress = min(1, max(0, value.location.x / width))
            }
            .onEnded { _ in
                guard duration > 0 else {
                    isDragging = false
                    onScrubbingChanged(false)
                    return
                }
                onSeek(dragProgress * duration)
                isDragging = false
                onScrubbingChanged(false)
            }
    }
}
