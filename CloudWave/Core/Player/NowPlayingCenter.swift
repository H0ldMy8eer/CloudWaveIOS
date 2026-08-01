import MediaPlayer
import UIKit

/// Экран блокировки, Пункт управления и внешние пульты (наушники, CarPlay).
@MainActor
final class NowPlayingCenter {

    private let infoCenter = MPNowPlayingInfoCenter.default()
    private var artworkTrackID: UUID?

    /// Подписывает пульт на действия плеера. Вызывается один раз при запуске.
    ///
    /// Метод намеренно `nonisolated`: MediaPlayer вызывает обработчики со своей
    /// очереди, и замыкание, изолированное главным актором, уронило бы процесс
    /// на проверке изоляции. Поэтому на главный актор прыгаем вручную.
    nonisolated func configureCommands(
        play: @escaping @MainActor @Sendable () -> Void,
        pause: @escaping @MainActor @Sendable () -> Void,
        toggle: @escaping @MainActor @Sendable () -> Void,
        next: @escaping @MainActor @Sendable () -> Void,
        previous: @escaping @MainActor @Sendable () -> Void,
        seek: @escaping @MainActor @Sendable (TimeInterval) -> Void
    ) {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { _ in
            Task { @MainActor in play() }
            return .success
        }
        center.pauseCommand.addTarget { _ in
            Task { @MainActor in pause() }
            return .success
        }
        // Кнопка на наушниках шлёт именно toggle — если сюда повесить play,
        // пауза с гарнитуры работать не будет.
        center.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in toggle() }
            return .success
        }
        center.nextTrackCommand.addTarget { _ in
            Task { @MainActor in next() }
            return .success
        }
        center.previousTrackCommand.addTarget { _ in
            Task { @MainActor in previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in seek(position) }
            return .success
        }

        // Перемотку удержанием не поддерживаем — эти команды лучше явно
        // выключить, иначе система рисует неработающие кнопки.
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
    }

    func update(track: Track?, elapsed: TimeInterval, duration: TimeInterval, rate: Float) {
        guard let track else {
            infoCenter.nowPlayingInfo = nil
            artworkTrackID = nil
            return
        }

        var info = infoCenter.nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = track.title
        info[MPMediaItemPropertyArtist] = track.artist
        info[MPMediaItemPropertyAlbumTitle] = track.album
        info[MPMediaItemPropertyPlaybackDuration] = duration > 0 ? duration : (track.durationSeconds.map(Double.init) ?? 0)
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        info[MPNowPlayingInfoPropertyPlaybackRate] = rate
        info[MPNowPlayingInfoPropertyIsLiveStream] = false
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue

        // Обложку тянем один раз на трек — она не меняется, а запрос не бесплатный.
        if artworkTrackID != track.id {
            info[MPMediaItemPropertyArtwork] = nil
            infoCenter.nowPlayingInfo = info
            artworkTrackID = track.id
            loadArtwork(for: track)
            return
        }

        infoCenter.nowPlayingInfo = info
    }

    func clear() {
        infoCenter.nowPlayingInfo = nil
        artworkTrackID = nil
    }

    private func loadArtwork(for track: Track) {
        guard let url = track.coverURL else { return }
        Task { [weak self] in
            // 600 pt хватает и для экрана блокировки, и для CarPlay.
            let image = await ImageLoader.shared.image(for: url, targetPixels: 600)
            guard let self, let image, self.artworkTrackID == track.id else { return }

            var info = self.infoCenter.nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(from: image)
            self.infoCenter.nowPlayingInfo = info
        }
    }

    /// Обёртка обязана быть `nonisolated`.
    ///
    /// MediaPlayer дёргает обработчик запроса картинки со своей внутренней
    /// очереди. Если создать его в контексте главного актора, замыкание
    /// унаследует изоляцию, и рантайм убьёт процесс на `dispatch_assert_queue`
    /// при первой же попытке отрисовать обложку на экране блокировки.
    nonisolated static func makeArtwork(from image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
