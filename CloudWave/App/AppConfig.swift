import Foundation

/// Значения из Info.plist, которые приходят туда из xcconfig.
enum AppConfig {

    /// Адрес бекенда — целиком из xcconfig, без исключений для симулятора.
    ///
    /// Раньше отладочная сборка в симуляторе жёстко ходила на `localhost:8080`,
    /// и после переезда бекенда на Vercel подключиться стало не к чему. Адрес
    /// задаётся в `Config/Debug.xcconfig` и `Config/Release.xcconfig` — там же
    /// лежит закомментированный вариант для локального сервера.
    static let baseURL: URL = {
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
