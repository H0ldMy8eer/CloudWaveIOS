import SwiftUI

/// Вход и регистрация на одном экране с плавным переключением режима.
struct AuthView: View {

    @Environment(SessionStore.self) private var session

    @State private var mode: Mode = .signIn
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isBusy = false
    @State private var shakeTrigger = 0

    @FocusState private var focusedField: Field?

    private enum Mode: String, CaseIterable {
        case signIn, signUp

        var title: String {
            switch self {
            case .signIn: String(localized: "Вход")
            case .signUp: String(localized: "Регистрация")
            }
        }
    }

    private enum Field: Hashable {
        case username, email, password
    }

    private var canSubmit: Bool {
        guard !isBusy, email.contains("@"), password.count >= 6 else { return false }
        return mode == .signIn || username.count >= 2
    }

    var body: some View {
        ZStack {
            AuthBackdrop()

            ScrollView {
                VStack(spacing: Spacing.xxl) {
                    header
                    modePicker
                    fields
                    actions
                }
                .padding(.horizontal, Spacing.xl)
                .padding(.vertical, Spacing.xxxl)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .cwAnimation(Motion.emphasis, value: mode)
    }

    // MARK: - Части экрана

    private var header: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "waveform")
                .font(.system(size: 48, weight: .medium))
                .foregroundStyle(.tint)

            Text("CloudWave")
                .font(.largeTitle.weight(.bold))

            Text("Ваша музыка, где угодно")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, Spacing.xxl)
    }

    private var modePicker: some View {
        Picker(String(localized: "Режим"), selection: $mode) {
            ForEach(Mode.allCases, id: \.self) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .disabled(isBusy)
    }

    private var fields: some View {
        VStack(spacing: Spacing.m) {
            if mode == .signUp {
                AuthField(
                    title: String(localized: "Имя пользователя"),
                    symbol: "person",
                    text: $username
                )
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .focused($focusedField, equals: .username)
                .submitLabel(.next)
                .onSubmit { focusedField = .email }
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            AuthField(
                title: String(localized: "Почта"),
                symbol: "envelope",
                text: $email
            )
            .textContentType(.emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .email)
            .submitLabel(.next)
            .onSubmit { focusedField = .password }

            AuthField(
                title: String(localized: "Пароль"),
                symbol: "lock",
                text: $password,
                isSecure: true
            )
            .textContentType(mode == .signIn ? .password : .newPassword)
            .focused($focusedField, equals: .password)
            .submitLabel(.go)
            .onSubmit { submit() }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .modifier(ShakeEffect(animatableData: CGFloat(shakeTrigger)))
    }

    private var actions: some View {
        VStack(spacing: Spacing.m) {
            Button(action: submit) {
                Group {
                    if isBusy {
                        ProgressView()
                    } else {
                        Text(mode.title)
                            .font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(!canSubmit)

            if session.guestSignInAvailable {
                Button(action: signInAsGuest) {
                    Text("Слушать как гость")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 24)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .disabled(isBusy)
            }
        }
        .sensoryFeedback(.error, trigger: shakeTrigger)
    }

    // MARK: - Действия

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        run {
            switch mode {
            case .signIn:
                try await session.signIn(email: email, password: password)
            case .signUp:
                try await session.register(username: username, email: email, password: password)
            }
        }
    }

    private func signInAsGuest() {
        focusedField = nil
        run { try await session.signInAsGuest() }
    }

    private func run(_ operation: @escaping () async throws -> Void) {
        isBusy = true
        errorMessage = nil
        Task {
            do {
                try await operation()
            } catch {
                withAnimation(Motion.snappy) {
                    errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
                    shakeTrigger += 1
                }
            }
            isBusy = false
        }
    }
}

/// Поле ввода на светлой подложке. Стекло здесь намеренно не используется:
/// по HIG это материал слоя управления, а не форм.
private struct AuthField: View {

    let title: String
    let symbol: String
    @Binding var text: String
    var isSecure = false

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 22)

            Group {
                if isSecure {
                    SecureField(title, text: $text)
                } else {
                    TextField(title, text: $text)
                }
            }
            .textFieldStyle(.plain)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .background(.regularMaterial, in: .rect(cornerRadius: Radius.card))
        .frame(minHeight: Layout.minimumTapTarget)
    }
}

/// Медленно плывущие волны фирменного градиента на фоне.
private struct AuthBackdrop: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.cwBackground.ignoresSafeArea()

            if reduceMotion {
                waves(phase: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    waves(phase: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
    }

    private func waves(phase: Double) -> some View {
        Canvas { context, size in
            for index in 0..<3 {
                let offset = Double(index) * 0.7
                let amplitude = size.height * 0.045
                let baseline = size.height * (0.62 + Double(index) * 0.07)

                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: baseline))
                var x: CGFloat = 0
                while x <= size.width {
                    let progress = Double(x / size.width)
                    let y = baseline + sin(progress * .pi * 2.4 + phase * 0.35 + offset) * amplitude
                    path.addLine(to: CGPoint(x: x, y: y))
                    x += 6
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()

                context.fill(path, with: .color(.accentColor.opacity(0.16 - Double(index) * 0.04)))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Горизонтальное подрагивание при ошибке входа.
private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let travel = 8 * sin(animatableData * .pi * 4)
        return ProjectionTransform(CGAffineTransform(translationX: travel, y: 0))
    }
}

#if DEBUG
#Preview("Вход") {
    AuthView()
        .environment(AppEnvironment().session)
}
#endif
