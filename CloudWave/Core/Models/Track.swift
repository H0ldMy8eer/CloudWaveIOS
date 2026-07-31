import Foundation

/// Тип релиза. Бекенд хранит произвольную строку, поэтому разбор терпимый:
/// незнакомое значение считаем синглом.
enum ReleaseType: String, Codable, Hashable, Sendable, CaseIterable {
    case single
    case album
    case ep

    init(rawBackendValue: String?) {
        guard let raw = rawBackendValue?.lowercased(),
              let parsed = ReleaseType(rawValue: raw)
        else {
            self = .single
            return
        }
        self = parsed
    }

    var localizedName: String {
        switch self {
        case .single: String(localized: "Сингл")
        case .album: String(localized: "Альбом")
        case .ep: String(localized: "EP")
        }
    }
}

struct Track: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let artist: String
    let genre: String?
    let album: String?
    let releaseType: ReleaseType
    let durationSeconds: Int?
    /// У трека есть обложка на сервере. Если `false`, показываем плейсхолдер и
    /// не тратим запрос впустую.
    let hasCover: Bool
    var isLiked: Bool

    var coverURL: URL? {
        guard hasCover else { return nil }
        return AppConfig.baseURL.appending(path: "api/covers/\(id.uuidString.lowercased())")
    }

    var streamURL: URL {
        AppConfig.baseURL.appending(path: "api/stream/\(id.uuidString.lowercased())")
    }

    var formattedDuration: String {
        TimeFormatter.clock(seconds: durationSeconds)
    }

    /// Ключ, по которому треки схлопываются в релиз. Синглы всегда остаются
    /// самостоятельными, даже если у них случайно совпал альбом.
    var releaseKey: String? {
        guard releaseType != .single,
              let album, !album.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return "\(album.lowercased())|\(artist.lowercased())"
    }
}

extension Track {
    /// Заменяет поля, которых нет в ответе плейлистов (обложка, альбом, тип
    /// релиза), данными из каталога — сам бекенд их там не отдаёт.
    func hydrated(from catalogTrack: Track) -> Track {
        Track(
            id: id,
            title: title,
            artist: artist,
            genre: genre ?? catalogTrack.genre,
            album: album ?? catalogTrack.album,
            releaseType: catalogTrack.releaseType,
            durationSeconds: durationSeconds ?? catalogTrack.durationSeconds,
            hasCover: hasCover || catalogTrack.hasCover,
            isLiked: isLiked
        )
    }
}

#if DEBUG
extension Track {
    static func preview(
        title: String = "Neon Skyline",
        artist: String = "Aurora Bloom",
        album: String? = "Midnight Signals",
        releaseType: ReleaseType = .album,
        duration: Int? = 214,
        liked: Bool = false
    ) -> Track {
        Track(
            id: UUID(),
            title: title,
            artist: artist,
            genre: "Synthwave",
            album: album,
            releaseType: releaseType,
            durationSeconds: duration,
            hasCover: true,
            isLiked: liked
        )
    }

    static var previewList: [Track] {
        [
            .preview(title: "Neon Skyline", duration: 214),
            .preview(title: "Glass Harbour", duration: 187, liked: true),
            .preview(title: "Slow Orbit", duration: 246),
            .preview(title: "Paper Lanterns", duration: 198),
            .preview(title: "Undertow", duration: 231),
        ]
    }
}
#endif
