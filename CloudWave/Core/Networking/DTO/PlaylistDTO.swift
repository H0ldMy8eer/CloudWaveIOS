import Foundation

/// Элемент списка `GET /api/playlists`. Количество треков бекенд здесь не
/// отдаёт, поэтому оно остаётся неизвестным до загрузки деталей.
struct PlaylistSummaryDTO: Decodable, Sendable {
    let id: String
    let name: String
    let icon: String?
    let description: String?

    func toDomain(tracks: [Track]? = nil) -> Playlist? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Playlist(
            id: uuid,
            name: name,
            icon: icon ?? "music",
            description: description ?? "",
            tracks: tracks
        )
    }
}

/// Ответ `GET /api/playlists/{id}` — та же сводка плюс треки.
struct PlaylistDetailDTO: Decodable, Sendable {
    let id: String
    let name: String
    let icon: String?
    let description: String?
    let tracks: [TrackDTO]

    func toDomain() -> Playlist? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Playlist(
            id: uuid,
            name: name,
            icon: icon ?? "music",
            description: description ?? "",
            tracks: tracks.toDomain()
        )
    }
}
