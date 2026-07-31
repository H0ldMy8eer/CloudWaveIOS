import Foundation

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

struct Endpoint: Sendable {
    var path: String
    var method: HTTPMethod = .get
    var query: [URLQueryItem] = []
    var body: Data?
    var contentType: String?
    var requiresAuth: Bool = true

    func urlRequest(baseURL: URL) throws -> URLRequest {
        let base = baseURL.appending(path: path)
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidResponse
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else { throw APIError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        return request
    }
}

// MARK: - Каталог

extension Endpoint {

    static func tracks(search: String? = nil, genre: String? = nil, offset: Int = 0, limit: Int = 50) -> Endpoint {
        var query: [URLQueryItem] = [
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        if let search, !search.isEmpty { query.append(URLQueryItem(name: "search", value: search)) }
        if let genre, !genre.isEmpty { query.append(URLQueryItem(name: "genre", value: genre)) }
        return Endpoint(path: "api/tracks", query: query)
    }

    static let likedTracks = Endpoint(path: "api/tracks/liked")

    static func like(trackID: UUID) -> Endpoint {
        Endpoint(path: "api/tracks/\(trackID.uuidString.lowercased())/like", method: .post)
    }

    static func unlike(trackID: UUID) -> Endpoint {
        Endpoint(path: "api/tracks/\(trackID.uuidString.lowercased())/like", method: .delete)
    }

    static func history(limit: Int = 30) -> Endpoint {
        Endpoint(path: "api/history", query: [URLQueryItem(name: "limit", value: String(limit))])
    }
}

// MARK: - Плейлисты

extension Endpoint {

    static let playlists = Endpoint(path: "api/playlists")

    static func playlist(id: UUID) -> Endpoint {
        Endpoint(path: "api/playlists/\(id.uuidString.lowercased())")
    }

    static func createPlaylist(name: String, icon: String, description: String?) throws -> Endpoint {
        var payload: [String: String] = ["name": name, "icon": icon]
        if let description, !description.isEmpty { payload["description"] = description }
        return Endpoint(
            path: "api/playlists",
            method: .post,
            body: try JSONEncoder().encode(payload),
            contentType: "application/json"
        )
    }

    static func addTrack(playlistID: UUID, trackID: UUID) throws -> Endpoint {
        Endpoint(
            path: "api/playlists/\(playlistID.uuidString.lowercased())/tracks",
            method: .post,
            body: try JSONEncoder().encode(["trackId": trackID.uuidString.lowercased()]),
            contentType: "application/json"
        )
    }

    static func removeTrack(playlistID: UUID, trackID: UUID) -> Endpoint {
        Endpoint(
            path: "api/playlists/\(playlistID.uuidString.lowercased())/tracks/\(trackID.uuidString.lowercased())",
            method: .delete
        )
    }
}

// MARK: - Аккаунт и авторизация

extension Endpoint {

    static let account = Endpoint(path: "api/account")

    static func login(email: String, password: String) throws -> Endpoint {
        Endpoint(
            path: "api/auth/login",
            method: .post,
            body: try JSONEncoder().encode(["email": email, "password": password]),
            contentType: "application/json",
            requiresAuth: false
        )
    }

    static func register(username: String, email: String, password: String) throws -> Endpoint {
        Endpoint(
            path: "api/auth/register",
            method: .post,
            body: try JSONEncoder().encode([
                "username": username, "email": email, "password": password,
            ]),
            contentType: "application/json",
            requiresAuth: false
        )
    }

    static func updateAccount(username: String?, email: String?) throws -> Endpoint {
        var payload: [String: String] = [:]
        if let username, !username.isEmpty { payload["username"] = username }
        if let email, !email.isEmpty { payload["email"] = email }
        return Endpoint(
            path: "api/account",
            method: .put,
            body: try JSONEncoder().encode(payload),
            contentType: "application/json"
        )
    }

    static func changePassword(current: String, new: String) throws -> Endpoint {
        Endpoint(
            path: "api/account/password",
            method: .put,
            body: try JSONEncoder().encode(["currentPassword": current, "newPassword": new]),
            contentType: "application/json"
        )
    }
}
