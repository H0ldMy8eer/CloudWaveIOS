import AVKit
import MediaPlayer
import SwiftUI

/// Полноэкранный плеер: фон из цветов обложки, пружинная обложка, стеклянный
/// транспорт. Стекло здесь варианта `.clear` — оно лежит поверх изображения,
/// а не поверх обычного контента.
struct FullPlayerView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var palette = ArtworkPalette.fallback
    @State private var isQueuePresented = false
    @Namespace private var transportNamespace

    private var track: Track? { player.currentTrack }

    var body: some View {
        ZStack {
            PlayerBackdrop(palette: palette)

            VStack(spacing: Spacing.xl) {
                grabber
                artwork
                titles
                scrubber
                transport
                volume
                bottomRow
            }
            .padding(.horizontal, Spacing.xxl)
            .padding(.bottom, Spacing.xl)
        }
        .preferredColorScheme(.dark)
        .task(id: track?.id) {
            guard let track else { return }
            palette = await ArtworkPaletteCache.shared.palette(for: track)
        }
        .sheet(isPresented: $isQueuePresented) {
            QueueSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        // Свайп вниз закрывает плеер.
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if value.translation.height > 80 { dismiss() }
                }
        )
    }

    // MARK: - Части экрана

    private var grabber: some View {
        Capsule()
            .fill(.white.opacity(0.35))
            .frame(width: 40, height: 5)
            .padding(.top, Spacing.m)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(String(localized: "Закрыть плеер"))
            .onTapGesture { dismiss() }
    }

    private var artwork: some View {
        Group {
            if let track {
                RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: Radius.card)
            } else {
                PlaceholderArtwork(seed: UUID())
                    .clipShape(.rect(cornerRadius: Radius.card))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .shadow(
            color: palette.colors.first?.color.opacity(player.isPlaying ? 0.55 : 0.25) ?? .black.opacity(0.3),
            radius: player.isPlaying ? 34 : 18,
            y: player.isPlaying ? 18 : 10
        )
        // Обложка «дышит»: на паузе сжимается, как в Apple Music.
        .scaleEffect(reduceMotion ? 1 : (player.isPlaying ? 1 : 0.78))
        .cwAnimation(Motion.artwork, value: player.isPlaying)
        .frame(maxWidth: .infinity)
    }

    private var titles: some View {
        VStack(spacing: Spacing.xs) {
            Text(track?.title ?? String(localized: "Ничего не играет"))
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)

            if let artist = track?.artist {
                Text(artist)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.gentle, value: track?.id)
    }

    private var scrubber: some View {
        ScrubBar(
            elapsed: player.elapsed,
            duration: player.duration,
            onScrubbingChanged: { player.isScrubbing = $0 },
            onSeek: { player.seek(to: $0) }
        )
    }

    private var transport: some View {
        GlassEffectContainer(spacing: Spacing.l) {
            HStack(spacing: Spacing.xxl) {
                transportButton(
                    symbol: "backward.fill",
                    label: String(localized: "Предыдущий трек"),
                    size: .title2
                ) {
                    player.previous()
                }

                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .medium))
                        .frame(width: 68, height: 68)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .glassEffect(.clear.interactive(), in: .circle)
                .glassEffectID("transport.play", in: transportNamespace)
                .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
                .accessibilityLabel(player.isPlaying
                                    ? String(localized: "Пауза")
                                    : String(localized: "Играть"))

                transportButton(
                    symbol: "forward.fill",
                    label: String(localized: "Следующий трек"),
                    size: .title2
                ) {
                    player.next()
                }
                .disabled(!player.queue.canAdvance)
            }
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
    }

    private func transportButton(
        symbol: String,
        label: String,
        size: Font,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(size)
                .frame(width: 52, height: 52)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.clear.interactive(), in: .circle)
        .accessibilityLabel(label)
    }

    /// Громкость системная — тот же ползунок, что в Apple Music: он уводит
    /// звук вместе с маршрутом AirPlay и реагирует на кнопки на корпусе.
    private var volume: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))

            SystemVolumeSlider()
                .frame(height: 28)

            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Громкость"))
    }

    private var bottomRow: some View {
        HStack(spacing: Spacing.xxl) {
            Button {
                player.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.body)
                    .frame(minWidth: Layout.minimumTapTarget, minHeight: Layout.minimumTapTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(player.queue.isShuffled ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.7)))
            .accessibilityLabel(String(localized: "Перемешать"))
            .accessibilityValue(player.queue.isShuffled
                                ? String(localized: "включено")
                                : String(localized: "выключено"))

            if let track {
                LikeButton(isLiked: track.isLiked) {
                    player.toggleLikeOnCurrent()
                }
                .foregroundStyle(track.isLiked ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.7)))
            }

            AirPlayButton()
                .frame(width: Layout.minimumTapTarget, height: Layout.minimumTapTarget)

            Button {
                isQueuePresented = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.body)
                    .frame(minWidth: Layout.minimumTapTarget, minHeight: Layout.minimumTapTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.7))
            .accessibilityLabel(String(localized: "Очередь"))

            Button {
                player.cycleRepeatMode()
            } label: {
                Image(systemName: player.queue.repeatMode.symbolName)
                    .font(.body)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: Layout.minimumTapTarget, minHeight: Layout.minimumTapTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(player.queue.repeatMode.isActive
                             ? AnyShapeStyle(.tint)
                             : AnyShapeStyle(.white.opacity(0.7)))
            .accessibilityLabel(String(localized: "Повтор"))
        }
    }
}

/// Фон из цветов обложки. Точки сетки медленно плывут — картинка «дышит»,
/// но не отвлекает.
private struct PlayerBackdrop: View {

    let palette: ArtworkPalette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if reduceMotion {
                mesh(phase: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                    mesh(phase: timeline.date.timeIntervalSinceReferenceDate * 0.08)
                }
            }

            // Затемнение снизу вверх держит контраст текста и контролов.
            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .animation(Motion.gentle, value: palette)
    }

    private func mesh(phase: Double) -> some View {
        let drift = Float(sin(phase) * 0.06)
        let drift2 = Float(cos(phase * 0.8) * 0.06)

        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5 + drift, 0], [1, 0],
                [0, 0.5 + drift2], [0.5 + drift2, 0.5 - drift], [1, 0.5 - drift2],
                [0, 1], [0.5 - drift, 1], [1, 1],
            ],
            colors: palette.meshColors
        )
    }
}

/// Системный ползунок громкости.
///
/// Именно `MPVolumeView`, а не свой слайдер: только он управляет громкостью
/// текущего маршрута (включая AirPlay-приёмник) и подсвечивается при нажатии
/// кнопок громкости на корпусе. Программно менять системную громкость Apple
/// не разрешает.
private struct SystemVolumeSlider: UIViewRepresentable {

    func makeUIView(context: Context) -> MPVolumeView {
        // Кнопка маршрута внутри MPVolumeView не нужна — своя есть в нижнем ряду.
        // Отдельно её выключать нечем: с iOS 13 это делает AVRoutePickerView,
        // а сам MPVolumeView с тех пор рисует только ползунок.
        let view = MPVolumeView(frame: .zero)
        view.tintColor = .white
        view.setVolumeThumbImage(Self.thumbImage, for: .normal)
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}

    /// Стандартный бегунок крупный и выбивается из оформления плеера.
    private static let thumbImage: UIImage = {
        let side: CGFloat = 12
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }()
}

/// Системная кнопка AirPlay — своей замены у SwiftUI пока нет.
private struct AirPlayButton: UIViewRepresentable {

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor.white.withAlphaComponent(0.7)
        view.activeTintColor = UIColor.tintColor
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
