import AVKit
import MediaPlayer
import SwiftUI

/// Полноэкранный плеер.
///
/// Раскладка повторяет пропорции Apple Music: крупная обложка занимает верхние
/// две пятых экрана, ниже — название с кнопками справа, полоса перемотки,
/// транспорт, громкость и ряд дополнительных действий.
struct FullPlayerView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var palette = ArtworkPalette.fallback
    @State private var isQueuePresented = false
    @State private var isPlaylistPickerPresented = false

    private var track: Track? { player.currentTrack }

    var body: some View {
        ZStack {
            PlayerBackdrop(palette: palette)

            VStack(spacing: 0) {
                grabber
                    .padding(.top, Spacing.m)

                Spacer(minLength: Spacing.m)

                artwork

                // Единственный гибкий промежуток на весь экран: обложка тянется
                // сверху, блок управления прижат к низу. Со вторым распоркой
                // внизу свободное место делилось пополам, и кнопки повисали
                // в воздухе на высоких экранах.
                Spacer(minLength: Spacing.xl)

                VStack(spacing: Spacing.xl) {
                    titleRow
                    scrubber
                    transport
                    volume
                    bottomRow
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, Spacing.s)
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
        .sheet(isPresented: $isPlaylistPickerPresented) {
            if let track {
                PlaylistPickerSheet(track: track)
                    .presentationDetents([.medium, .large])
            }
        }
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
            .fill(.white.opacity(0.3))
            .frame(width: 36, height: 5)
            .contentShape(.rect.inset(by: -12))
            .onTapGesture { dismiss() }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(String(localized: "Закрыть плеер"))
    }

    private var artwork: some View {
        Group {
            if let track {
                RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: 14)
            } else {
                PlaceholderArtwork(seed: UUID())
                    .clipShape(.rect(cornerRadius: 14))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .shadow(
            color: .black.opacity(player.isPlaying ? 0.45 : 0.25),
            radius: player.isPlaying ? 28 : 14,
            y: player.isPlaying ? 14 : 8
        )
        // Обложка «дышит»: на паузе слегка сжимается, как в Apple Music.
        .scaleEffect(reduceMotion ? 1 : (player.isPlaying ? 1 : 0.88))
        .cwAnimation(Motion.artwork, value: player.isPlaying)
    }

    /// Название и исполнитель слева, лайк и меню — справа.
    private var titleRow: some View {
        HStack(alignment: .center, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track?.title ?? String(localized: "Ничего не играет"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(track?.artist ?? "")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(Motion.gentle, value: track?.id)

            if let track {
                Button {
                    player.toggleLikeOnCurrent()
                } label: {
                    Image(systemName: track.isLiked ? "heart.fill" : "heart")
                        .font(.title3)
                        .foregroundStyle(track.isLiked ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.85)))
                        .symbolEffect(.bounce, value: track.isLiked)
                        .frame(width: 32, height: Layout.minimumTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: track.isLiked)
                .accessibilityLabel(track.isLiked
                                    ? String(localized: "Убрать из любимых")
                                    : String(localized: "В любимые"))

                trackMenu(for: track)
            }
        }
    }

    private func trackMenu(for track: Track) -> some View {
        Menu {
            Button {
                player.playNext(track)
            } label: {
                Label(String(localized: "Играть следующим"), systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button {
                isPlaylistPickerPresented = true
            } label: {
                Label(String(localized: "Добавить в плейлист"), systemImage: "text.badge.plus")
            }
            Divider()
            Button {
                isQueuePresented = true
            } label: {
                Label(String(localized: "Очередь"), systemImage: "list.bullet")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 32, height: Layout.minimumTapTarget)
                .contentShape(.rect)
        }
        .accessibilityLabel(String(localized: "Ещё"))
    }

    private var scrubber: some View {
        ScrubBar(
            elapsed: player.elapsed,
            duration: player.duration,
            onScrubbingChanged: { player.isScrubbing = $0 },
            onSeek: { player.seek(to: $0) }
        )
    }

    /// Транспорт без стеклянных подложек — в Apple Music это просто символы.
    private var transport: some View {
        HStack {
            transportButton(
                symbol: "backward.fill",
                size: 30,
                label: String(localized: "Предыдущий трек")
            ) {
                player.previous()
            }

            Spacer()

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 44, weight: .medium))
                    .frame(width: 64, height: 64)
                    .contentTransition(.symbolEffect(.replace))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
            .accessibilityLabel(player.isPlaying
                                ? String(localized: "Пауза")
                                : String(localized: "Играть"))

            Spacer()

            transportButton(
                symbol: "forward.fill",
                size: 30,
                label: String(localized: "Следующий трек")
            ) {
                player.next()
            }
            .disabled(!player.queue.canAdvance)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Spacing.xxl)
    }

    private func transportButton(
        symbol: String,
        size: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: 56, height: 56)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Громкость системная — тот же ползунок, что в Apple Music: он ведёт
    /// громкость текущего маршрута, включая AirPlay, и реагирует на кнопки
    /// на корпусе телефона.
    private var volume: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))

            // В симуляторе управлять громкостью нечем, и MPVolumeView там
            // не рисует ничего — подставляем неактивную полосу, чтобы ряд
            // не выглядел сломанным при отладке.
            #if targetEnvironment(simulator)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule()
                        .fill(.white.opacity(0.5))
                        .frame(width: proxy.size.width * 0.35)
                }
                .frame(height: 7)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 22)
            #else
            SystemVolumeSlider()
                .frame(maxWidth: .infinity)
                .frame(height: 24)
            #endif

            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Громкость"))
    }

    private var bottomRow: some View {
        HStack {
            Spacer()

            iconButton(
                symbol: "shuffle",
                isActive: player.queue.isShuffled,
                label: String(localized: "Перемешать"),
                value: player.queue.isShuffled
                    ? String(localized: "включено")
                    : String(localized: "выключено")
            ) {
                player.toggleShuffle()
            }

            Spacer()

            AirPlayButton()
                .frame(width: 28, height: Layout.minimumTapTarget)

            Spacer()

            iconButton(
                symbol: "list.bullet",
                isActive: false,
                label: String(localized: "Очередь")
            ) {
                isQueuePresented = true
            }

            Spacer()

            iconButton(
                symbol: player.queue.repeatMode.symbolName,
                isActive: player.queue.repeatMode.isActive,
                label: String(localized: "Повтор")
            ) {
                player.cycleRepeatMode()
            }

            Spacer()
        }
    }

    private func iconButton(
        symbol: String,
        isActive: Bool,
        label: String,
        value: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: Layout.minimumTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(0.6)))
        .accessibilityLabel(label)
        .accessibilityValue(value ?? "")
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
                colors: [.black.opacity(0.2), .black.opacity(0.55)],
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

        // Штатный ползунок — тонкая линия с круглым бегунком, рядом с полосой
        // перемотки он смотрится инородно. Подменяем дорожки на капсулы той же
        // толщины, а бегунок прячем прозрачной картинкой, сохраняя область
        // касания.
        view.setMinimumVolumeSliderImage(Self.trackImage(alpha: 0.85), for: .normal)
        view.setMaximumVolumeSliderImage(Self.trackImage(alpha: 0.2), for: .normal)
        view.setVolumeThumbImage(Self.hiddenThumb, for: .normal)
        return view
    }

    /// Растягиваемая капсула высотой как у полосы перемотки.
    private static func trackImage(alpha: CGFloat) -> UIImage {
        let height: CGFloat = 7
        let size = CGSize(width: height, height: height)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.withAlphaComponent(alpha).setFill()
            UIBezierPath(
                roundedRect: CGRect(origin: .zero, size: size),
                cornerRadius: height / 2
            ).fill()
        }
        return image.resizableImage(
            withCapInsets: UIEdgeInsets(top: 0, left: height / 2, bottom: 0, right: height / 2),
            resizingMode: .stretch
        )
    }

    /// Прозрачный бегунок: визуально его нет, но тянуть ползунок можно.
    private static let hiddenThumb: UIImage = {
        UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in }
    }()

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}

    /// Без этого ползунок не виден.
    ///
    /// `MPVolumeView` не сообщает осмысленный `intrinsicContentSize`, поэтому
    /// SwiftUI схлопывает его в нулевую ширину, и в ряду остаются только иконки
    /// динамиков. Занимаем всю предложенную ширину.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MPVolumeView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? 24)
    }

}

/// Системная кнопка AirPlay — своей замены у SwiftUI пока нет.
private struct AirPlayButton: UIViewRepresentable {

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor.white.withAlphaComponent(0.6)
        view.activeTintColor = UIColor.tintColor
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
