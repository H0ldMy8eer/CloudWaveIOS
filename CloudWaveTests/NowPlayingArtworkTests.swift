import MediaPlayer
import Testing
import UIKit

@testable import CloudWave

/// Регрессия на вылет при запуске трека.
///
/// MediaPlayer запрашивает картинку для экрана блокировки со своей внутренней
/// очереди. Пока обработчик создавался в контексте главного актора, он наследовал
/// изоляцию, и рантайм убивал процесс на `dispatch_assert_queue` — приложение
/// падало ровно в момент начала воспроизведения.
@Suite("Обложка для экрана блокировки")
struct NowPlayingArtworkTests {

    private func makeImage() -> UIImage {
        let size = CGSize(width: 24, height: 24)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemPurple.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    @Test("Обработчик вызывается вне главного актора и не роняет процесс")
    func artworkHandlerSurvivesOffMainActor() async {
        let source = makeImage()
        let artwork = NowPlayingCenter.makeArtwork(from: source)

        // Тот же путь, которым идёт MediaPlayer: запрос картинки с фоновой очереди.
        let delivered = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let image = artwork.image(at: CGSize(width: 24, height: 24))
                continuation.resume(returning: image)
            }
        }

        #expect(delivered != nil)
    }

    @Test("Размер обложки берётся из исходной картинки")
    func artworkKeepsBounds() {
        let artwork = NowPlayingCenter.makeArtwork(from: makeImage())

        #expect(artwork.bounds.width == 24)
        #expect(artwork.bounds.height == 24)
    }
}
