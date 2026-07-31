import Foundation

struct Playlist: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    /// Имя иконки с бекенда (общее с вебом). Маппится в SF Symbol.
    var icon: String
    var description: String
    /// Заполняется только после загрузки деталей плейлиста.
    var tracks: [Track]?

    var trackCount: Int? { tracks?.count }

    /// SF Symbol для иконки плейлиста. Названия с бекенда произвольные, поэтому
    /// незнакомые сводим к нейтральной ноте.
    var symbolName: String {
        switch icon.lowercased() {
        case "music", "note": "music.note"
        case "heart", "love": "heart.fill"
        case "star", "favorite": "star.fill"
        case "fire", "hot": "flame.fill"
        case "chill", "moon", "night": "moon.stars.fill"
        case "workout", "run", "energy": "bolt.fill"
        case "party": "party.popper.fill"
        case "headphones": "headphones"
        case "guitar", "rock": "guitars.fill"
        case "wave", "cloud": "waveform"
        default: "music.note.list"
        }
    }
}

#if DEBUG
extension Playlist {
    static func preview(name: String = "Вечерний драйв", icon: String = "moon") -> Playlist {
        Playlist(
            id: UUID(),
            name: name,
            icon: icon,
            description: "Треки для долгой дороги",
            tracks: Track.previewList
        )
    }
}
#endif
