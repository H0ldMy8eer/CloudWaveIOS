import SwiftUI

enum TabSelection: Hashable {
    case home, library, profile, search
}

/// Оболочка приложения: вкладки со стеклянным баром, мини-плеер в нижнем
/// аксессуаре и полноэкранный плеер, раскрывающийся зумом из мини-плеера.
struct MainShell: View {

    @Environment(PlayerEngine.self) private var player

    @State private var selection: TabSelection = .home
    @State private var isPlayerPresented = false
    @Namespace private var playerNamespace

    var body: some View {
        TabView(selection: $selection) {
            Tab(String(localized: "Главная"), systemImage: "house", value: TabSelection.home) {
                HomeView()
            }

            Tab(String(localized: "Библиотека"), systemImage: "music.note.list", value: TabSelection.library) {
                LibraryView()
            }

            Tab(String(localized: "Профиль"), systemImage: "person.crop.circle", value: TabSelection.profile) {
                ProfileView()
            }

            // Роль .search переносит поле поиска в отдельную стеклянную капсулу
            // внизу — паттерн iOS 26.
            Tab(value: TabSelection.search, role: .search) {
                SearchView()
            }
        }
        // Бар сворачивается при прокрутке вниз, освобождая экран под контент.
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayerView(namespace: playerNamespace) {
                isPlayerPresented = true
            }
        }
        .fullScreenCover(isPresented: $isPlayerPresented) {
            FullPlayerView()
                .navigationTransition(.zoom(sourceID: PlayerTransition.id, in: playerNamespace))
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

/// Общий идентификатор для зум-перехода мини-плеер → полный плеер.
enum PlayerTransition {
    static let id = "cloudwave.player"
}
