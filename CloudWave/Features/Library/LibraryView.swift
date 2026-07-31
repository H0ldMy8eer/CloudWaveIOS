import SwiftUI

struct LibraryView: View {

    enum Segment: String, CaseIterable, Identifiable {
        case playlists, favorites, history

        var id: String { rawValue }

        var title: String {
            switch self {
            case .playlists: String(localized: "Плейлисты")
            case .favorites: String(localized: "Любимые")
            case .history: String(localized: "История")
            }
        }
    }

    @Environment(AppEnvironment.self) private var app

    @State private var segment: Segment = .playlists
    @State private var route: [LibraryRoute] = []
    @Namespace private var cardNamespace

    var body: some View {
        NavigationStack(path: $route) {
            VStack(spacing: 0) {
                Picker(String(localized: "Раздел"), selection: $segment) {
                    ForEach(Segment.allCases) { segment in
                        Text(segment.title).tag(segment)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.screenEdge)
                .padding(.bottom, Spacing.s)

                Group {
                    switch segment {
                    case .playlists: PlaylistsView()
                    case .favorites: FavoritesView()
                    case .history: HistoryView()
                    }
                }
                .transition(.opacity)
            }
            .cwAnimation(Motion.gentle, value: segment)
            .navigationTitle(String(localized: "Библиотека"))
            .navigationDestination(for: LibraryRoute.self) { route in
                route.destination(namespace: cardNamespace)
            }
        }
    }
}

/// Список плейлистов пользователя.
struct PlaylistsView: View {

    @Environment(AppEnvironment.self) private var app

    @State private var playlists: [Playlist] = []
    @State private var isLoading = true
    @State private var error: Error?
    @State private var isCreating = false
    @State private var newName = ""

    var body: some View {
        Group {
            if isLoading, playlists.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error, playlists.isEmpty {
                ErrorStateView(error: error) { Task { await load() } }
            } else if playlists.isEmpty {
                EmptyStateView(
                    symbol: "music.note.list",
                    title: String(localized: "Плейлистов пока нет"),
                    message: String(localized: "Соберите подборку из любимых треков."),
                    actionTitle: String(localized: "Создать плейлист"),
                    action: { isCreating = true }
                )
            } else {
                List(playlists) { playlist in
                    NavigationLink(value: LibraryRoute.playlist(playlist)) {
                        HStack(spacing: Spacing.m) {
                            Image(systemName: playlist.symbolName)
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: Layout.rowArtwork, height: Layout.rowArtwork)
                                .background(Color.cwSecondaryBackground, in: .rect(cornerRadius: Radius.artworkSmall))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).font(.body).lineLimit(1)
                                if !playlist.description.isEmpty {
                                    Text(playlist.description)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .refreshable { await load() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isCreating = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "Новый плейлист"))
            }
        }
        .alert(String(localized: "Новый плейлист"), isPresented: $isCreating) {
            TextField(String(localized: "Название"), text: $newName)
            Button(String(localized: "Создать")) { create() }
            Button(String(localized: "Отмена"), role: .cancel) { newName = "" }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            playlists = try await app.playlists.playlists()
            error = nil
        } catch {
            self.error = error
        }
        isLoading = false
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        newName = ""
        guard !name.isEmpty else { return }
        Task {
            _ = try? await app.playlists.create(name: name, icon: "music")
            await load()
        }
    }
}

/// Любимые треки.
struct FavoritesView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var tracks: [Track] = []
    @State private var isLoading = true
    @State private var error: Error?

    var body: some View {
        Group {
            if isLoading, tracks.isEmpty {
                VStack(spacing: Spacing.m) {
                    ForEach(0..<6, id: \.self) { _ in TrackRowSkeleton() }
                }
                .padding(Spacing.screenEdge)
            } else if let error, tracks.isEmpty {
                ErrorStateView(error: error) { Task { await load() } }
            } else if tracks.isEmpty {
                EmptyStateView(
                    symbol: "heart",
                    title: String(localized: "Любимых пока нет"),
                    message: String(localized: "Нажимайте на сердечко у треков, которые понравились.")
                )
            } else {
                List {
                    ForEach(tracks) { track in
                        TrackRow(
                            track: track,
                            isPlaying: player.isPlaying,
                            isCurrent: player.currentTrack?.id == track.id,
                            onTap: { player.play(track: track, within: tracks) },
                            onLike: { unlike(track) }
                        )
                        .trackActions(track: track, collection: tracks)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                unlike(track)
                            } label: {
                                Label(String(localized: "Убрать"), systemImage: "heart.slash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .refreshable { await load() }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            tracks = try await app.catalog.likedTracks()
            error = nil
        } catch {
            self.error = error
        }
        isLoading = false
    }

    private func unlike(_ track: Track) {
        withAnimation(Motion.snappy) {
            tracks.removeAll { $0.id == track.id }
        }
        player.syncLike(trackID: track.id, isLiked: false)
        Task {
            try? await app.catalog.setLiked(false, trackID: track.id)
        }
    }
}

/// Недавно прослушанное. Историю ведёт сам бекенд при запросе стрима.
struct HistoryView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var tracks: [Track] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading, tracks.isEmpty {
                VStack(spacing: Spacing.m) {
                    ForEach(0..<6, id: \.self) { _ in TrackRowSkeleton() }
                }
                .padding(Spacing.screenEdge)
            } else if tracks.isEmpty {
                EmptyStateView(
                    symbol: "clock.arrow.circlepath",
                    title: String(localized: "История пуста"),
                    message: String(localized: "Здесь появится то, что вы недавно слушали.")
                )
            } else {
                List(tracks) { track in
                    TrackRow(
                        track: track,
                        isPlaying: player.isPlaying,
                        isCurrent: player.currentTrack?.id == track.id,
                        onTap: { player.play(track: track, within: tracks) }
                    )
                    .trackActions(track: track, collection: tracks)
                }
                .listStyle(.plain)
                .refreshable { await load() }
            }
        }
        .task { await load() }
    }

    private func load() async {
        tracks = (try? await app.catalog.recentlyPlayed(limit: 50)) ?? []
        isLoading = false
    }
}
