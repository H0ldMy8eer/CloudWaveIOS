import Foundation

/// Альбом или EP, собранный из треков каталога. Отдельного эндпоинта для
/// релизов у бекенда нет, поэтому группировку делает клиент — так же, как
/// это устроено в вебе и в Android-клиенте.
struct Release: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let artist: String
    let type: ReleaseType
    let tracks: [Track]

    var coverTrack: Track? {
        tracks.first(where: { $0.hasCover }) ?? tracks.first
    }

    var totalDurationSeconds: Int {
        tracks.reduce(0) { $0 + ($1.durationSeconds ?? 0) }
    }

    var subtitle: String {
        let count = String(
            localized: "\(tracks.count) треков",
            comment: "Количество треков в релизе"
        )
        return "\(type.localizedName) · \(count)"
    }
}

extension Array where Element == Track {

    /// Схлопывает треки в релизы, сохраняя порядок первого появления —
    /// каталог приходит отсортированным по дате добавления, и этот порядок
    /// имеет смысл сохранить для секции «Новые релизы».
    func groupedIntoReleases() -> [Release] {
        var order: [String] = []
        var buckets: [String: [Track]] = [:]

        for track in self {
            guard let key = track.releaseKey else { continue }
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(track)
        }

        return order.compactMap { key in
            guard let tracks = buckets[key], let first = tracks.first else { return nil }
            return Release(
                id: key,
                title: first.album ?? first.title,
                artist: first.artist,
                type: first.releaseType,
                tracks: tracks
            )
        }
    }

    /// Треки, которые не входят ни в один альбом или EP.
    func singlesOnly() -> [Track] {
        filter { $0.releaseKey == nil }
    }
}
