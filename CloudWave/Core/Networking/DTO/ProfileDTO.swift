import Foundation

/// Профиль пользователя. Ответы `/api/auth/login`, `/api/auth/register` и
/// `PUT /api/account` — это тот же профиль плюс поле `token`.
struct ProfileDTO: Decodable, Sendable {
    let userId: String
    let username: String
    let email: String
    let role: String?
    let avatarUrl: String?
    let token: String?

    func toDomain() -> Profile? {
        guard let uuid = UUID(uuidString: userId) else { return nil }
        return Profile(
            id: uuid,
            username: username,
            email: email,
            role: role ?? "USER",
            avatarPath: avatarUrl
        )
    }
}

/// Тело ошибки Spring: `{"status":409,"error":"Conflict","message":"Email already in use"}`.
struct APIErrorBodyDTO: Decodable, Sendable {
    let message: String?
    let error: String?

    var text: String? {
        let candidate = message ?? error
        guard let candidate, !candidate.isEmpty else { return nil }
        return candidate
    }
}
