import CryptoKit
import Foundation
import ImageIO
import UIKit

/// Загрузка и кэширование обложек.
///
/// Три уровня: память → диск → сеть. Картинки уменьшаются до нужного размера
/// прямо при декодировании: обложка 3000×3000 в ячейке 56 pt съедала бы 36 МБ
/// и роняла прокрутку.
actor ImageLoader {

    static let shared = ImageLoader()

    private let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    private var inFlight: [String: Task<UIImage?, Never>] = [:]
    private let directory: URL
    private let session: URLSession
    private let diskLimitBytes = 300 * 1024 * 1024

    init(session: URLSession = .shared) {
        self.session = session
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        self.directory = caches.appending(path: "covers", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// - Parameter targetPixels: сторона места под картинку в пикселях. Масштаб
    ///   экрана передаётся из представления через `@Environment(\.displayScale)` —
    ///   тянуть `UIScreen` из актора нельзя, он привязан к главному потоку.
    func image(for url: URL, targetPixels: CGFloat) async -> UIImage? {
        let pixels = max(64, targetPixels.rounded())
        let key = cacheKey(url: url, pixels: pixels)

        if let cached = memory.object(forKey: key as NSString) {
            return cached
        }
        if let running = inFlight[key] {
            return await running.value
        }

        let task = Task<UIImage?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.load(url: url, pixels: pixels, key: key)
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        return image
    }

    func clearCache() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Размер кэша на диске — показывается в настройках.
    func diskUsageBytes() -> Int {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else { return 0 }
        return entries.reduce(0) { total, url in
            total + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    // MARK: - Внутреннее

    private func load(url: URL, pixels: CGFloat, key: String) async -> UIImage? {
        let fileURL = directory.appending(path: key)

        if let data = try? Data(contentsOf: fileURL), let image = downsample(data: data, to: pixels) {
            store(image, for: key)
            return image
        }

        guard let data = await download(url) else { return nil }
        try? data.write(to: fileURL, options: .atomic)
        pruneDiskIfNeeded()

        guard let image = downsample(data: data, to: pixels) else { return nil }
        store(image, for: key)
        return image
    }

    private func download(_ url: URL) async -> Data? {
        do {
            // Обложки и аватары бекенд отдаёт без авторизации (permitAll),
            // поэтому заголовок здесь не нужен.
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }

    private func downsample(data: Data, to pixels: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as [CFString: Any] as CFDictionary

        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: thumbnail)
    }

    private func store(_ image: UIImage, for key: String) {
        let cost = Int(image.size.width * image.size.height * 4)
        memory.setObject(image, forKey: key as NSString, cost: cost)
    }

    private func cacheKey(url: URL, pixels: CGFloat) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let hex = digest.compactMap { String(format: "%02x", $0) }.joined()
        return "\(hex)-\(Int(pixels))"
    }

    /// Простой LRU по дате последнего доступа: удаляем самое старое, пока
    /// кэш не влезет в лимит.
    private func pruneDiskIfNeeded() {
        let keys: [URLResourceKey] = [.contentAccessDateKey, .fileSizeKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys
        ) else { return }

        var total = 0
        var files: [(url: URL, accessed: Date, size: Int)] = []
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: Set(keys)) else { continue }
            let size = values.fileSize ?? 0
            files.append((entry, values.contentAccessDate ?? .distantPast, size))
            total += size
        }
        guard total > diskLimitBytes else { return }

        for file in files.sorted(by: { $0.accessed < $1.accessed }) {
            try? FileManager.default.removeItem(at: file.url)
            total -= file.size
            if total <= diskLimitBytes { break }
        }
    }
}
