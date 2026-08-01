import Foundation
import OSLog

/// HTTP-клиент CloudWave: подставляет токен, разбирает ошибки Spring и один раз
/// пытается тихо перелогиниться, если сервер ответил 401.
final class APIClient: Sendable {

    private let baseURL: URL
    private let tokens: TokenProvider
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let logger = Logger(subsystem: "com.cloudwave.ios", category: "network")

    init(baseURL: URL = AppConfig.baseURL, tokens: TokenProvider, session: URLSession? = nil) {
        self.baseURL = baseURL
        self.tokens = tokens
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 60
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: - Публичный интерфейс

    func send<T: Decodable & Sendable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> T {
        let data = try await data(for: endpoint)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            logger.error("Не удалось разобрать ответ \(endpoint.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw APIError.decoding
        }
    }

    /// Запрос без разбора тела — для лайков, удалений и смены пароля.
    func send(_ endpoint: Endpoint) async throws {
        _ = try await data(for: endpoint)
    }

    /// Загрузка аватара: `POST /api/account/avatar` с полем `file`.
    func uploadAvatar(imageData: Data, fileName: String, mimeType: String) async throws -> ProfileDTO {
        let boundary = "CloudWave-\(UUID().uuidString)"
        var body = Data()
        func append(_ string: String) {
            body.append(Data(string.utf8))
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(imageData)
        append("\r\n--\(boundary)--\r\n")

        let endpoint = Endpoint(
            path: "api/account/avatar",
            method: .post,
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        return try await send(endpoint)
    }

    // MARK: - Ядро

    private func data(for endpoint: Endpoint) async throws -> Data {
        let token = endpoint.requiresAuth ? await tokens.currentToken : nil
        do {
            return try await execute(endpoint, token: token)
        } catch APIError.unauthorized where endpoint.requiresAuth {
            // Токен живёт сутки и не обновляется сам — пробуем войти заново
            // сохранёнными кредами и повторяем запрос ровно один раз.
            guard let renewed = await tokens.refreshToken(after: token) else {
                throw APIError.unauthorized
            }
            return try await execute(endpoint, token: renewed)
        }
    }

    private func execute(_ endpoint: Endpoint, token: String?) async throws -> Data {
        var request = try endpoint.urlRequest(baseURL: baseURL)
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw APIError(urlError: error)
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        if AppConfig.isDebugBuild {
            logger.debug("\(endpoint.method.rawValue, privacy: .public) \(endpoint.path, privacy: .public) → \(http.statusCode)")
        }

        switch http.statusCode {
        case 200..<300:
            return data
        case 401:
            // На открытых эндпоинтах (вход, регистрация) 401 означает неверные
            // данные, а не протухшую сессию — и повторять запрос бессмысленно.
            throw endpoint.requiresAuth ? APIError.unauthorized : APIError.invalidCredentials
        case 403:
            throw APIError.forbidden
        case 404:
            throw APIError.notFound
        case 409:
            throw APIError.conflict(message(from: data) ?? String(localized: "Такая запись уже существует."))
        case 400:
            throw APIError.badRequest(message(from: data) ?? String(localized: "Некорректный запрос."))
        default:
            throw APIError.server(status: http.statusCode)
        }
    }

    /// Достаёт человекочитаемое сообщение из тела ошибки Spring.
    private func message(from data: Data) -> String? {
        guard !data.isEmpty,
              let body = try? decoder.decode(APIErrorBodyDTO.self, from: data)
        else { return nil }
        return body.text
    }
}
