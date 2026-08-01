import Foundation

enum APIError: LocalizedError, Sendable, Equatable {
    /// 401 — токен истёк или неверен. Обрабатывается тихим релогином.
    case unauthorized
    /// 401 на входе или регистрации: дело не в сессии, а в неверной паре
    /// почта–пароль.
    case invalidCredentials
    /// 403 — не хватает прав (например, загрузка треков только для админа).
    case forbidden
    case notFound
    /// 409 — занятый email или username при регистрации.
    case conflict(String)
    case badRequest(String)
    case server(status: Int)
    case offline
    case timedOut
    case network(String)
    case decoding
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            String(localized: "Сессия истекла. Войдите ещё раз.")
        case .invalidCredentials:
            String(localized: "Неверная почта или пароль.")
        case .forbidden:
            String(localized: "Недостаточно прав для этого действия.")
        case .notFound:
            String(localized: "Не найдено.")
        case .conflict(let message):
            message
        case .badRequest(let message):
            message
        case .server(let status):
            String(localized: "Сервер вернул ошибку (\(status)). Попробуйте позже.")
        case .offline:
            String(localized: "Нет подключения к интернету.")
        case .timedOut:
            String(localized: "Сервер не отвечает. Проверьте, что CloudWave запущен.")
        case .network:
            String(localized: "Не удалось связаться с сервером.")
        case .decoding:
            String(localized: "Сервер прислал неожиданный ответ.")
        case .invalidResponse:
            String(localized: "Некорректный ответ сервера.")
        }
    }

    /// Есть ли смысл предлагать кнопку «Повторить».
    var isRetryable: Bool {
        switch self {
        case .offline, .timedOut, .network, .server:
            true
        case .unauthorized, .invalidCredentials, .forbidden, .notFound,
             .conflict, .badRequest, .decoding, .invalidResponse:
            false
        }
    }

    init(urlError: URLError) {
        switch urlError.code {
        case .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost:
            self = .offline
        case .timedOut:
            self = .timedOut
        case .cannotConnectToHost, .cannotFindHost:
            self = .timedOut
        default:
            self = .network(urlError.localizedDescription)
        }
    }
}
