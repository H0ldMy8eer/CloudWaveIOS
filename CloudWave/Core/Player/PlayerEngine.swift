import AVFoundation
import Observation
import OSLog

/// Ядро воспроизведения: один `AVPlayer` и собственная очередь.
///
/// Стрим требует авторизации (`/api/stream/**` закрыт в SecurityConfig), поэтому
/// заголовок `Authorization` уходит в `AVURLAsset` через `AVURLAssetHTTPHeaderFieldsKey`.
/// Байтовые диапазоны при этом сохраняются — бекенд отвечает 206 на Range-запросы,
/// и перемотка работает.
@MainActor
@Observable
final class PlayerEngine {

    // MARK: - Состояние для интерфейса

    private(set) var queue = QueueModel()
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    private(set) var elapsed: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var failureMessage: String?

    /// Пока пользователь тащит ползунок, время ведёт интерфейс, а не плеер.
    var isScrubbing = false

    var currentTrack: Track? { queue.current }
    var hasActiveTrack: Bool { queue.current != nil }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    // MARK: - Внутреннее

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private let tokens: TokenProvider
    @ObservationIgnored private let session = AudioSessionManager()
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()
    @ObservationIgnored private let logger = Logger(subsystem: "com.cloudwave.ios", category: "player")

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var bufferObservation: NSKeyValueObservation?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Трек, подготовленный заранее, чтобы переключение было мгновенным.
    @ObservationIgnored private var preloadedItem: (trackID: UUID, item: AVPlayerItem)?
    /// Воспроизведение было прервано звонком и должно продолжиться само.
    @ObservationIgnored private var shouldResumeAfterInterruption = false
    /// Защита от бесконечного цикла пересоздания упавшего элемента.
    @ObservationIgnored private var didRetryCurrentTrack = false

    /// Колбэк для синхронизации лайка с каталогом.
    var onLikeToggled: ((UUID, Bool) async -> Void)?

    init(tokens: TokenProvider) {
        self.tokens = tokens
        player.automaticallyWaitsToMinimizeStalling = true
        // CloudWave — аудио-приложение. Пока внешнее воспроизведение разрешено,
        // AVPlayer отдаёт поток по видео-каналу AirPlay, и приёмник (тот же
        // MacBook) принимает трек как видеофайл. Со снятым флагом звук уходит
        // обычным аудио-маршрутом через AVAudioSession.
        player.allowsExternalPlayback = false
        observePlayer()
        configureSessionHandlers()
        configureRemoteCommands()
    }

    // Наблюдатели намеренно не снимаются: плеер живёт столько же, сколько
    // приложение, а deinit у @MainActor-класса под строгой конкурентностью
    // не может трогать изолированное состояние.

    // MARK: - Запуск воспроизведения

    func play(_ tracks: [Track], startingAt index: Int = 0, shuffled: Bool = false) {
        guard !tracks.isEmpty else { return }
        queue.play(tracks, startingAt: index, shuffled: shuffled)
        loadCurrentTrack(autoPlay: true)
    }

    func play(track: Track, within collection: [Track]) {
        let index = collection.firstIndex { $0.id == track.id } ?? 0
        play(collection.isEmpty ? [track] : collection, startingAt: index)
    }

    func shuffleAll(_ tracks: [Track]) {
        play(tracks, startingAt: Int.random(in: 0..<max(1, tracks.count)), shuffled: true)
    }

    // MARK: - Транспорт

    func togglePlayPause() {
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard hasActiveTrack else { return }
        session.activate()
        player.play()
        isPlaying = true
        publishNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        publishNowPlaying()
    }

    func next() {
        guard queue.advance(userInitiated: true) != nil else {
            // Очередь кончилась: останавливаемся на последнем треке.
            pause()
            seek(to: 0)
            return
        }
        loadCurrentTrack(autoPlay: true)
    }

    /// Кнопка «назад» сначала перематывает трек в начало — как во всех плеерах,
    /// и только повторное нажатие уводит к предыдущему.
    func previous() {
        if elapsed > 3 {
            seek(to: 0)
            return
        }
        guard queue.rewind() != nil else { return }
        loadCurrentTrack(autoPlay: true)
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, duration > 0 ? min(seconds, duration) : seconds)
        elapsed = clamped
        let time = CMTime(seconds: clamped, preferredTimescale: 600)
        // Колбэк перемотки приходит с внутренней очереди AVFoundation, поэтому
        // здесь именно переход на главный актор, а не assumeIsolated.
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.publishNowPlaying()
            }
        }
    }

    func jump(to trackID: UUID) {
        guard queue.jump(to: trackID) != nil else { return }
        loadCurrentTrack(autoPlay: true)
    }

    // MARK: - Очередь

    func toggleShuffle() {
        queue.toggleShuffle()
    }

    func cycleRepeatMode() {
        queue.repeatMode = queue.repeatMode.next
    }

    func playNext(_ track: Track) {
        queue.playNext(track)
    }

    func addToQueue(_ track: Track) {
        queue.append(track)
    }

    func moveInQueue(from source: Int, to destination: Int) {
        queue.move(from: source, to: destination)
    }

    func removeFromQueue(at index: Int) {
        let wasCurrent = queue.remove(at: index)
        guard wasCurrent else { return }
        if queue.isEmpty {
            stop()
        } else {
            loadCurrentTrack(autoPlay: isPlaying)
        }
    }

    func clearQueue() {
        stop()
        queue.clear()
    }

    func stop() {
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        // Заготовка следующего трека несёт в себе токен, с которым была создана.
        // После выхода из аккаунта он больше не действует, и переиспользование
        // такого элемента приводит к 401 и тишине вместо музыки.
        preloadedItem = nil
        isPlaying = false
        elapsed = 0
        duration = 0
        nowPlaying.clear()
        session.deactivate()
    }

    /// Сбрасывает заготовки при смене токена — их заголовок авторизации протух.
    func discardPreloadedItems() {
        preloadedItem = nil
    }

    /// Обновляет лайк текущего трека и синхронизирует его с каталогом.
    func toggleLikeOnCurrent() {
        guard let track = queue.current else { return }
        let newValue = !track.isLiked
        queue.updateLike(trackID: track.id, isLiked: newValue)
        Task { [onLikeToggled] in
            await onLikeToggled?(track.id, newValue)
        }
    }

    func dismissFailure() {
        failureMessage = nil
    }

    /// Приводит лайк в очереди к состоянию, изменённому на другом экране.
    func syncLike(trackID: UUID, isLiked: Bool) {
        queue.updateLike(trackID: trackID, isLiked: isLiked)
    }

    // MARK: - Загрузка треков

    private func loadCurrentTrack(autoPlay: Bool) {
        guard let track = queue.current else { return }

        loadTask?.cancel()
        failureMessage = nil
        didRetryCurrentTrack = false
        elapsed = 0
        duration = Double(track.durationSeconds ?? 0)
        isBuffering = true

        loadTask = Task { [weak self] in
            guard let self else { return }

            let item: AVPlayerItem
            if let preloaded = self.preloadedItem, preloaded.trackID == track.id {
                item = preloaded.item
                self.preloadedItem = nil
            } else {
                guard let made = await self.makeItem(for: track) else {
                    self.isBuffering = false
                    self.failureMessage = String(localized: "Не удалось начать воспроизведение.")
                    return
                }
                item = made
            }
            guard !Task.isCancelled else { return }

            self.attach(item)
            if autoPlay {
                self.session.activate()
                self.player.play()
                self.isPlaying = true
            }
            self.publishNowPlaying()
            await self.preloadNextTrack()
        }
    }

    /// Элемент не загрузился.
    ///
    /// Чаще всего это протухший токен: заголовок авторизации вшивается в
    /// `AVURLAsset` при создании и не обновляется сам. Поэтому один раз молча
    /// пересобираем элемент — к этому моменту `APIClient` обычно уже успел
    /// перевыпустить токен, — и только если не помогло, показываем ошибку.
    private func handleItemFailure(_ error: Error?) {
        guard !didRetryCurrentTrack, queue.current != nil else {
            isBuffering = false
            isPlaying = false
            failureMessage = error?.localizedDescription
                ?? String(localized: "Не удалось загрузить трек.")
            return
        }

        didRetryCurrentTrack = true
        preloadedItem = nil

        Task { [weak self] in
            guard let self else { return }
            // Если токен протух, подталкиваем тихий релогин.
            _ = await self.tokens.refreshToken(after: await self.tokens.currentToken)
            guard let track = self.queue.current,
                  let item = await self.makeItem(for: track)
            else {
                self.isBuffering = false
                self.isPlaying = false
                self.failureMessage = String(localized: "Не удалось загрузить трек.")
                return
            }
            let shouldPlay = self.isPlaying
            self.attach(item)
            if shouldPlay {
                self.session.activate()
                self.player.play()
            }
        }
    }

    private func makeItem(for track: Track) async -> AVPlayerItem? {
        guard let token = await tokens.currentToken else {
            logger.error("Нет токена — стрим требует авторизации")
            return nil
        }
        let asset = AVURLAsset(
            url: track.streamURL,
            options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": "Bearer \(token)"]]
        )
        let item = AVPlayerItem(asset: asset)
        // Небольшой запас буфера сглаживает скачки домашней сети.
        item.preferredForwardBufferDuration = 10
        return item
    }

    /// Готовит следующий трек заранее — переключение получается без паузы.
    private func preloadNextTrack() async {
        let upcoming = queue.upNext.first ?? (queue.repeatMode == .all ? queue.items.first : nil)
        guard let upcoming, upcoming.id != queue.current?.id else {
            preloadedItem = nil
            return
        }
        guard preloadedItem?.trackID != upcoming.id else { return }
        guard let item = await makeItem(for: upcoming) else { return }
        preloadedItem = (upcoming.id, item)
    }

    private func attach(_ item: AVPlayerItem) {
        statusObservation?.invalidate()
        bufferObservation?.invalidate()

        player.replaceCurrentItem(with: item)

        // KVO от AVPlayerItem прилетает с произвольного потока, поэтому здесь
        // именно переход на главный актор, а не assumeIsolated.
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let error = item.error
            let seconds = item.duration.seconds
            Task { @MainActor in
                guard let self else { return }
                switch status {
                case .readyToPlay:
                    self.isBuffering = false
                    if seconds.isFinite, seconds > 0 {
                        self.duration = seconds
                    }
                    self.publishNowPlaying()
                case .failed:
                    self.logger.error("Элемент плеера упал: \(error?.localizedDescription ?? "—", privacy: .public)")
                    self.handleItemFailure(error)
                default:
                    break
                }
            }
        }

        bufferObservation = item.observe(\.isPlaybackLikelyToKeepUp, options: [.new]) { [weak self] item, _ in
            let keepingUp = item.isPlaybackLikelyToKeepUp
            Task { @MainActor in
                self?.isBuffering = !keepingUp
            }
        }
    }

    // MARK: - Наблюдение за плеером

    private func observePlayer() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isScrubbing else { return }
                self.elapsed = time.seconds
                if let itemDuration = self.player.currentItem?.duration.seconds,
                   itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            // Сам Notification не Sendable, поэтому через границу изоляции
            // отправляем только идентификатор объекта.
            guard let item = notification.object as? AVPlayerItem else { return }
            let finishedItem = ObjectIdentifier(item)

            MainActor.assumeIsolated {
                guard let self,
                      let current = self.player.currentItem,
                      ObjectIdentifier(current) == finishedItem
                else { return }
                self.handlePlaybackEnded()
            }
        }
    }

    private func handlePlaybackEnded() {
        if queue.repeatMode == .one {
            seek(to: 0)
            player.play()
            isPlaying = true
            return
        }
        guard queue.advance() != nil else {
            isPlaying = false
            elapsed = 0
            seek(to: 0)
            publishNowPlaying()
            return
        }
        loadCurrentTrack(autoPlay: true)
    }

    private func configureSessionHandlers() {
        session.onInterruptionBegan = { [weak self] in
            guard let self else { return }
            self.shouldResumeAfterInterruption = self.isPlaying
            self.pause()
        }
        session.onInterruptionEnded = { [weak self] shouldResume in
            guard let self, shouldResume, self.shouldResumeAfterInterruption else { return }
            self.shouldResumeAfterInterruption = false
            self.resume()
        }
        session.onOutputDeviceDisconnected = { [weak self] in
            self?.pause()
        }
    }

    private func configureRemoteCommands() {
        nowPlaying.configureCommands(
            play: { [weak self] in self?.resume() },
            pause: { [weak self] in self?.pause() },
            toggle: { [weak self] in self?.togglePlayPause() },
            next: { [weak self] in self?.next() },
            previous: { [weak self] in self?.previous() },
            seek: { [weak self] position in self?.seek(to: position) }
        )
    }

    private func publishNowPlaying() {
        nowPlaying.update(
            track: queue.current,
            elapsed: elapsed,
            duration: duration,
            rate: isPlaying ? 1 : 0
        )
    }
}
