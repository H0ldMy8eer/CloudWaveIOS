import SwiftUI

/// Сетка отступов. Всё кратно 4 — иначе интерфейс «плывёт».
enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32

    /// Горизонтальные поля экрана.
    static let screenEdge: CGFloat = 16
}

enum Radius {
    static let artworkSmall: CGFloat = 8
    static let artwork: CGFloat = 12
    static let card: CGFloat = 16
    static let sheet: CGFloat = 28
}

enum Layout {
    /// Минимальный размер интерактивной цели по HIG.
    static let minimumTapTarget: CGFloat = 44
    static let rowArtwork: CGFloat = 52
    static let miniPlayerArtwork: CGFloat = 40
    static let cardArtwork: CGFloat = 152
    /// Запас снизу под мини-плеер и таб-бар, чтобы список не прятался под ними.
    static let playerClearance: CGFloat = 72
}
