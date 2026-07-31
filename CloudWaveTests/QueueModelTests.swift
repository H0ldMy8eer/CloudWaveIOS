import Foundation
import Testing

@testable import CloudWave

@Suite("Очередь воспроизведения")
struct QueueModelTests {

    private func makeTracks(_ count: Int) -> [Track] {
        (0..<count).map { index in
            Track(
                id: UUID(),
                title: "Трек \(index)",
                artist: "Исполнитель",
                genre: nil,
                album: "Альбом",
                releaseType: .album,
                durationSeconds: 180,
                hasCover: false,
                isLiked: false
            )
        }
    }

    @Test("Запуск коллекции начинается с выбранного трека")
    func playStartsAtIndex() {
        let tracks = makeTracks(5)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 2)

        #expect(queue.current?.id == tracks[2].id)
        #expect(queue.upNext.count == 2)
    }

    @Test("Индекс за границами не роняет очередь")
    func playClampsIndex() {
        let tracks = makeTracks(3)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 99)

        #expect(queue.current?.id == tracks[2].id)
    }

    @Test("Без повтора очередь заканчивается на последнем треке")
    func advanceStopsAtEnd() {
        let tracks = makeTracks(2)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 1)

        #expect(queue.advance() == nil)
        #expect(queue.canAdvance == false)
    }

    @Test("Повтор всей очереди возвращает к началу")
    func advanceWrapsWithRepeatAll() {
        let tracks = makeTracks(3)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 2)
        queue.repeatMode = .all

        #expect(queue.advance()?.id == tracks[0].id)
    }

    @Test("Повтор одного держит трек, но кнопка «вперёд» его пропускает")
    func repeatOneHoldsUnlessUserSkips() {
        let tracks = makeTracks(3)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 0)
        queue.repeatMode = .one

        #expect(queue.advance()?.id == tracks[0].id)
        #expect(queue.advance(userInitiated: true)?.id == tracks[1].id)
    }

    @Test("Перемешивание оставляет текущий трек играть")
    func shuffleKeepsCurrentTrack() {
        let tracks = makeTracks(10)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 4)
        let playing = queue.current

        queue.setShuffled(true)

        #expect(queue.current?.id == playing?.id)
        #expect(queue.items.count == tracks.count)
    }

    @Test("Выключение перемешивания возвращает исходный порядок")
    func unshuffleRestoresOriginalOrder() {
        let tracks = makeTracks(8)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 3)
        let playing = queue.current

        queue.setShuffled(true)
        queue.setShuffled(false)

        #expect(queue.items.map(\.id) == tracks.map(\.id))
        #expect(queue.current?.id == playing?.id)
    }

    @Test("«Играть следующим» вставляет сразу после текущего")
    func playNextInsertsAfterCurrent() {
        let tracks = makeTracks(4)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 0)

        let candidate = makeTracks(1)[0]
        queue.playNext(candidate)

        #expect(queue.upNext.first?.id == candidate.id)
    }

    @Test("«Играть следующим» перемещает трек, а не задваивает его")
    func playNextMovesExistingTrack() {
        let tracks = makeTracks(5)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 0)

        queue.playNext(tracks[4])

        #expect(queue.items.count == 5)
        #expect(queue.upNext.first?.id == tracks[4].id)
    }

    @Test("Удаление трека до текущего сохраняет то, что играет")
    func removeBeforeCurrentKeepsPlayback() {
        let tracks = makeTracks(5)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 3)
        let playing = queue.current

        let removedCurrent = queue.remove(at: 1)

        #expect(removedCurrent == false)
        #expect(queue.current?.id == playing?.id)
    }

    @Test("Удаление играющего трека сообщает плееру о переключении")
    func removeCurrentReportsSwitch() {
        let tracks = makeTracks(4)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 1)

        #expect(queue.remove(at: 1) == true)
        #expect(queue.current?.id == tracks[2].id)
    }

    @Test("Удаление последнего трека опустошает очередь")
    func removeLastEmptiesQueue() {
        let tracks = makeTracks(1)
        var queue = QueueModel()
        queue.play(tracks)

        #expect(queue.remove(at: 0) == true)
        #expect(queue.isEmpty)
        #expect(queue.current == nil)
    }

    @Test("Перетаскивание сохраняет текущий трек")
    func moveKeepsCurrentTrack() {
        let tracks = makeTracks(6)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 2)
        let playing = queue.current

        queue.move(from: 5, to: 0)

        #expect(queue.current?.id == playing?.id)
        #expect(queue.items.count == 6)
    }

    @Test("Возврат с первого трека без повтора остаётся на нём")
    func rewindAtStartStays() {
        let tracks = makeTracks(3)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 0)

        #expect(queue.rewind()?.id == tracks[0].id)
    }

    @Test("Возврат с первого трека при повторе уходит в конец")
    func rewindWrapsWithRepeat() {
        let tracks = makeTracks(3)
        var queue = QueueModel()
        queue.play(tracks, startingAt: 0)
        queue.repeatMode = .all

        #expect(queue.rewind()?.id == tracks[2].id)
    }

    @Test("Пустая коллекция очищает очередь")
    func playEmptyClears() {
        var queue = QueueModel()
        queue.play(makeTracks(3))
        queue.play([])

        #expect(queue.isEmpty)
        #expect(queue.current == nil)
    }
}
