import Foundation

/// Каталог треков, лайки и история прослушиваний.
///
/// Репозиторий держит полный индекс каталога в памяти. Так сделано намеренно:
/// эндпоинты `/api/tracks/liked` и `/api/history` возвращают только идентификаторы,
/// а детали плейлистов приходят без обложек — всё это достраивается из индекса.
/// Для личной фонотеки объём заведомо небольшой.
actor CatalogRepository {

    private let api: APIClient
    private var index: [UUID: Track] = [:]
    /// Порядок, в котором каталог пришёл с сервера (по дате добавления, новые сверху).
    private var order: [UUID] = []
    private var loadTask: Task<[Track], Error>?
    private var isLoaded = false

    /// Верхний предел на случай, если фонотека внезапно окажется огромной:
    /// лучше показать часть, чем висеть на загрузке.
    private let pageSize = 100
    private let maximumTracks = 3000

    init(api: APIClient) {
        self.api = api
    }

    // MARK: - Каталог

    /// Весь каталог. Повторные вызовы отдают закэшированное, если не просить обновление.
    func catalog(forceRefresh: Bool = false) async throws -> [Track] {
        if isLoaded, !forceRefresh {
            return orderedTracks()
        }
        if let loadTask, !forceRefresh {
            return try await loadTask.value
        }

        let task = Task<[Track], Error> { [api, pageSize, maximumTracks] in
            var collected: [Track] = []
            var offset = 0
            while collected.count < maximumTracks {
                let page: TrackPageDTO = try await api.send(
                    Endpoint.tracks(offset: offset, limit: pageSize)
                )
                collected.append(contentsOf: page.tracks.toDomain())
                guard page.hasMore else { break }
                offset += pageSize
            }
            return collected
        }
        loadTask = task

        do {
            let tracks = try await task.value
            replaceIndex(with: tracks)
            isLoaded = true
            loadTask = nil
            return tracks
        } catch {
            loadTask = nil
            throw error
        }
    }

    /// Поиск идёт на сервер: он умеет искать по названию и артисту, а результаты
    /// заодно пополняют локальный индекс.
    func search(query: String, genre: String?) async throws -> [Track] {
        let page: TrackPageDTO = try await api.send(
            Endpoint.tracks(search: query, genre: genre, offset: 0, limit: pageSize)
        )
        let tracks = page.tracks.toDomain()
        merge(tracks)
        return tracks.map { applyLikeState(to: $0) }
    }

    func track(id: UUID) -> Track? {
        index[id]
    }

    /// Достраивает треки, пришедшие из плейлиста, данными каталога:
    /// бекенд отдаёт их без обложки, альбома и типа релиза.
    func hydrate(_ tracks: [Track]) -> [Track] {
        tracks.map { track in
            guard let known = index[track.id] else { return track }
            return track.hydrated(from: known)
        }
    }

    func releases() -> [Release] {
        orderedTracks().groupedIntoReleases()
    }

    func singles() -> [Track] {
        orderedTracks().singlesOnly()
    }

    func genres() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for track in orderedTracks() {
            guard let genre = track.genre?.trimmingCharacters(in: .whitespaces), !genre.isEmpty else { continue }
            if seen.insert(genre.lowercased()).inserted {
                result.append(genre)
            }
        }
        return result.sorted()
    }

    // MARK: - Лайки

    func likedTracks() async throws -> [Track] {
        _ = try await catalog()
        let response: TrackIDsDTO = try await api.send(Endpoint.likedTracks)
        let liked = Set(response.identifiers)

        for id in index.keys {
            index[id]?.isLiked = liked.contains(id)
        }
        // Порядок лайков сервер не сохраняет, поэтому показываем в порядке каталога.
        return orderedTracks().filter { liked.contains($0.id) }
    }

    /// Меняет лайк на сервере. Индекс обновляется сразу, чтобы UI не мигал;
    /// при ошибке значение возвращается назад.
    func setLiked(_ liked: Bool, trackID: UUID) async throws {
        let previous = index[trackID]?.isLiked
        index[trackID]?.isLiked = liked
        do {
            try await api.send(liked ? Endpoint.like(trackID: trackID) : Endpoint.unlike(trackID: trackID))
        } catch {
            if let previous { index[trackID]?.isLiked = previous }
            throw error
        }
    }

    func isLiked(_ trackID: UUID) -> Bool {
        index[trackID]?.isLiked ?? false
    }

    // MARK: - История

    /// Недавно прослушанное. Историю бекенд пишет сам при запросе стрима —
    /// клиенту ничего отправлять не нужно.
    func recentlyPlayed(limit: Int = 20) async throws -> [Track] {
        _ = try await catalog()
        let response: TrackIDsDTO = try await api.send(Endpoint.history(limit: limit))
        return response.identifiers.compactMap { index[$0] }
    }

    // MARK: - Внутреннее

    private func replaceIndex(with tracks: [Track]) {
        index = [:]
        order = []
        merge(tracks)
    }

    private func merge(_ tracks: [Track]) {
        for track in tracks {
            if index[track.id] == nil {
                order.append(track.id)
            }
            index[track.id] = track
        }
    }

    private func orderedTracks() -> [Track] {
        order.compactMap { index[$0] }
    }

    private func applyLikeState(to track: Track) -> Track {
        var copy = track
        copy.isLiked = index[track.id]?.isLiked ?? track.isLiked
        return copy
    }
}
