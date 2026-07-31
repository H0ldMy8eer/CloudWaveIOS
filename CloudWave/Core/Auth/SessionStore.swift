import Foundation
import Observation

/// Состояние сессии — источник правды для того, что показывать: сплэш, экран
/// входа или основное приложение.
@MainActor
@Observable
final class SessionStore {

    enum State: Equatable {
        /// Проверяем сохранённый токен на старте.
        case restoring
        case signedOut
        case signedIn(Profile)
    }

    private(set) var state: State = .restoring
    /// Гость входит под общими кредами — правки профиля ему прятать.
    private(set) var isGuest = false

    private let api: APIClient
    private let tokens: TokenProvider
    private let defaults: UserDefaults

    private static let guestFlagKey = "cloudwave.isGuest"

    var profile: Profile? {
        if case .signedIn(let profile) = state { return profile }
        return nil
    }

    var isSignedIn: Bool { profile != nil }

    var guestSignInAvailable: Bool { AppConfig.guestCredentials != nil }

    init(api: APIClient, tokens: TokenProvider, defaults: UserDefaults = .standard) {
        self.api = api
        self.tokens = tokens
        self.defaults = defaults
        self.isGuest = defaults.bool(forKey: Self.guestFlagKey)
    }

    // MARK: - Восстановление сессии

    /// Проверяет сохранённый токен запросом профиля. Если токен протух, APIClient
    /// сам попробует войти заново сохранёнными кредами.
    func restore() async {
        guard await tokens.currentToken != nil else {
            state = .signedOut
            return
        }
        do {
            let dto: ProfileDTO = try await api.send(Endpoint.account)
            guard let profile = dto.toDomain() else {
                state = .signedOut
                return
            }
            state = .signedIn(profile)
        } catch APIError.unauthorized {
            await tokens.clear()
            setGuest(false)
            state = .signedOut
        } catch {
            // Сеть недоступна — не выкидываем пользователя на экран входа,
            // токен может быть ещё живым. Экраны покажут состояние ошибки.
            state = .signedOut
        }
    }

    // MARK: - Вход и регистрация

    func signIn(email: String, password: String) async throws {
        let dto: ProfileDTO = try await api.send(try Endpoint.login(email: email, password: password))
        try await finishAuthentication(dto, email: email, password: password, guest: false)
    }

    func register(username: String, email: String, password: String) async throws {
        let dto: ProfileDTO = try await api.send(
            try Endpoint.register(username: username, email: email, password: password)
        )
        try await finishAuthentication(dto, email: email, password: password, guest: false)
    }

    func signInAsGuest() async throws {
        guard let credentials = AppConfig.guestCredentials else { throw APIError.forbidden }
        let dto: ProfileDTO = try await api.send(
            try Endpoint.login(email: credentials.email, password: credentials.password)
        )
        try await finishAuthentication(dto, email: credentials.email, password: credentials.password, guest: true)
    }

    func signOut() async {
        await tokens.clear()
        setGuest(false)
        state = .signedOut
    }

    // MARK: - Профиль

    func refreshProfile() async {
        guard isSignedIn else { return }
        guard let dto: ProfileDTO = try? await api.send(Endpoint.account),
              let profile = dto.toDomain()
        else { return }
        state = .signedIn(profile)
    }

    func updateProfile(username: String?, email: String?) async throws {
        let dto: ProfileDTO = try await api.send(try Endpoint.updateAccount(username: username, email: email))
        guard let profile = dto.toDomain() else { throw APIError.decoding }
        // Смена email перевыпускает JWT — иначе следующий же запрос получит 401.
        if let token = dto.token {
            await tokens.updateToken(token)
        }
        // Тихий релогин ходит по email, поэтому его тоже надо освежить.
        if let newEmail = email, !newEmail.isEmpty, let password = await tokens.storedPassword {
            await tokens.updateCredentials(TokenProvider.Credentials(email: profile.email, password: password))
        }
        state = .signedIn(profile)
    }

    func changePassword(current: String, new: String) async throws {
        try await api.send(try Endpoint.changePassword(current: current, new: new))
        // Старый пароль в Keychain больше не годится для тихого релогина.
        if let email = profile?.email {
            await tokens.updateCredentials(TokenProvider.Credentials(email: email, password: new))
        }
    }

    func uploadAvatar(imageData: Data, fileName: String = "avatar.jpg", mimeType: String = "image/jpeg") async throws {
        let dto = try await api.uploadAvatar(imageData: imageData, fileName: fileName, mimeType: mimeType)
        guard let profile = dto.toDomain() else { throw APIError.decoding }
        state = .signedIn(profile)
    }

    // MARK: - Внутреннее

    private func finishAuthentication(
        _ dto: ProfileDTO,
        email: String,
        password: String,
        guest: Bool
    ) async throws {
        guard let token = dto.token, let profile = dto.toDomain() else {
            throw APIError.decoding
        }
        await tokens.store(
            token: token,
            credentials: TokenProvider.Credentials(email: email, password: password)
        )
        setGuest(guest)
        state = .signedIn(profile)
    }

    private func setGuest(_ value: Bool) {
        isGuest = value
        defaults.set(value, forKey: Self.guestFlagKey)
    }
}
