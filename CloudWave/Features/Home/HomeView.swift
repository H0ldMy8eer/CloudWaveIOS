import SwiftUI

struct HomeView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(SessionStore.self) private var session
    @Environment(PlayerEngine.self) private var player

    @State private var model = HomeViewModel()
    @State private var route: [LibraryRoute] = []
    @Namespace private var cardNamespace

    var body: some View {
        NavigationStack(path: $route) {
            Group {
                if model.isLoading {
                    loadingState
                } else if let error = model.error, model.isEmpty {
                    ErrorStateView(error: error) {
                        Task { await model.load(app, force: true) }
                    }
                } else if model.isEmpty {
                    EmptyStateView(
                        symbol: "music.note.house",
                        title: String(localized: "Пока пусто"),
                        message: String(localized: "Загрузите треки через админ-панель CloudWave, и они появятся здесь.")
                    )
                } else {
                    content
                }
            }
            .navigationTitle(greeting)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ProfileAvatarButton()
                }
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                route.destination(namespace: cardNamespace)
            }
        }
        .task {
            await model.load(app)
        }
    }

    // MARK: - Контент

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xxxl) {
                if !model.recentlyPlayed.isEmpty {
                    HomeSection(title: String(localized: "Недавно слушали")) {
                        horizontalTracks(model.recentlyPlayed)
                    }
                }

                if !model.releases.isEmpty {
                    HomeSection(title: String(localized: "Новые релизы")) {
                        horizontalReleases(model.releases)
                    }
                }

                if !model.singles.isEmpty {
                    HomeSection(title: String(localized: "Синглы")) {
                        singlesGrid
                    }
                }

                if !model.genres.isEmpty {
                    HomeSection(title: String(localized: "Жанры")) {
                        genreChips
                    }
                }
            }
            .padding(.vertical, Spacing.l)
            .padding(.bottom, Layout.playerClearance)
        }
        // Без размытия у кромки контент читается сквозь стекло таб-бара
        // и мини-плеера как каша.
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .refreshable {
            await model.load(app, force: true)
        }
    }

    private func horizontalTracks(_ tracks: [Track]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Spacing.l) {
                ForEach(tracks) { track in
                    Button {
                        player.play(track: track, within: tracks)
                    } label: {
                        ArtworkCard(
                            url: track.coverURL,
                            seed: track.id,
                            title: track.title,
                            subtitle: track.artist
                        )
                    }
                    .buttonStyle(.pressScale)
                    .trackActions(track: track, collection: tracks)
                }
            }
            .padding(.horizontal, Spacing.screenEdge)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }

    private func horizontalReleases(_ releases: [Release]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Spacing.l) {
                ForEach(releases) { release in
                    NavigationLink(value: LibraryRoute.release(release)) {
                        ArtworkCard(
                            url: release.coverTrack?.coverURL,
                            seed: release.coverTrack?.id ?? UUID(),
                            title: release.title,
                            subtitle: release.artist,
                            side: 168
                        )
                    }
                    .buttonStyle(.pressScale)
                    .matchedTransitionSource(id: release.id, in: cardNamespace)
                }
            }
            .padding(.horizontal, Spacing.screenEdge)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }

    private var singlesGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible(), spacing: Spacing.m)],
            spacing: Spacing.l
        ) {
            ForEach(model.singles.prefix(8)) { track in
                Button {
                    player.play(track: track, within: model.singles)
                } label: {
                    CompactTrackCard(track: track)
                }
                .buttonStyle(.pressScale)
                .trackActions(track: track, collection: model.singles)
            }
        }
        .padding(.horizontal, Spacing.screenEdge)
    }

    private var genreChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(model.genres, id: \.self) { genre in
                    NavigationLink(value: LibraryRoute.genre(genre)) {
                        Text(genre)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, Spacing.l)
                            .padding(.vertical, Spacing.s)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(.horizontal, Spacing.screenEdge)
        }
        .scrollIndicators(.hidden)
    }

    private var loadingState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.l) {
                        ForEach(0..<3, id: \.self) { _ in ArtworkCardSkeleton() }
                    }
                    .padding(.horizontal, Spacing.screenEdge)
                }
                .scrollDisabled(true)

                VStack(spacing: Spacing.m) {
                    ForEach(0..<5, id: \.self) { _ in TrackRowSkeleton() }
                }
                .padding(.horizontal, Spacing.screenEdge)
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollDisabled(true)
    }

    private var greeting: String {
        let name = session.profile?.username ?? "CloudWave"
        let hour = Calendar.current.component(.hour, from: .now)
        return switch hour {
        case 5..<12: String(localized: "Доброе утро, \(name)")
        case 12..<18: String(localized: "Добрый день, \(name)")
        case 18..<23: String(localized: "Добрый вечер, \(name)")
        default: String(localized: "Доброй ночи, \(name)")
        }
    }
}

/// Заголовок секции на главной.
struct HomeSection<Content: View>: View {

    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, Spacing.screenEdge)

            content
        }
    }
}

/// Карточка с обложкой для горизонтальных лент.
struct ArtworkCard: View {

    let url: URL?
    let seed: UUID
    let title: String
    let subtitle: String
    var side: CGFloat = Layout.cardArtwork

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            RemoteArtwork(url: url, seed: seed)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: side, alignment: .leading)
    }
}

/// Компактная карточка сингла: обложка слева, текст справа.
struct CompactTrackCard: View {

    let track: Track

    var body: some View {
        HStack(spacing: Spacing.m) {
            RemoteArtwork(url: track.coverURL, seed: track.id, cornerRadius: Radius.artworkSmall)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.s)
        .background(Color.cwSecondaryBackground, in: .rect(cornerRadius: Radius.card))
    }
}

/// Аватар в правом верхнем углу, открывающий профиль.
struct ProfileAvatarButton: View {

    @Environment(SessionStore.self) private var session

    var body: some View {
        Group {
            if let url = session.profile?.avatarURL {
                RemoteArtwork(url: url, seed: session.profile?.id ?? UUID(), cornerRadius: 16)
                    .frame(width: 32, height: 32)
                    .clipShape(.circle)
            } else {
                Text(session.profile?.initials ?? "?")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.tint, in: .circle)
            }
        }
        .accessibilityLabel(String(localized: "Профиль"))
    }
}
