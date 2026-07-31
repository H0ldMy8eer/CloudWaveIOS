import Foundation
import OSLog

/// Хранит JWT и умеет молча его перевыпускать.
///
/// Бекенд выдаёт токен на 24 часа и не имеет refresh-эндпоинта, поэтому
/// «обновление» — это повторный вход по кредам из Keychain. Провайдер намеренно
/// живёт ниже `APIClient` и ходит в сеть сам: иначе получилась бы циклическая
/// зависимость между клиентом и хранилищем сессии.
actor TokenProvider {

    struct Credentials: Sendable, Equatable {
        var email: String
        var password: String
    }

    private var token: String?
    private var credentials: Credentials?
    private var refreshTask: Task<String?, Never>?

    private let session: URLSession
    private let baseURL: URL
    private let logger = Logger(subsystem: "com.cloudwave.ios", category: "auth")

    init(baseURL: URL = AppConfig.baseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
        self.token = KeychainStore.get(.token)
        if let email = KeychainStore.get(.email), let password = KeychainStore.get(.password) {
            self.credentials = Credentials(email: email, password: password)
        }
    }

    var currentToken: String? { token }

    var hasStoredCredentials: Bool { credentials != nil }

    var storedPassword: String? { credentials?.password }

    func store(token newToken: String, credentials newCredentials: Credentials?) {
        token = newToken
        KeychainStore.set(newToken, for: .token)
        if let newCredentials {
            credentials = newCredentials
            KeychainStore.set(newCredentials.email, for: .email)
            KeychainStore.set(newCredentials.password, for: .password)
        }
    }

    /// Обновляет только токен — например, когда смена email на бекенде
    /// приводит к перевыпуску JWT.
    func updateToken(_ newToken: String) {
        token = newToken
        KeychainStore.set(newToken, for: .token)
    }

    /// Обновляет только сохранённые креды — например, после смены пароля,
    /// иначе тихий релогин пошёл бы со старым паролем.
    func updateCredentials(_ newCredentials: Credentials) {
        credentials = newCredentials
        KeychainStore.set(newCredentials.email, for: .email)
        KeychainStore.set(newCredentials.password, for: .password)
    }

    /// Забывает пароль, оставляя активную сессию: для пользователей, которые не
    /// хотят хранить креды на устройстве. Тихий релогин после этого невозможен.
    func forgetCredentials() {
        credentials = nil
        KeychainStore.remove(.email)
        KeychainStore.remove(.password)
    }

    func clear() {
        token = nil
        credentials = nil
        refreshTask?.cancel()
        refreshTask = nil
        KeychainStore.removeAll()
    }

    /// Пробует получить новый токен взамен протухшего.
    ///
    /// - Parameter failedToken: токен, с которым запрос получил 401. Если за это
    ///   время токен уже сменился (другой параллельный запрос успел обновить),
    ///   сразу отдаём актуальный, не ходя в сеть.
    /// - Returns: новый токен или `nil`, если войти не удалось.
    func refreshToken(after failedToken: String?) async -> String? {
        if let token, token != failedToken { return token }

        if let refreshTask { return await refreshTask.value }

        guard let credentials else {
            logger.debug("Тихий релогин невозможен: кредов нет")
            return nil
        }

        let task = Task<String?, Never> { [session, baseURL] in
            do {
                let endpoint = try Endpoint.login(email: credentials.email, password: credentials.password)
                var request = try endpoint.urlRequest(baseURL: baseURL)
                request.timeoutInterval = 15
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    return nil
                }
                return try JSONDecoder().decode(ProfileDTO.self, from: data).token
            } catch {
                return nil
            }
        }
        refreshTask = task
        let newToken = await task.value
        refreshTask = nil

        if let newToken {
            token = newToken
            KeychainStore.set(newToken, for: .token)
            logger.debug("Токен успешно перевыпущен")
        } else {
            logger.debug("Тихий релогин не удался")
        }
        return newToken
    }
}
