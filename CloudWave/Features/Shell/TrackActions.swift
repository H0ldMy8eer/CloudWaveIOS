import SwiftUI

/// Контекстное меню трека: воспроизведение, очередь, лайк, плейлисты.
///
/// Вешается на любой элемент, представляющий трек — карточку или строку списка.
struct TrackActionsModifier: ViewModifier {

    let track: Track
    /// Коллекция, в контексте которой трек запускают, чтобы очередь продолжилась.
    let collection: [Track]
    var onRemoveFromPlaylist: (() -> Void)?

    @Environment(AppEnvironment.self) private var app
    @Environment(PlayerEngine.self) private var player

    @State private var isPlaylistPickerPresented = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button {
                    player.play(track: track, within: collection)
                } label: {
                    Label(String(localized: "Воспроизвести"), systemImage: "play.fill")
                }

                Button {
                    player.playNext(track)
                } label: {
                    Label(String(localized: "Играть следующим"), systemImage: "text.line.first.and.arrowtriangle.forward")
                }

                Button {
                    player.addToQueue(track)
                } label: {
                    Label(String(localized: "В конец очереди"), systemImage: "text.line.last.and.arrowtriangle.forward")
                }

                Divider()

                Button {
                    toggleLike()
                } label: {
                    Label(
                        track.isLiked
                            ? String(localized: "Убрать из любимых")
                            : String(localized: "В любимые"),
                        systemImage: track.isLiked ? "heart.slash" : "heart"
                    )
                }

                Button {
                    isPlaylistPickerPresented = true
                } label: {
                    Label(String(localized: "Добавить в плейлист"), systemImage: "text.badge.plus")
                }

                if let onRemoveFromPlaylist {
                    Divider()
                    Button(role: .destructive, action: onRemoveFromPlaylist) {
                        Label(String(localized: "Убрать из плейлиста"), systemImage: "minus.circle")
                    }
                }
            }
            .sheet(isPresented: $isPlaylistPickerPresented) {
                PlaylistPickerSheet(track: track)
                    .presentationDetents([.medium, .large])
            }
    }

    private func toggleLike() {
        let newValue = !track.isLiked
        player.syncLike(trackID: track.id, isLiked: newValue)
        Task {
            try? await app.catalog.setLiked(newValue, trackID: track.id)
        }
    }
}

extension View {
    func trackActions(
        track: Track,
        collection: [Track],
        onRemoveFromPlaylist: (() -> Void)? = nil
    ) -> some View {
        modifier(TrackActionsModifier(
            track: track,
            collection: collection,
            onRemoveFromPlaylist: onRemoveFromPlaylist
        ))
    }
}

/// Выбор плейлиста для добавления трека.
struct PlaylistPickerSheet: View {

    let track: Track

    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var playlists: [Playlist] = []
    @State private var isLoading = true
    @State private var isCreating = false
    @State private var newName = ""
    @State private var feedback: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if playlists.isEmpty {
                    EmptyStateView(
                        symbol: "music.note.list",
                        title: String(localized: "Плейлистов пока нет"),
                        message: String(localized: "Создайте первый — и добавьте в него этот трек."),
                        actionTitle: String(localized: "Создать плейлист"),
                        action: { isCreating = true }
                    )
                } else {
                    List(playlists) { playlist in
                        Button {
                            add(to: playlist)
                        } label: {
                            Label(playlist.name, systemImage: playlist.symbolName)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(String(localized: "В плейлист"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(String(localized: "Отмена")) { dismiss() }
                }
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
        }
        .task { await load() }
    }

    private func load() async {
        playlists = (try? await app.playlists.playlists()) ?? []
        isLoading = false
    }

    private func add(to playlist: Playlist) {
        Task {
            try? await app.playlists.addTrack(track.id, to: playlist.id)
            dismiss()
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        newName = ""
        Task {
            guard let playlist = try? await app.playlists.create(name: name, icon: "music") else { return }
            try? await app.playlists.addTrack(track.id, to: playlist.id)
            dismiss()
        }
    }
}
