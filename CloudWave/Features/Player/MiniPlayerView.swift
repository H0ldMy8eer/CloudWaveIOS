import SwiftUI

/// Мини-плеер в нижнем аксессуаре таб-бара.
///
/// Система сама даёт ему стекло и two placements: `.expanded` — когда бар
/// развёрнут, `.inline` — когда он свернулся при прокрутке. В свёрнутом виде
/// места хватает только на обложку и play, поэтому раскладка меняется.
struct MiniPlayerView: View {

    let namespace: Namespace.ID
    let onTap: () -> Void

    @Environment(PlayerEngine.self) private var player
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool { placement == .inline }

    var body: some View {
        Group {
            if let track = player.currentTrack {
                content(for: track)
            } else {
                idlePlaceholder
            }
        }
        .cwAnimation(Motion.emphasis, value: player.currentTrack?.id)
    }

    private func content(for track: Track) -> some View {
        HStack(spacing: Spacing.m) {
            RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: Radius.artworkSmall)
                .frame(width: Layout.miniPlayerArtwork, height: Layout.miniPlayerArtwork)
                .matchedTransitionSource(id: PlayerTransition.id, in: namespace)

            // В свёрнутом состоянии места мало, но название всё равно нужно:
            // без него капсула выглядит пустой. Убираем только исполнителя.
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)

                if !isInline {
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 32, height: Layout.minimumTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
            .accessibilityLabel(player.isPlaying
                                ? String(localized: "Пауза")
                                : String(localized: "Играть"))

            if !isInline {
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.body)
                        .frame(width: 32, height: Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!player.queue.canAdvance)
                .accessibilityLabel(String(localized: "Следующий трек"))
            }
        }
        .padding(.horizontal, Spacing.m)
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        // Свайп вверх открывает плеер — привычный жест из Apple Music.
        .highPriorityGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.height < -20 { onTap() }
                }
        )
        .overlay(alignment: .bottom) {
            progressLine
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Сейчас играет: \(track.title), \(track.artist)"))
        .accessibilityHint(String(localized: "Дважды коснитесь, чтобы открыть плеер"))
    }

    /// Тонкая полоса прогресса по нижней кромке капсулы. Утоплена внутрь, иначе
    /// на краю стекла читается как артефакт отрисовки.
    private var progressLine: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(0.12))
                Capsule()
                    .fill(.tint)
                    .frame(width: proxy.size.width * player.progress)
                    .animation(.linear(duration: 0.5), value: player.progress)
            }
        }
        .frame(height: 2)
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
        .allowsHitTesting(false)
    }

    private var idlePlaceholder: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "waveform")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("Ничего не играет")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.m)
        .accessibilityElement(children: .combine)
    }
}
