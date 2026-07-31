import Foundation

struct Profile: Identifiable, Hashable, Sendable {
    let id: UUID
    var username: String
    var email: String
    var role: String
    /// Относительный путь с бекенда (`/api/avatars/{id}`) либо `nil`, если
    /// пользователь не загружал аватар.
    var avatarPath: String?

    var isAdmin: Bool { role.uppercased() == "ADMIN" }

    var avatarURL: URL? {
        guard let avatarPath, !avatarPath.isEmpty else { return nil }
        return AppConfig.baseURL.appending(path: avatarPath.trimmingPrefix("/"))
    }

    /// Инициалы для плейсхолдера аватара.
    var initials: String {
        let letters = username
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
        let joined = String(letters).uppercased()
        return joined.isEmpty ? "?" : joined
    }
}

#if DEBUG
extension Profile {
    static var preview: Profile {
        Profile(
            id: UUID(),
            username: "saxarov13",
            email: "holdimirror@gmail.com",
            role: "USER",
            avatarPath: nil
        )
    }
}
#endif
