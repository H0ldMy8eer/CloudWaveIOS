import Foundation

/// Значения из Info.plist, которые приходят туда из xcconfig.
enum AppConfig {

    /// Адрес бекенда.
    ///
    /// В симуляторе сеть общая с маком, поэтому `localhost` работает всегда и не
    /// зависит от того, какой IP выдал роутер. На устройстве идём по LAN-адресу
    /// из `Config/Debug.xcconfig`, а в релизе — по прод-домену.
    static let baseURL: URL = {
        #if targetEnvironment(simulator)
        if isDebugBuild, let local = URL(string: "http://localhost:8080") {
            return local
        }
        #endif
        guard let raw = infoValue(for: "CWAPIBaseURL"), let url = URL(string: raw) else {
            preconditionFailure("CWAPIBaseURL отсутствует в Info.plist — проверь xcconfig")
        }
        return url
    }()

    /// Гостевые креды из `Config/Secrets.xcconfig`. Пусто — кнопка «Слушать как
    /// гость» не показывается, ровно как в Android-клиенте.
    static let guestCredentials: (email: String, password: String)? = {
        guard let email = infoValue(for: "CWGuestEmail"), !email.isEmpty,
              let password = infoValue(for: "CWGuestPassword"), !password.isEmpty
        else { return nil }
        return (email, password)
    }()

    static var version: String {
        let short = infoValue(for: "CFBundleShortVersionString") ?? "1.0"
        let build = infoValue(for: "CFBundleVersion") ?? "1"
        return "\(short) (\(build))"
    }

    static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    private static func infoValue(for key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
