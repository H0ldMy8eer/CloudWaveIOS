import Foundation
import Testing

@testable import CloudWave

@Suite("Группировка каталога в релизы")
struct CatalogGroupingTests {

    private func track(
        title: String,
        artist: String = "Aurora Bloom",
        album: String? = nil,
        type: ReleaseType = .single
    ) -> Track {
        Track(
            id: UUID(),
            title: title,
            artist: artist,
            genre: "Synthwave",
            album: album,
            releaseType: type,
            durationSeconds: 200,
            hasCover: true,
            isLiked: false
        )
    }

    @Test("Треки одного альбома собираются в один релиз")
    func groupsAlbumTracks() {
        let tracks = [
            track(title: "Первый", album: "Midnight Signals", type: .album),
            track(title: "Второй", album: "Midnight Signals", type: .album),
            track(title: "Третий", album: "Midnight Signals", type: .album),
        ]

        let releases = tracks.groupedIntoReleases()

        #expect(releases.count == 1)
        #expect(releases[0].tracks.count == 3)
        #expect(releases[0].title == "Midnight Signals")
    }

    @Test("Одинаковый альбом у разных исполнителей не смешивается")
    func doesNotMergeDifferentArtists() {
        let tracks = [
            track(title: "A", artist: "Первый", album: "Greatest Hits", type: .album),
            track(title: "B", artist: "Второй", album: "Greatest Hits", type: .album),
        ]

        #expect(tracks.groupedIntoReleases().count == 2)
    }

    @Test("Синглы не попадают в релизы, даже если у них указан альбом")
    func singlesStayOutOfReleases() {
        let tracks = [
            track(title: "Одиночка", album: "Что-то", type: .single),
            track(title: "Ещё одна", type: .single),
        ]

        #expect(tracks.groupedIntoReleases().isEmpty)
        #expect(tracks.singlesOnly().count == 2)
    }

    @Test("Регистр в названии альбома не создаёт дубликаты")
    func albumNameIsCaseInsensitive() {
        let tracks = [
            track(title: "A", album: "Neon Nights", type: .album),
            track(title: "B", album: "neon nights", type: .album),
        ]

        #expect(tracks.groupedIntoReleases().count == 1)
    }

    @Test("Порядок релизов повторяет порядок каталога")
    func preservesCatalogOrder() {
        let tracks = [
            track(title: "Свежий", album: "Новый", type: .album),
            track(title: "Старый", album: "Прошлый", type: .ep),
            track(title: "Ещё свежий", album: "Новый", type: .album),
        ]

        let releases = tracks.groupedIntoReleases()

        #expect(releases.map(\.title) == ["Новый", "Прошлый"])
        #expect(releases[0].tracks.count == 2)
    }

    @Test("Пустое название альбома не собирает релиз")
    func blankAlbumIsIgnored() {
        let tracks = [
            track(title: "A", album: "   ", type: .album),
            track(title: "B", album: nil, type: .ep),
        ]

        #expect(tracks.groupedIntoReleases().isEmpty)
        #expect(tracks.singlesOnly().count == 2)
    }

    @Test("Неизвестный тип релиза считается синглом")
    func unknownReleaseTypeFallsBackToSingle() {
        #expect(ReleaseType(rawBackendValue: "compilation") == .single)
        #expect(ReleaseType(rawBackendValue: nil) == .single)
        #expect(ReleaseType(rawBackendValue: "ALBUM") == .album)
        #expect(ReleaseType(rawBackendValue: "Ep") == .ep)
    }

    @Test("Длительность коллекции суммируется")
    func totalDurationIsSummed() {
        let tracks = [
            track(title: "A", album: "X", type: .album),
            track(title: "B", album: "X", type: .album),
        ]

        #expect(tracks.groupedIntoReleases()[0].totalDurationSeconds == 400)
    }

    @Test("Форматирование времени")
    func timeFormatting() {
        #expect(TimeFormatter.clock(seconds: 214) == "3:34")
        #expect(TimeFormatter.clock(seconds: 3671) == "1:01:11")
        // Нет длительности — пусто, а не прочерк: это пробел в данных,
        // а не ошибка приложения.
        #expect(TimeFormatter.clock(seconds: nil) == "")
        #expect(TimeFormatter.clock(seconds: 0) == "")
        #expect(TimeFormatter.remaining(elapsed: 14, duration: 214) == "-3:20")
    }
}
