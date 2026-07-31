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

        center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                self?.handleInterruption(notification)
            }
        }

        center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                self?.handleRouteChange(notification)
            }
        }
    }

    private func handleInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }

        switch type {
        case .began:
            onInterruptionBegan?()
        case .ended:
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            onInterruptionEnded?(options.contains(.shouldResume))
        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
        else { return }

        if reason == .oldDeviceUnavailable {
            onOutputDeviceDisconnected?()
        }
    }
}
