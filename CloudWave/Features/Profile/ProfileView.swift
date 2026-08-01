import PhotosUI
import SwiftUI

struct ProfileView: View {

    @Environment(AppEnvironment.self) private var app
    @Environment(SessionStore.self) private var session

    @AppStorage("cloudwave.appearance") private var appearanceRaw = AppearanceChoice.system.rawValue
    @AppStorage("cloudwave.accent") private var accentRaw = AccentChoice.violet.rawValue

    @State private var photoItem: PhotosPickerItem?
    @State private var isEditingProfile = false
    @State private var isChangingPassword = false
    @State private var isConfirmingSignOut = false
    @State private var statusMessage: String?
    @State private var cacheSize = 0

    var body: some View {
        NavigationStack {
            Form {
                accountSection

                if session.isGuest {
                    Section {
                        Label(
                            String(localized: "Вы слушаете как гость. Создайте аккаунт, чтобы сохранять плейлисты и лайки."),
                            systemImage: "person.crop.circle.badge.questionmark"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                } else {
                    Section(String(localized: "Аккаунт")) {
                        Button(String(localized: "Изменить профиль")) { isEditingProfile = true }
                        Button(String(localized: "Сменить пароль")) { isChangingPassword = true }
                    }
                }

                appearanceSection
                storageSection
                aboutSection

                Section {
                    Button(role: .destructive) {
                        isConfirmingSignOut = true
                    } label: {
                        Text("Выйти")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(String(localized: "Профиль"))
            .sheet(isPresented: $isEditingProfile) { EditProfileSheet() }
            .sheet(isPresented: $isChangingPassword) { ChangePasswordSheet() }
            // Именно alert, а не confirmationDialog: внутри Form последний
            // показывался поповером у верхнего края и терял кнопку отмены.
            .alert(String(localized: "Выйти из аккаунта?"), isPresented: $isConfirmingSignOut) {
                Button(String(localized: "Отмена"), role: .cancel) {}
                Button(String(localized: "Выйти"), role: .destructive) {
                    Task { await session.signOut() }
                }
            } message: {
                Text("Плейлисты и лайки останутся на сервере.")
            }
            .task { await refreshCacheSize() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                uploadAvatar(item)
            }
        }
    }

    // MARK: - Секции

    private var accountSection: some View {
        // Профиль читается здесь, а не внутри PhotosPicker: его замыкание
        // помечено как Sendable, и обращаться к session изнутри него нельзя.
        let profile = session.profile

        return Section {
            HStack(spacing: Spacing.l) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    AvatarThumbnail(profile: profile)
                }
                .buttonStyle(.plain)
                .disabled(session.isGuest)
                .accessibilityLabel(String(localized: "Сменить аватар"))

                VStack(alignment: .leading, spacing: 2) {
                    Text(profile?.username ?? "—")
                        .font(.headline)
                    Text(profile?.email ?? "")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, Spacing.xs)

            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var appearanceSection: some View {
        Section(String(localized: "Оформление")) {
            Picker(String(localized: "Тема"), selection: $appearanceRaw) {
                ForEach(AppearanceChoice.allCases) { choice in
                    Text(choice.localizedName).tag(choice.rawValue)
                }
            }

            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Акцент")
                HStack(spacing: Spacing.m) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            accentRaw = choice.rawValue
                        } label: {
                            Circle()
                                .fill(choice.color)
                                .frame(width: 30, height: 30)
                                .overlay {
                                    if accentRaw == choice.rawValue {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(minWidth: Layout.minimumTapTarget, minHeight: Layout.minimumTapTarget)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.localizedName)
                        .accessibilityAddTraits(accentRaw == choice.rawValue ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, Spacing.xs)
        }
    }

    private var storageSection: some View {
        Section(String(localized: "Хранилище")) {
            LabeledContent(String(localized: "Кэш обложек")) {
                Text(ByteCountFormatter.string(fromByteCount: Int64(cacheSize), countStyle: .file))
            }
            Button(String(localized: "Очистить кэш")) {
                Task {
                    await ImageLoader.shared.clearCache()
                    await refreshCacheSize()
                }
            }
        }
    }

    private var aboutSection: some View {
        Section(String(localized: "О приложении")) {
            LabeledContent(String(localized: "Версия"), value: AppConfig.version)
            LabeledContent(String(localized: "Сервер"), value: AppConfig.baseURL.host() ?? "—")
        }
    }

    // MARK: - Действия

    private func refreshCacheSize() async {
        cacheSize = await ImageLoader.shared.diskUsageBytes()
    }

    private func uploadAvatar(_ item: PhotosPickerItem) {
        Task {
            defer { photoItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self) else { return }
            do {
                try await session.uploadAvatar(imageData: data)
                statusMessage = String(localized: "Аватар обновлён")
            } catch {
                statusMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

/// Аватар с меткой камеры. Отдельное представление, чтобы его можно было
/// использовать внутри неизолированного замыкания PhotosPicker.
private struct AvatarThumbnail: View {

    let profile: Profile?

    var body: some View {
        ZStack {
            if let profile, let url = profile.avatarURL {
                RemoteArtwork(url: url, seed: profile.id, cornerRadius: 32)
                    .frame(width: 64, height: 64)
                    .clipShape(.circle)
            } else {
                Text(profile?.initials ?? "?")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(.tint, in: .circle)
            }

            Image(systemName: "camera.fill")
                .font(.caption2)
                .foregroundStyle(.white)
                .padding(5)
                .background(.black.opacity(0.55), in: .circle)
                .offset(x: 22, y: 22)
        }
    }
}

/// Правка имени и почты.
struct EditProfileSheet: View {

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var username = ""
    @State private var email = ""
    @State private var errorMessage: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Имя пользователя"), text: $username)
                        .textInputAutocapitalization(.never)
                    TextField(String(localized: "Почта"), text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(String(localized: "Профиль"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Отмена")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Сохранить"), action: save)
                        .disabled(isBusy)
                }
            }
            .onAppear {
                username = session.profile?.username ?? ""
                email = session.profile?.email ?? ""
            }
        }
    }

    private func save() {
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await session.updateProfile(username: username, email: email)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
            isBusy = false
        }
    }
}

/// Смена пароля. Минимальная длина — шесть символов, как проверяет бекенд.
struct ChangePasswordSheet: View {

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var current = ""
    @State private var updated = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?
    @State private var isBusy = false

    private var canSave: Bool {
        !isBusy && !current.isEmpty && updated.count >= 6 && updated == confirmation
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(String(localized: "Текущий пароль"), text: $current)
                        .textContentType(.password)
                    SecureField(String(localized: "Новый пароль"), text: $updated)
                        .textContentType(.newPassword)
                    SecureField(String(localized: "Повторите пароль"), text: $confirmation)
                        .textContentType(.newPassword)
                } footer: {
                    Text("Не короче шести символов")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(String(localized: "Пароль"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Отмена")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Сохранить"), action: save)
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await session.changePassword(current: current, new: updated)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
            isBusy = false
        }
    }
}
