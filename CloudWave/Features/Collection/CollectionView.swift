import SwiftUI

/// Экран релиза или плейлиста: растягивающаяся обложка, кнопки запуска и список треков.
struct CollectionView: View {

    enum Source: Hashable {
        case release(Release)
        case playlist(Playlist)
    }

    let source: Source

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var tracks: [Track] = []
    @State private var isLoading = false
    @State private var error: Error?
    @Namespace private var actionsNamespace

    private var title: String {
        switch source {
        case .release(let release): release.title
        case .playlist(let playlist): playlist.name
        }
    }

    private var subtitle: String {
        switch source {
        case .release(let release): release.artist
        case .playlist(let playlist):
            playlist.description.isEmpty
                ? String(localized: "Плейлист")
                : playlist.description
        }
    }

    private var metadata: String {
        let count = String(localized: "\(tracks.count) треков")
        let duration = TimeFormatter.summary(totalSeconds: tracks.reduce(0) { $0 + ($1.durationSeconds ?? 0) })
        return duration.isEmpty ? count : "\(count) · \(duration)"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xl) {
                header
                actions

                if isLoading, tracks.isEmpty {
                    VStack(spacing: Spacing.m) {
                        ForEach(0..<6, id: \.self) { _ in TrackRowSkeleton() }
                    }
                    .padding(.horizontal, Spacing.screenEdge)
                } else if let error, tracks.isEmpty {
                    ErrorStateView(error: error) {
                        Task { await load(force: true) }
                    }
                    .frame(minHeight: 220)
                } else {
                    trackList
                }
            }
            .padding(.bottom, Layout.playerClearance)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load(force: true) }
    }

    // MARK: - Части экрана

    private var header: some View {
        VStack(spacing: Spacing.l) {
            artwork
                .frame(width: 220, height: 220)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 10)

            VStack(spacing: Spacing.xs) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(metadata)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, Spacing.screenEdge)
        .padding(.top, Spacing.l)
    }

    @ViewBuilder
    private var artwork: some View {
        switch source {
        case .release(let release):
            RemoteArtwork(
                url: release.coverTrack?.coverURL,
                seed: release.coverTrack?.id ?? UUID(),
                cornerRadius: Radius.card
            )
        case .playlist:
            ArtworkMosaic(tracks: tracks, cornerRadius: Radius.card)
        }
    }

    /// Кнопки запуска в общем стеклянном контейнере — при появлении они
    /// «слипаются», как задумано в системе Liquid Glass.
    private var actions: some View {
        GlassEffectContainer(spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Button {
                    player.play(tracks)
                } label: {
                    Label(String(localized: "Слушать"), systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 26)
                }
                .buttonStyle(.glassProminent)
                .glassEffectID("collection.play", in: actionsNamespace)

                Button {
                    player.shuffleAll(tracks)
                } label: {
                    Label(String(localized: "Перемешать"), systemImage: "shuffle")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 26)
                }
                .buttonStyle(.glass)
                .glassEffectID("collection.shuffle", in: actionsNamespace)
            }
            .controlSize(.large)
        }
        .disabled(tracks.isEmpty)
        .padding(.horizontal, Spacing.screenEdge)
    }

    private var trackList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                TrackRow(
                    track: track,
                    isPlaying: player.isPlaying,
                    isCurrent: player.currentTrack?.id == track.id,
                    trackNumber: index + 1,
                    showsArtwork: isPlaylist,
                    onTap: { player.play(track: track, within: tracks) },
                    onLike: { toggleLike(track) }
                )
                .padding(.horizontal, Spacing.screenEdge)
                .trackActions(
                    track: track,
                    collection: tracks,
                    onRemoveFromPlaylist: isPlaylist ? { remove(track) } : nil
                )

                if track.id != tracks.last?.id {
                    Divider()
                        .padding(.leading, Spacing.screenEdge + (isPlaylist ? Layout.rowArtwork + Spacing.m : 28 + Spacing.m))
                }
            }
        }
    }

    private var isPlaylist: Bool {
        if case .playlist = source { return true }
        return false
    }

    // MARK: - Данные

    private func load(force: Bool = false) async {
        switch source {
        case .release(let release):
            tracks = await app.catalog.hydrate(release.tracks)
        case .playlist(let playlist):
            isLoading = true
            error = nil
            do {
                let loaded = try await app.playlists.playlist(id: playlist.id, forceRefresh: force)
                tracks = loaded.tracks ?? []
            } catch {
                self.error = error
            }
            isLoading = false
        }
    }

    private func toggleLike(_ track: Track) {
        let newValue = !track.isLiked
        if let index = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[index].isLiked = newValue
        }
        player.syncLike(trackID: track.id, isLiked: newValue)
        Task {
            try? await app.catalog.setLiked(newValue, trackID: track.id)
        }
    }

    private func remove(_ track: Track) {
        guard case .playlist(let playlist) = source else { return }
        withAnimation(Motion.snappy) {
            tracks.removeAll { $0.id == track.id }
        }
        Task {
            try? await app.playlists.removeTrack(track.id, from: playlist.id)
        }
    }
}

/// Все треки одного жанра.
struct GenreView: View {

    let genre: String

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var tracks: [Track] = []
    @State private var isLoading = true

    var body: some View {
        List {
            ForEach(tracks) { track in
                TrackRow(
                    track: track,
                    isPlaying: player.isPlaying,
                    isCurrent: player.currentTrack?.id == track.id,
                    onTap: { player.play(track: track, within: tracks) }
                )
                .trackActions(track: track, collection: tracks)
            }
        }
        .listStyle(.plain)
        .overlay {
            if isLoading {
                ProgressView()
            } else if tracks.isEmpty {
                EmptyStateView(
                    symbol: "music.note",
                    title: String(localized: "В этом жанре пусто")
                )
            }
        }
        .navigationTitle(genre)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            tracks = (try? await app.catalog.search(query: "", genre: genre)) ?? []
            isLoading = false
        }
    }
}
