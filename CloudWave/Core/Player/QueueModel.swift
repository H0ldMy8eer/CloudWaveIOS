import Foundation

enum RepeatMode: String, CaseIterable, Sendable {
    case off, all, one

    var next: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }

    var symbolName: String {
        switch self {
        case .off, .all: "repeat"
        case .one: "repeat.1"
        }
    }

    var isActive: Bool { self != .off }
}

/// Очередь воспроизведения.
///
/// Своя модель вместо `AVQueuePlayer`: нужен полный контроль над перемешиванием,
/// повтором, вставкой «играть следующим» и перетаскиванием в списке очереди.
struct QueueModel: Sendable, Equatable {

    /// Активный порядок треков — перемешанный или исходный.
    private(set) var items: [Track] = []
    private(set) var currentIndex: Int?
    private(set) var isShuffled = false
    var repeatMode: RepeatMode = .off

    /// Исходный порядок, чтобы выключение перемешивания возвращало список как был.
    private var originalOrder: [Track] = []

    var current: Track? {
        guard let currentIndex, items.indices.contains(currentIndex) else { return nil }
        return items[currentIndex]
    }

    var isEmpty: Bool { items.isEmpty }

    /// Что заиграет дальше — для шита очереди.
    var upNext: [Track] {
        guard let currentIndex, currentIndex + 1 < items.count else { return [] }
        return Array(items[(currentIndex + 1)...])
    }

    /// Есть ли куда идти вперёд с учётом повтора.
    var canAdvance: Bool {
        guard let currentIndex else { return false }
        return currentIndex + 1 < items.count || repeatMode != .off
    }

    // MARK: - Запуск

    /// Ставит коллекцию в очередь и начинает с указанного трека.
    mutating func play(_ tracks: [Track], startingAt index: Int = 0, shuffled: Bool = false) {
        guard !tracks.isEmpty else {
            clear()
            return
        }
        let safeIndex = min(max(0, index), tracks.count - 1)
        originalOrder = tracks
        isShuffled = shuffled

        if shuffled {
            let starter = tracks[safeIndex]
            var rest = tracks
            rest.remove(at: safeIndex)
            items = [starter] + rest.shuffled()
            currentIndex = 0
        } else {
            items = tracks
            currentIndex = safeIndex
        }
    }

    mutating func clear() {
        items = []
        originalOrder = []
        currentIndex = nil
    }

    // MARK: - Переходы

    /// Следующий трек с учётом режима повтора.
    ///
    /// При `.one` индекс не двигается: повтор одного трека — это задача плеера,
    /// перемотать текущий элемент в начало.
    @discardableResult
    mutating func advance(userInitiated: Bool = false) -> Track? {
        guard let index = currentIndex, !items.isEmpty else { return nil }

        if repeatMode == .one, !userInitiated {
            return current
        }
        if index + 1 < items.count {
            currentIndex = index + 1
            return current
        }
        if repeatMode == .all || (repeatMode == .one && userInitiated) {
            currentIndex = 0
            return current
        }
        return nil
    }

    /// Предыдущий трек. Возврат с первого трека при включённом повторе
    /// перекидывает в конец очереди.
    @discardableResult
    mutating func rewind() -> Track? {
        guard let index = currentIndex, !items.isEmpty else { return nil }
        if index > 0 {
            currentIndex = index - 1
            return current
        }
        if repeatMode != .off {
            currentIndex = items.count - 1
            return current
        }
        return current
    }

    @discardableResult
    mutating func jump(to index: Int) -> Track? {
        guard items.indices.contains(index) else { return nil }
        currentIndex = index
        return current
    }

    @discardableResult
    mutating func jump(to trackID: UUID) -> Track? {
        guard let index = items.firstIndex(where: { $0.id == trackID }) else { return nil }
        return jump(to: index)
    }

    // MARK: - Правка очереди

    /// Вставляет трек сразу после текущего.
    mutating func playNext(_ track: Track) {
        guard let index = currentIndex else {
            play([track])
            return
        }
        removeDuplicate(of: track.id, keepingIndex: index)
        let target = min((currentIndex ?? index) + 1, items.count)
        items.insert(track, at: target)
        originalOrder.insert(track, at: min(target, originalOrder.count))
    }

    mutating func append(_ track: Track) {
        guard currentIndex != nil else {
            play([track])
            return
        }
        removeDuplicate(of: track.id, keepingIndex: currentIndex)
        items.append(track)
        originalOrder.append(track)
    }

    mutating func move(from source: Int, to destination: Int) {
        guard items.indices.contains(source), destination >= 0, destination <= items.count else { return }
        let currentID = current?.id
        let track = items.remove(at: source)
        let adjusted = destination > source ? destination - 1 : destination
        items.insert(track, at: min(adjusted, items.count))
        if let currentID {
            currentIndex = items.firstIndex { $0.id == currentID } ?? currentIndex
        }
    }

    /// Убирает трек из очереди.
    /// - Returns: `true`, если удалили тот трек, который сейчас играет —
    ///   плееру нужно переключиться.
    @discardableResult
    mutating func remove(at index: Int) -> Bool {
        guard items.indices.contains(index), let currentIndex else { return false }
        let removingCurrent = index == currentIndex
        let removed = items.remove(at: index)
        originalOrder.removeAll { $0.id == removed.id }

        if items.isEmpty {
            self.currentIndex = nil
            return removingCurrent
        }
        if index < currentIndex {
            self.currentIndex = currentIndex - 1
        } else if removingCurrent {
            self.currentIndex = min(currentIndex, items.count - 1)
        }
        return removingCurrent
    }

    // MARK: - Перемешивание

    /// Включает и выключает перемешивание, оставляя текущий трек играть.
    mutating func setShuffled(_ shuffled: Bool) {
        guard shuffled != isShuffled else { return }
        isShuffled = shuffled

        guard let playing = current else {
            items = shuffled ? items.shuffled() : originalOrder
            return
        }

        if shuffled {
            var rest = items
            rest.removeAll { $0.id == playing.id }
            items = [playing] + rest.shuffled()
            currentIndex = 0
        } else {
            items = originalOrder
            currentIndex = originalOrder.firstIndex { $0.id == playing.id } ?? 0
        }
    }

    mutating func toggleShuffle() {
        setShuffled(!isShuffled)
    }

    /// Обновляет состояние лайка у трека в очереди, чтобы плеер и списки
    /// не расходились.
    mutating func updateLike(trackID: UUID, isLiked: Bool) {
        if let index = items.firstIndex(where: { $0.id == trackID }) {
            items[index].isLiked = isLiked
        }
        if let index = originalOrder.firstIndex(where: { $0.id == trackID }) {
            originalOrder[index].isLiked = isLiked
        }
    }

    // MARK: - Внутреннее

    /// «Играть следующим» для трека, который уже в очереди, должен переместить
    /// его, а не задвоить.
    private mutating func removeDuplicate(of trackID: UUID, keepingIndex: Int?) {
        guard let existing = items.firstIndex(where: { $0.id == trackID }) else { return }
        guard existing != keepingIndex else { return }
        items.remove(at: existing)
        originalOrder.removeAll { $0.id == trackID }
        if let index = currentIndex, existing < index {
            currentIndex = index - 1
        }
    }
}
