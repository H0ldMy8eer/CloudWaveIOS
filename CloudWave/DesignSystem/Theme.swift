import SwiftUI

/// Акцентные цвета — те же пять, что предлагает веб-версия в настройках вида.
enum AccentChoice: String, CaseIterable, Identifiable, Sendable {
    case violet, green, cyan, pink, amber

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .violet: Color("AccentViolet")
        case .green: Color("AccentGreen")
        case .cyan: Color("AccentCyan")
        case .pink: Color("AccentPink")
        case .amber: Color("AccentAmber")
        }
    }

    var localizedName: String {
        switch self {
        case .violet: String(localized: "Фиолетовый")
        case .green: String(localized: "Зелёный")
        case .cyan: String(localized: "Бирюзовый")
        case .pink: String(localized: "Розовый")
        case .amber: String(localized: "Янтарный")
        }
    }
}

/// Выбор темы оформления.
enum AppearanceChoice: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var localizedName: String {
        switch self {
        case .system: String(localized: "Системная")
        case .light: String(localized: "Светлая")
        case .dark: String(localized: "Тёмная")
        }
    }
}

extension Color {
    /// Фон под контентом. Стекло обязано «видеть» под собой настоящий контент,
    /// поэтому здесь именно системный фон, а не собственная заливка.
    static let cwBackground = Color(.systemBackground)
    static let cwSecondaryBackground = Color(.secondarySystemBackground)
    static let cwGroupedBackground = Color(.systemGroupedBackground)

    /// Детерминированная пара цветов для плейсхолдера обложки: у одного трека
    /// плейсхолдер всегда один и тот же.
    static func placeholderPair(seed: UUID) -> (Color, Color) {
        let hash = abs(seed.hashValue)
        let hue = Double(hash % 360) / 360
        let secondHue = (hue + 0.12).truncatingRemainder(dividingBy: 1)
        return (
            Color(hue: hue, saturation: 0.45, brightness: 0.55),
            Color(hue: secondHue, saturation: 0.55, brightness: 0.38)
        )
    }
}
