import SwiftUI

/// Очередь воспроизведения: что играет сейчас и что дальше.
struct QueueSheet: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingClear = false

    private var upNext: [Track] { player.queue.upNext }

    var body: some View {
        NavigationStack {
            List {
                if let current = player.currentTrack {
                    Section(String(localized: "Сейчас играет")) {
                        TrackRow(
                            track: current,
                            isPlaying: player.isPlaying,
                            isCurrent: true,
                            onTap: { player.togglePlayPause() }
                        )
                    }
                }

                Section(String(localized: "Далее")) {
                    if upNext.isEmpty {
                        Text("Очередь закончилась")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(upNext) { track in
                            TrackRow(track: track) {
                                player.jump(to: track.id)
                            }
                        }
                        .onMove(perform: move)
                        .onDelete(perform: delete)
                    }
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, .constant(.active))
            .navigationTitle(String(localized: "Очередь"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(String(localized: "Готово")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            player.toggleShuffle()
                        } label: {
                            Label(
                                String(localized: "Перемешать"),
                                systemImage: player.queue.isShuffled ? "shuffle.circle.fill" : "shuffle"
                            )
                        }
                        Button {
                            player.cycleRepeatMode()
                        } label: {
                            Label(String(localized: "Повтор"), systemImage: player.queue.repeatMode.symbolName)
                        }
                        Divider()
                        Button(role: .destructive) {
                            isConfirmingClear = true
                        } label: {
                            Label(String(localized: "Очистить очередь"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(String(localized: "Действия с очередью"))
                }
            }
            .confirmationDialog(
                String(localized: "Очистить очередь?"),
                isPresented: $isConfirmingClear,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Очистить"), role: .destructive) {
                    player.clearQueue()
                    dismiss()
                }
                Button(String(localized: "Отмена"), role: .cancel) {}
            }
        }
    }

    /// Индексы приходят от секции «Далее», а очередь считает от текущего трека.
    private func move(from source: IndexSet, to destination: Int) {
        guard let currentIndex = player.queue.currentIndex else { return }
        let offset = currentIndex + 1
        guard let first = source.first else { return }
        player.moveInQueue(from: first + offset, to: destination + offset)
    }

    private func delete(at offsets: IndexSet) {
        guard let currentIndex = player.queue.currentIndex else { return }
        let offset = currentIndex + 1
        for index in offsets.sorted(by: >) {
            player.removeFromQueue(at: index + offset)
        }
    }
}
