import AVFoundation
import OSLog

/// Аудиосессия: фоновое воспроизведение, прерывания и смена маршрута.
@MainActor
final class AudioSessionManager {

    /// Звонок или Siri прервали воспроизведение.
    var onInterruptionBegan: (() -> Void)?
    /// Прерывание закончилось; `shouldResume` — система разрешает продолжить.
    var onInterruptionEnded: ((_ shouldResume: Bool) -> Void)?
    /// Наушники выдернули — по HIG воспроизведение надо остановить.
    var onOutputDeviceDisconnected: (() -> Void)?

    private let logger = Logger(subsystem: "com.cloudwave.ios", category: "audio-session")
    private var isConfigured = false

    func activate() {
        let session = AVAudioSession.sharedInstance()
        do {
            if !isConfigured {
                try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
                observeNotifications()
                isConfigured = true
            }
            try session.setActive(true)
        } catch {
            logger.error("Не удалось активировать аудиосессию: \(error.localizedDescription, privacy: .public)")
        }
    }

    func deactivate() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            logger.debug("Не удалось деактивировать аудиосессию: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func observeNotifications() {
        let center = NotificationCenter.default

        // Notification не Sendable, поэтому её разбираем прямо в колбэке, а через
        // границу изоляции передаём только числовые коды.
        center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0

            MainActor.assumeIsolated {
                self?.handleInterruption(typeRaw: raw, optionsRaw: optionsRaw)
            }
        }

        center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt else { return }

            MainActor.assumeIsolated {
                self?.handleRouteChange(reasonRaw: raw)
            }
        }
    }

    private func handleInterruption(typeRaw: UInt, optionsRaw: UInt) {
        guard let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        switch type {
        case .began:
            onInterruptionBegan?()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            onInterruptionEnded?(options.contains(.shouldResume))
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonRaw: UInt) {
        guard let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }

        if reason == .oldDeviceUnavailable {
            onOutputDeviceDisconnected?()
        }
    }
}
