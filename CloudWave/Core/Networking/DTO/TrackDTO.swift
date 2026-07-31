import Foundation

/// Ответ `GET /api/tracks` и элементы в деталях плейлиста.
///
/// Внимание: в деталях плейлиста бекенд всегда присылает `coverUrl: null` и не
/// присылает `album`/`releaseType` — такие треки достраиваются из каталога,
/// см. `Track.hydrated(from:)`.
struct TrackDTO: Decodable, Sendable {
    let id: String
    let title: String
    let artist: String
    let genre: String?
    let album: String?
    let releaseType: String?
    let durationSecs: Int?
    let coverUrl: String?
    let liked: Bool?

    func toDomain() -> Track? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Track(
            id: uuid,
            title: title,
            artist: artist,
            genre: genre,
            album: album,
            releaseType: ReleaseType(rawBackendValue: releaseType),
            durationSeconds: durationSecs,
            hasCover: coverUrl?.isEmpty == false,
            isLiked: liked ?? false
        )
    }
}

struct TrackPageDTO: Decodable, Sendable {
    let tracks: [TrackDTO]
    let total: Int
    let hasMore: Bool
}

/// Общий вид ответов `GET /api/tracks/liked` и `GET /api/history`.
struct TrackIDsDTO: Decodable, Sendable {
    let trackIds: [String]

    var identifiers: [UUID] {
        trackIds.compactMap(UUID.init(uuidString:))
    }
}

extension Array where Element == TrackDTO {
    func toDomain() -> [Track] {
        compactMap { $0.toDomain() }
    }
}
