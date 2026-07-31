import SwiftUI

/// Лёгкое «вдавливание» при нажатии. Стиль для карточек и обложек, где обычная
/// подсветка кнопки выглядела бы грубо.
struct PressScaleButtonStyle: ButtonStyle {

    var scale: CGFloat = 0.96
    var haptic: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? scale : 1))
            .animation(Motion.snappy, value: configuration.isPressed)
            .sensoryFeedback(.selection, trigger: haptic && configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressScaleButtonStyle {
    static var pressScale: PressScaleButtonStyle { PressScaleButtonStyle() }

    static func pressScale(_ scale: CGFloat, haptic: Bool = true) -> PressScaleButtonStyle {
        PressScaleButtonStyle(scale: scale, haptic: haptic)
    }
}
