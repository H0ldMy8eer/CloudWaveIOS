import Observation
import SwiftUI

/// Сборка сервисов приложения. Создаётся один раз и раздаётся экранам через
/// `@Environment` — своего DI-контейнера проекту такого размера не нужно.
@MainActor
@Observable
final class AppEnvironment {

    let tokens: TokenProvider
    let api: APIClient
    let session: SessionStore
    let catalog: CatalogRepository
    let playlists: PlaylistRepository
    let player: PlayerEngine

    init() {
        let tokens = TokenProvider()
        let api = APIClient(tokens: tokens)
        let catalog = CatalogRepository(api: api)

        self.tokens = tokens
        self.api = api
        self.catalog = catalog
        self.session = SessionStore(api: api, tokens: tokens)
        self.playlists = PlaylistRepository(api: api, catalog: catalog)
        self.player = PlayerEngine(tokens: tokens)

        // Лайк из плеера должен доезжать до каталога, иначе списки разойдутся.
        self.player.onLikeToggled = { [catalog] trackID, isLiked in
            try? await catalog.setLiked(isLiked, trackID: trackID)
        }
    }

    /// Сброс при выходе из аккаунта: чужие треки и очередь показывать нельзя.
    func resetAfterSignOut() async {
        player.clearQueue()
        await playlists.clearCache()
    }
}

// Раздаётся через `.environment(appEnvironment)` и читается как
// `@Environment(AppEnvironment.self)`. Отдельный EnvironmentKey тут не нужен —
// со значением по умолчанию он бы молча создал второй набор сервисов.
