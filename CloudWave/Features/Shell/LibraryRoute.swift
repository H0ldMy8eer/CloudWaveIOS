import SwiftUI

/// Пункты назначения внутри стеков навигации. Один общий enum на все вкладки —
/// экраны переиспользуются, а стек у каждой вкладки свой.
enum LibraryRoute: Hashable {
    case release(Release)
    case playlist(Playlist)
    case genre(String)
    case favorites
    case history

    @ViewBuilder
    func destination(namespace: Namespace.ID) -> some View {
        switch self {
        case .release(let release):
            CollectionView(source: .release(release))
                .navigationTransition(.zoom(sourceID: release.id, in: namespace))
        case .playlist(let playlist):
            CollectionView(source: .playlist(playlist))
        case .genre(let genre):
            GenreView(genre: genre)
        // Заголовок ставится здесь, а не внутри экранов: те же самые вью
        // показываются сегментами внутри «Библиотеки», где заголовок свой.
        case .favorites:
            FavoritesView()
                .navigationTitle(String(localized: "Любимые"))
                .navigationBarTitleDisplayMode(.inline)
        case .history:
            HistoryView()
                .navigationTitle(String(localized: "История"))
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
