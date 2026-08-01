import SwiftUI

/// Обложка с плейсхолдером и мягким проявлением.
///
/// Не `AsyncImage`: нужен собственный кэш с даунсэмплингом, иначе прокрутка
/// каталога упирается в декодирование полноразмерных картинок.
struct RemoteArtwork: View {

    let url: URL?
    /// Идентификатор для детерминированного плейсхолдера.
    let seed: UUID
    var cornerRadius: CGFloat = Radius.artwork

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let side = max(proxy.size.width, proxy.size.height)
            ZStack {
                PlaceholderArtwork(seed: seed)
                    .opacity(image == nil ? 1 : 0)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            // Жёсткая рамка со срезом: у неквадратной обложки scaledToFill
            // растягивает картинку за пределы ячейки, и она вылезает за скругление.
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .animation(Motion.gentle, value: image == nil)
            .task(id: url) {
                await load(side: side)
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        .contentShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }

    private func load(side: CGFloat) async {
        guard let url else {
            image = nil
            return
        }
        let pixels = side * displayScale
        let loaded = await ImageLoader.shared.image(for: url, targetPixels: pixels)
        guard !Task.isCancelled else { return }
        image = loaded
    }
}

/// Плейсхолдер на случай, когда обложки нет: спокойный градиент плюс волна.
struct PlaceholderArtwork: View {

    let seed: UUID

    var body: some View {
        let pair = Color.placeholderPair(seed: seed)
        LinearGradient(
            colors: [pair.0, pair.1],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            GeometryReader { proxy in
                Image(systemName: "waveform")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: proxy.size.width * 0.38)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Обложка плейлиста: мозаика из треков, а пока они не загрузились —
/// иконка, которую пользователь выбрал при создании.
struct PlaylistArtwork: View {

    let playlist: Playlist

    var body: some View {
        Group {
            if let tracks = playlist.tracks, !tracks.isEmpty {
                ArtworkMosaic(tracks: tracks, cornerRadius: Radius.artworkSmall)
            } else {
                Image(systemName: playlist.symbolName)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.cwSecondaryBackground, in: .rect(cornerRadius: Radius.artworkSmall))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Мозаика 2×2 из обложек — для плейлистов, где одной обложки нет.
struct ArtworkMosaic: View {

    let tracks: [Track]
    var cornerRadius: CGFloat = Radius.artwork

    var body: some View {
        let items = Array(tracks.prefix(4))
        Group {
            if items.count >= 4 {
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        cell(items[0])
                        cell(items[1])
                    }
                    GridRow {
                        cell(items[2])
                        cell(items[3])
                    }
                }
            } else if let first = items.first {
                cell(first)
            } else {
                PlaceholderArtwork(seed: UUID())
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
    }

    private func cell(_ track: Track) -> some View {
        RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: 0)
    }
}

#if DEBUG
#Preview("Плейсхолдер") {
    HStack(spacing: Spacing.l) {
        PlaceholderArtwork(seed: UUID())
            .frame(width: 120, height: 120)
            .clipShape(.rect(cornerRadius: Radius.artwork))
        ArtworkMosaic(tracks: Track.previewList)
            .frame(width: 120, height: 120)
    }
    .padding()
}
#endif
