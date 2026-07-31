import CoreGraphics
import SwiftUI
import UIKit

/// Цвет палитры в виде обычных компонент — чтобы структура спокойно ездила
/// между акторами.
struct PaletteColor: Sendable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    /// Насколько цвет «живой»: пригодно для отбора выразительных оттенков.
    var vibrancy: Double {
        let maxComponent = max(red, green, blue)
        let minComponent = min(red, green, blue)
        let saturation = maxComponent > 0 ? (maxComponent - minComponent) / maxComponent : 0
        // Слишком тёмные и слишком светлые цвета делают фон грязным.
        let brightnessScore = 1 - abs(maxComponent - 0.55) * 1.4
        return saturation * max(0, brightnessScore)
    }

    func darkened(by amount: Double) -> PaletteColor {
        PaletteColor(
            red: red * (1 - amount),
            green: green * (1 - amount),
            blue: blue * (1 - amount)
        )
    }
}

/// Палитра обложки для фона плеера.
struct ArtworkPalette: Sendable, Hashable {

    var colors: [PaletteColor]

    static let fallback = ArtworkPalette(colors: [
        PaletteColor(red: 0.35, green: 0.16, blue: 0.58),
        PaletteColor(red: 0.20, green: 0.12, blue: 0.36),
        PaletteColor(red: 0.11, green: 0.08, blue: 0.20),
    ])

    /// Ровно девять цветов для сетки MeshGradient 3×3.
    var meshColors: [Color] {
        let source = colors.isEmpty ? Self.fallback.colors : colors
        return (0..<9).map { index in
            let base = source[index % source.count]
            // Углы приглушаем, чтобы центр читался как источник света.
            let corner = [0, 2, 6, 8].contains(index)
            return (corner ? base.darkened(by: 0.35) : base).color
        }
    }
}

/// Считает и кэширует палитры. Разбор картинки не бесплатный, а обложка у трека
/// не меняется — поэтому результат живёт до конца сессии.
actor ArtworkPaletteCache {

    static let shared = ArtworkPaletteCache()

    private var cache: [UUID: ArtworkPalette] = [:]

    func palette(for track: Track) async -> ArtworkPalette {
        if let cached = cache[track.id] { return cached }
        guard let url = track.coverURL,
              let image = await ImageLoader.shared.image(for: url, targetPixels: 128),
              let extracted = Self.extract(from: image)
        else {
            cache[track.id] = .fallback
            return .fallback
        }
        cache[track.id] = extracted
        return extracted
    }

    /// Уменьшает обложку до сетки и отбирает несколько выразительных оттенков.
    private static func extract(from image: UIImage) -> ArtworkPalette? {
        guard let cgImage = image.cgImage else { return nil }

        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let context = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        // Складываем похожие цвета в общие корзины, иначе получим 256 почти
        // одинаковых оттенков.
        var buckets: [Int: (sum: SIMD3<Double>, count: Int)] = [:]
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255
            let g = Double(pixels[index + 1]) / 255
            let b = Double(pixels[index + 2]) / 255

            let key = (Int(r * 5) * 36) + (Int(g * 5) * 6) + Int(b * 5)
            let existing = buckets[key] ?? (SIMD3<Double>(0, 0, 0), 0)
            buckets[key] = (existing.sum + SIMD3(r, g, b), existing.count + 1)
        }

        let candidates = buckets.values
            .map { bucket -> PaletteColor in
                let average = bucket.sum / Double(bucket.count)
                return PaletteColor(red: average.x, green: average.y, blue: average.z)
            }

        // Сначала самые выразительные, при равенстве — просто самые заметные.
        let ranked = candidates
            .sorted { $0.vibrancy > $1.vibrancy }
            .prefix(4)

        let chosen = ranked.isEmpty ? ArtworkPalette.fallback.colors : Array(ranked)
        return ArtworkPalette(colors: chosen)
    }
}
