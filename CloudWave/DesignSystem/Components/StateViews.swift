import SwiftUI

/// Пустое состояние: иконка, объяснение и по возможности действие.
struct EmptyStateView: View {

    let symbol: String
    let title: String
    var message: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let message {
                Text(message)
            }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.glassProminent)
            }
        }
    }
}

/// Ошибка загрузки. Кнопку «Повторить» показываем только там, где повтор
/// действительно может помочь.
struct ErrorStateView: View {

    let error: Error
    var retry: (() -> Void)?

    private var apiError: APIError? { error as? APIError }

    private var symbol: String {
        switch apiError {
        case .offline: "wifi.slash"
        case .timedOut: "bolt.horizontal.circle"
        case .unauthorized: "person.crop.circle.badge.exclamationmark"
        default: "exclamationmark.triangle"
        }
    }

    private var showsRetry: Bool {
        guard retry != nil else { return false }
        return apiError?.isRetryable ?? true
    }

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: "Не удалось загрузить"), systemImage: symbol)
        } description: {
            Text(error.localizedDescription)
        } actions: {
            if showsRetry, let retry {
                Button(String(localized: "Повторить"), action: retry)
                    .buttonStyle(.glassProminent)
            }
        }
    }
}

/// Мерцающий скелетон вместо спиннера: пользователь заранее видит форму
/// будущего контента.
struct ShimmerModifier: ViewModifier {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content.opacity(0.6)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 1.4) / 1.4

                content.overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: max(0, phase - 0.25)),
                            .init(color: .white.opacity(0.28), location: phase),
                            .init(color: .clear, location: min(1, phase + 0.25)),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .blendMode(.plusLighter)
                }
                .clipped()
            }
        }
    }
}

extension View {
    func shimmering() -> some View {
        modifier(ShimmerModifier())
    }
}

/// Скелетон строки трека.
struct TrackRowSkeleton: View {
    var body: some View {
        HStack(spacing: Spacing.m) {
            RoundedRectangle(cornerRadius: Radius.artworkSmall)
                .fill(.quaternary)
                .frame(width: Layout.rowArtwork, height: Layout.rowArtwork)

            VStack(alignment: .leading, spacing: Spacing.s) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(.quaternary)
                    .frame(height: 12)
                    .frame(maxWidth: 180, alignment: .leading)
                RoundedRectangle(cornerRadius: 4)
                    .fill(.quaternary)
                    .frame(height: 10)
                    .frame(maxWidth: 110, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.xs)
        .shimmering()
        .accessibilityHidden(true)
    }
}

/// Скелетон карточки в горизонтальной ленте.
struct ArtworkCardSkeleton: View {
    var side: CGFloat = Layout.cardArtwork

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            RoundedRectangle(cornerRadius: Radius.artwork)
                .fill(.quaternary)
                .frame(width: side, height: side)
            RoundedRectangle(cornerRadius: 4)
                .fill(.quaternary)
                .frame(width: side * 0.8, height: 11)
            RoundedRectangle(cornerRadius: 4)
                .fill(.quaternary)
                .frame(width: side * 0.55, height: 9)
        }
        .shimmering()
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Скелетоны") {
    VStack(alignment: .leading, spacing: Spacing.xl) {
        ArtworkCardSkeleton()
        VStack(spacing: Spacing.m) {
            TrackRowSkeleton()
            TrackRowSkeleton()
        }
    }
    .padding()
}
#endif
