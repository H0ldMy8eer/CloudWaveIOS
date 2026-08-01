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

    /// Высота управляющих элементов.
    ///
    /// Критично: в свёрнутом состоянии аксессуар делит строку с таб-баром и
    /// получает совсем немного места по вертикали. Если запросить здесь
    /// стандартные 44 pt, система не сможет сжать бар — и он просто перестаёт
    /// сворачиваться при прокрутке.
    private var controlHeight: CGFloat {
        isInline ? 30 : Layout.minimumTapTarget
    }

    private var artworkSide: CGFloat {
        isInline ? 26 : Layout.miniPlayerArtwork
    }

    private func content(for track: Track) -> some View {
        HStack(spacing: isInline ? Spacing.s : Spacing.m) {
            RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: isInline ? 5 : Radius.artworkSmall)
                .frame(width: artworkSide, height: artworkSide)
                .matchedTransitionSource(id: PlayerTransition.id, in: namespace)

            // Название и исполнитель видны в обоих состояниях — как в Apple Music.
            // В свёрнутом просто мельче шрифт, чтобы обе строки поместились.
            VStack(alignment: .leading, spacing: 0) {
                Text(track.title)
                    .font(isInline ? .caption2.weight(.medium) : .subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(track.artist)
                    .font(isInline ? .caption2 : .caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(isInline ? .subheadline : .title3)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: isInline ? 26 : 32, height: controlHeight)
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
                        .frame(width: 32, height: controlHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!player.queue.canAdvance)
                .accessibilityLabel(String(localized: "Следующий трек"))
            }
        }
        .padding(.horizontal, isInline ? Spacing.s : Spacing.m)
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        // Свайп вверх открывает плеер — привычный жест из Apple Music.
        .highPriorityGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.height < -20 { onTap() }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Сейчас играет: \(track.title), \(track.artist)"))
        .accessibilityHint(String(localized: "Дважды коснитесь, чтобы открыть плеер"))
    }

    // Полосы прогресса в аксессуаре намеренно нет: на скруглении стекла она
    // читалась как артефакт отрисовки, а прогресс и так виден в самом плеере.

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
