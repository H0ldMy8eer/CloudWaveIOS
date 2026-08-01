import Foundation

/// Плейлисты пользователя.
///
/// Треки в ответе бекенда приходят без обложки, альбома и типа релиза
/// (`PlaylistService.trackToDto` жёстко подставляет `coverUrl: null`), поэтому
/// каждый плейлист достраивается из каталога.
actor PlaylistRepository {

    private let api: APIClient
    private let catalog: CatalogRepository
    private var cache: [UUID: Playlist] = [:]

    init(api: APIClient, catalog: CatalogRepository) {
        self.api = api
        self.catalog = catalog
    }

    func playlists() async throws -> [Playlist] {
        let response: [PlaylistSummaryDTO] = try await api.send(Endpoint.playlists)
        let summaries = response.compactMap { dto -> Playlist? in
            guard var playlist = dto.toDomain() else { return nil }
            // Сохраняем уже загруженные треки, чтобы не терять счётчик и обложки.
            playlist.tracks = cache[playlist.id]?.tracks
            return playlist
        }
        for playlist in summaries {
            cache[playlist.id] = playlist
        }
        return summaries
    }

    /// Список плейлистов вместе с треками.
    ///
    /// `GET /api/playlists` отдаёт только названия, поэтому обложку в списке
    /// показать не из чего. Детали каждого плейлиста догружаются параллельно —
    /// плейлистов у пользователя единицы, и это дешевле, чем заводить новый
    /// эндпоинт на бекенде.
    func playlistsWithArtwork() async throws -> [Playlist] {
        let summaries = try await playlists()
        guard !summaries.isEmpty else { return [] }

        let detailed = await withTaskGroup(of: Playlist?.self) { group in
            for summary in summaries {
                group.addTask {
                    try? await self.playlist(id: summary.id)
                }
            }
            var loaded: [UUID: Playlist] = [:]
            for await playlist in group {
                if let playlist { loaded[playlist.id] = playlist }
            }
            return loaded
        }

        // Порядок завершения задач произвольный — восстанавливаем исходный.
        return summaries.map { detailed[$0.id] ?? $0 }
    }

    func playlist(id: UUID, forceRefresh: Bool = false) async throws -> Playlist {
        if !forceRefresh, let cached = cache[id], cached.tracks != nil {
            return cached
        }
        let dto: PlaylistDetailDTO = try await api.send(Endpoint.playlist(id: id))
        guard var playlist = dto.toDomain() else { throw APIError.decoding }
        playlist.tracks = await catalog.hydrate(playlist.tracks ?? [])
        cache[id] = playlist
        return playlist
    }

    @discardableResult
    func create(name: String, icon: String, description: String? = nil) async throws -> Playlist {
        let dto: PlaylistSummaryDTO = try await api.send(
            try Endpoint.createPlaylist(name: name, icon: icon, description: description)
        )
        guard var playlist = dto.toDomain() else { throw APIError.decoding }
        playlist.tracks = []
        cache[playlist.id] = playlist
        return playlist
    }

    func addTrack(_ trackID: UUID, to playlistID: UUID) async throws {
        try await api.send(try Endpoint.addTrack(playlistID: playlistID, trackID: trackID))
        if var playlist = cache[playlistID], var tracks = playlist.tracks {
            if !tracks.contains(where: { $0.id == trackID }), let track = await catalog.track(id: trackID) {
                tracks.append(track)
                playlist.tracks = tracks
                cache[playlistID] = playlist
            }
        }
    }

    func removeTrack(_ trackID: UUID, from playlistID: UUID) async throws {
        try await api.send(Endpoint.removeTrack(playlistID: playlistID, trackID: trackID))
        if var playlist = cache[playlistID], var tracks = playlist.tracks {
            tracks.removeAll { $0.id == trackID }
            playlist.tracks = tracks
            cache[playlistID] = playlist
        }
    }

    func contains(trackID: UUID, in playlistID: UUID) -> Bool {
        cache[playlistID]?.tracks?.contains { $0.id == trackID } ?? false
    }

    func clearCache() {
        cache.removeAll()
    }
}
