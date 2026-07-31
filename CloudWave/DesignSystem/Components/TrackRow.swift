import SwiftUI

/// Строка трека в списках.
///
/// Для VoiceOver это один элемент с действиями, а не пять отдельных кнопок —
/// иначе пролистывание списка превращается в мучение.
struct TrackRow: View {

    let track: Track
    var isPlaying = false
    var isCurrent = false
    /// Номер в альбоме вместо обложки — как в списке треков релиза.
    var trackNumber: Int?
    var showsArtwork = true
    var onTap: () -> Void
    var onLike: (() -> Void)?
    var onMore: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.m) {
            leading

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.body)
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .lineLimit(1)

                Text(track.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Spacing.s)

            if isCurrent {
                EqualizerBars(isAnimating: isPlaying)
            }

            Text(track.formattedDuration)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)

            if let onMore {
                Button(action: onMore) {
                    Image(systemName: "ellipsis")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.xs)
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: String(localized: "Воспроизвести"), onTap)
        .accessibilityActions {
            if let onLike {
                Button(track.isLiked
                       ? String(localized: "Убрать из любимых")
                       : String(localized: "В любимые"), action: onLike)
            }
            if let onMore {
                Button(String(localized: "Ещё"), action: onMore)
            }
        }
    }

    @ViewBuilder
    private var leading: some View {
        if showsArtwork {
            RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: Radius.artworkSmall)
                .frame(width: Layout.rowArtwork, height: Layout.rowArtwork)
        } else if let trackNumber {
            Text("\(trackNumber)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 28, alignment: .center)
        }
    }

    private var accessibilityLabel: String {
        var parts = [track.title, track.artist]
        if isCurrent {
            parts.append(isPlaying
                         ? String(localized: "сейчас играет")
                         : String(localized: "на паузе"))
        }
        if track.isLiked {
            parts.append(String(localized: "в любимых"))
        }
        return parts.joined(separator: ", ")
    }
}

/// Кнопка лайка с отскоком символа.
struct LikeButton: View {

    let isLiked: Bool
    var size: Font = .body
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isLiked ? "heart.fill" : "heart")
                .font(size)
                .foregroundStyle(isLiked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .symbolEffect(.bounce, value: isLiked)
                .frame(minWidth: Layout.minimumTapTarget, minHeight: Layout.minimumTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: isLiked)
        .accessibilityLabel(isLiked
                            ? String(localized: "Убрать из любимых")
                            : String(localized: "В любимые"))
    }
}

#if DEBUG
#Preview("Строка трека") {
    List {
        TrackRow(track: .preview(), isPlaying: true, isCurrent: true, onTap: {}, onLike: {}, onMore: {})
        TrackRow(track: .preview(title: "Обычный трек"), onTap: {}, onLike: {}, onMore: {})
    }
    .listStyle(.plain)
}
#endif
