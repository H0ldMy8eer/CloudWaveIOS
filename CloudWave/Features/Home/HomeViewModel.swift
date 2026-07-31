import Observation

@MainActor
@Observable
final class HomeViewModel {

    private(set) var recentlyPlayed: [Track] = []
    private(set) var releases: [Release] = []
    private(set) var singles: [Track] = []
    private(set) var genres: [String] = []
    private(set) var isLoading = true
    private(set) var error: Error?

    private var hasLoaded = false

    var isEmpty: Bool {
        releases.isEmpty && singles.isEmpty && recentlyPlayed.isEmpty
    }

    func load(_ app: AppEnvironment, force: Bool = false) async {
        if hasLoaded, !force { return }
        if !hasLoaded { isLoading = true }
        error = nil

        do {
            _ = try await app.catalog.catalog(forceRefresh: force)
            releases = await app.catalog.releases()
            singles = await app.catalog.singles()
            genres = await app.catalog.genres()
            // История не критична: если она не пришла, экран всё равно полезен.
            recentlyPlayed = (try? await app.catalog.recentlyPlayed()) ?? []
            hasLoaded = true
        } catch {
            self.error = error
        }
        isLoading = false
    }

    /// Все треки каталога в порядке отображения — используется, когда трек
    /// запускают из ленты синглов и очередь должна продолжиться.
    func allTracks() -> [Track] {
        singles + releases.flatMap(\.tracks)
    }
}
