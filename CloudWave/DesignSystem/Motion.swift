import SwiftUI

/// Единый словарь движения. Все анимации в приложении берутся отсюда, чтобы
/// интерфейс ощущался как одна система, а не набор разнородных переходов.
enum Motion {

    /// Мелкие морфы: кнопки, чипы, переключатели.
    static let snappy = Animation.spring(response: 0.30, dampingFraction: 0.85)

    /// Заметные появления: мини-плеер, шиты, смена секций.
    static let emphasis = Animation.spring(response: 0.45, dampingFraction: 0.80)

    /// Скейл обложки между play и pause — самая «живая» пружина в приложении.
    static let artwork = Animation.spring(response: 0.50, dampingFraction: 0.70)

    /// Кроссфейды и смена текста, где пружина была бы лишней.
    static let gentle = Animation.easeInOut(duration: 0.25)

    /// Версия анимации с учётом «Уменьшения движения»: пружины схлопываются в
    /// короткий фейд, чтобы UI оставался понятным, но не прыгал.
    static func adapting(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? gentle : animation
    }
}

extension View {

    /// Анимация, автоматически уважающая системную настройку Reduce Motion.
    func cwAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(AccessibleAnimation(animation: animation, value: value))
    }
}

private struct AccessibleAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(Motion.adapting(animation, reduceMotion: reduceMotion), value: value)
    }
}
