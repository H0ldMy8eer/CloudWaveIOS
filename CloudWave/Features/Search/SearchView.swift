import SwiftUI

struct SearchView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var query = ""
    @State private var results: [Track] = []
    @State private var releases: [Release] = []
    @State private var genres: [String] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var route: [LibraryRoute] = []
    @Namespace private var cardNamespace

    @AppStorage("cloudwave.recentSearches") private var recentRaw = ""

    private var recentSearches: [String] {
        recentRaw.split(separator: "\n").map(String.init)
    }

    var body: some View {
        NavigationStack(path: $route) {
            Group {
                if query.isEmpty {
                    idleState
                } else if isSearching, results.isEmpty {
                    VStack(spacing: Spacing.m) {
                        ForEach(0..<6, id: \.self) { _ in TrackRowSkeleton() }
                    }
                    .padding(Spacing.screenEdge)
                } else if results.isEmpty {
                    EmptyStateView(
                        symbol: "waveform.badge.magnifyingglass",
                        title: String(localized: "Ничего не найдено"),
                        message: String(localized: "Попробуйте другое название или имя исполнителя.")
                    )
                } else {
                    resultsList
                }
            }
            .navigationTitle(String(localized: "Поиск"))
            .navigationDestination(for: LibraryRoute.self) { route in
                route.destination(namespace: cardNamespace)
            }
        }
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(localized: "Треки и исполнители")
        )
        .onChange(of: query) { _, newValue in
            scheduleSearch(newValue)
        }
        .onSubmit(of: .search) {
            remember(query)
        }
        .task {
            genres = await app.catalog.genres()
        }
    }

    // MARK: - Состояния

    private var idleState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                if !recentSearches.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        HStack {
                            Text("Недавние запросы")
                                .font(.title3.weight(.semibold))
                            Spacer()
                            Button(String(localized: "Очистить")) {
                                recentRaw = ""
                            }
                            .font(.subheadline)
                        }

                        ForEach(recentSearches, id: \.self) { item in
                            Button {
                                query = item
                            } label: {
                                Label(item, systemImage: "clock.arrow.circlepath")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .frame(minHeight: Layout.minimumTapTarget)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !genres.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Жанры")
                            .font(.title3.weight(.semibold))

                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible(), spacing: Spacing.m)],
                            spacing: Spacing.m
                        ) {
                            ForEach(genres, id: \.self) { genre in
                                NavigationLink(value: LibraryRoute.genre(genre)) {
                                    GenreTile(genre: genre)
                                }
                                .buttonStyle(.pressScale)
                            }
                        }
                    }
                }
            }
            .padding(Spacing.screenEdge)
            .padding(.bottom, Layout.playerClearance)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }

    private var resultsList: some View {
        List {
            if !releases.isEmpty {
                Section(String(localized: "Релизы")) {
                    ForEach(releases) { release in
                        NavigationLink(value: LibraryRoute.release(release)) {
                            HStack(spacing: Spacing.m) {
                                RemoteArtwork(
                                    url: release.coverTrack?.coverURL,
                                    seed: release.coverTrack?.id ?? UUID(),
                                    cornerRadius: Radius.artworkSmall
                                )
                                .frame(width: Layout.rowArtwork, height: Layout.rowArtwork)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(release.title).font(.body).lineLimit(1)
                                    Text(release.subtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }

            Section(String(localized: "Треки")) {
                ForEach(results) { track in
                    TrackRow(
                        track: track,
                        isPlaying: player.isPlaying,
                        isCurrent: player.currentTrack?.id == track.id,
                        onTap: {
                            remember(query)
                            player.play(track: track, within: results)
                        }
                    )
                    .trackActions(track: track, collection: results)
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: - Поиск

    /// Debounce: пользователь печатает быстрее, чем отвечает сервер.
    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)

        guard !trimmed.isEmpty else {
            results = []
            releases = []
            isSearching = false
            return
        }

        isSearching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }

            let found = (try? await app.catalog.search(query: trimmed, genre: nil)) ?? []
            guard !Task.isCancelled else { return }

            results = found
            releases = found.groupedIntoReleases()
            isSearching = false
        }
    }

    private func remember(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { return }
        var items = recentSearches.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        items.insert(trimmed, at: 0)
        recentRaw = items.prefix(10).joined(separator: "\n")
    }
}

/// Плитка жанра с градиентом, зависящим от названия.
struct GenreTile: View {

    let genre: String

    private var colors: [Color] {
        let hash = abs(genre.hashValue)
        let hue = Double(hash % 360) / 360
        return [
            Color(hue: hue, saturation: 0.55, brightness: 0.62),
            Color(hue: (hue + 0.1).truncatingRemainder(dividingBy: 1), saturation: 0.65, brightness: 0.42),
        ]
    }

    var body: some View {
        Text(genre)
            .font(.headline)
            .foregroundStyle(.white)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.l)
            .frame(height: 88, alignment: .bottomLeading)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: Radius.card)
            )
    }
}
