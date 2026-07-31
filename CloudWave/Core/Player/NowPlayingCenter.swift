import MediaPlayer
import UIKit

/// Экран блокировки, Пункт управления и внешние пульты (наушники, CarPlay).
@MainActor
final class NowPlayingCenter {

    private let infoCenter = MPNowPlayingInfoCenter.default()
    private let commandCenter = MPRemoteCommandCenter.shared()
    private var artworkTrackID: UUID?

    /// Подписывает пульт на действия плеера. Вызывается один раз при запуске.
    func configureCommands(
        play: @escaping () -> Void,
        pause: @escaping () -> Void,
        toggle: @escaping () -> Void,
        next: @escaping () -> Void,
        previous: @escaping () -> Void,
        seek: @escaping (TimeInterval) -> Void
    ) {
        commandCenter.playCommand.addTarget { _ in
            play()
            return .success
        }
        commandCenter.pauseCommand.addTarget { _ in
            pause()
            return .success
        }
        // Кнопка на наушниках шлёт именно toggle — если сюда повесить play,
        // пауза с гарнитуры работать не будет.
        commandCenter.togglePlayPauseCommand.addTarget { _ in
            toggle()
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { _ in
            next()
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { _ in
            previous()
            return .success
        }
        commandCenter.changePlaybackPositionCommand.addTarget { event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            seek(event.positionTime)
            return .success
        }

        // Перемотку удержанием не поддерживаем — эти команды лучше явно
        // выключить, иначе система рисует неработающие кнопки.
        commandCenter.skipForwardCommand.isEnabled = false
        commandCenter.skipBackwardCommand.isEnabled = false
        commandCenter.seekForwardCommand.isEnabled = false
        commandCenter.seekBackwardCommand.isEnabled = false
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

            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            var info = self.infoCenter.nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = artwork
            self.infoCenter.nowPlayingInfo = info
        }
    }
}
