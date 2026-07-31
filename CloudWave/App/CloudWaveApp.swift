import SwiftUI

@main
struct CloudWaveApp: App {

    @State private var environment = AppEnvironment()
    @AppStorage("cloudwave.appearance") private var appearanceRaw = AppearanceChoice.system.rawValue
    @AppStorage("cloudwave.accent") private var accentRaw = AccentChoice.violet.rawValue

    private var appearance: AppearanceChoice {
        AppearanceChoice(rawValue: appearanceRaw) ?? .system
    }

    private var accent: AccentChoice {
        AccentChoice(rawValue: accentRaw) ?? .violet
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(environment.session)
                .environment(environment.player)
                .preferredColorScheme(appearance.colorScheme)
                .tint(accent.color)
        }
    }
}
