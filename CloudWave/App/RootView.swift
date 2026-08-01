import SwiftUI

/// Разводит приложение по трём состояниям: проверка сессии, вход, основной экран.
struct RootView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(SessionStore.self) private var session
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        ZStack {
            switch session.state {
            case .restoring:
                SplashView()
                    .transition(.opacity)
            case .signedOut:
                AuthView()
                    .transition(.opacity.combined(with: .scale(scale: 1.02)))
            case .signedIn:
                MainShell()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .cwAnimation(Motion.emphasis, value: session.state)
        .task {
            await session.restore()
        }
        .onChange(of: session.isSignedIn) { _, isSignedIn in
            if !isSignedIn {
                Task { await app.resetAfterSignOut() }
            }
        }
        // Ошибку воспроизведения обязательно показывать: молча замолчавший
        // плеер выглядит как поломка приложения без единой подсказки.
        .alert(
            String(localized: "Не удалось воспроизвести"),
            isPresented: Binding(
                get: { player.failureMessage != nil },
                set: { if !$0 { player.dismissFailure() } }
            )
        ) {
            Button(String(localized: "Понятно"), role: .cancel) { player.dismissFailure() }
        } message: {
            Text(player.failureMessage ?? "")
        }
    }
}

/// Экран на время проверки сохранённого токена.
struct SplashView: View {

    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Color.cwBackground.ignoresSafeArea()

            VStack(spacing: Spacing.xl) {
                Image(systemName: "waveform")
                    .font(.system(size: 56, weight: .medium))
                    .foregroundStyle(.tint)
                    .symbolEffect(.variableColor.iterative, isActive: true)
                    .scaleEffect(isPulsing ? 1.04 : 0.96)

                Text("CloudWave")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .task {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Загрузка CloudWave")
    }
}

#if DEBUG
#Preview("Сплэш") {
    SplashView()
}
#endif
