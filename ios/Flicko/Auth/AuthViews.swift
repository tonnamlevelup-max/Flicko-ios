import SwiftUI

/// ประตูหน้าแรก: เลือกหน้าตามสถานะการล็อกอิน
struct AuthGateView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        content
            .task {
                await auth.bootstrap()
            }
            .onOpenURL { url in
                Task { await auth.handle(url: url) }
            }
            .onChange(of: auth.phase) { _, phase in
                if phase != .signedIn {
                    inbox.stop()
                }
            }
            .overlay(alignment: .top) {
                ToastView()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch auth.phase {
        case .loading:
            SplashView()
        case .needsServer:
            ServerSetupView()
        case .signedOut:
            SignInView()
        case .awaitingEmailConfirmation(let email):
            CheckEmailView(email: email)
        case .needsOnboarding:
            OnboardingView()
        case .signedIn:
            RootView()
                .task(id: auth.me?.id) {
                    if let me = auth.me {
                        store.start(me: me)
                        inbox.start(myID: me.id)
                        BackgroundRefresh.requestPermissionIfNeeded()
                    }
                }
        }
    }
}

struct FlickoLogo: View {
    var size: CGFloat = 76

    var body: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(Theme.brandGradient)
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(Color.white)
                        .offset(x: size * 0.04)
                }
            Text("Flicko")
                .font(.system(size: size * 0.4, weight: .heavy, design: .rounded))
        }
    }
}

struct SplashView: View {
    var body: some View {
        VStack(spacing: 24) {
            FlickoLogo()
            ProgressView()
                .tint(Color.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

/// แถบข้อความแจ้งเตือนสั้นๆ ด้านบน (เช่น กดไลก์ไม่สำเร็จ)
struct ToastView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        if let key = store.toastKey {
            Text(loc.t(key))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Theme.surfaceRaised))
                .shadow(color: Color.black.opacity(0.4), radius: 8)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: key) {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    store.toastKey = nil
                }
                .onTapGesture {
                    store.toastKey = nil
                }
        }
    }
}

/// ข้อความผิดพลาดของหน้าล็อกอิน
struct AuthErrorText: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        if let key = auth.errorKey {
            VStack(alignment: .leading, spacing: 4) {
                Text(loc.t(key))
                    .font(.system(size: 14, weight: .semibold))
                if let raw = auth.errorKeyRaw, !raw.isEmpty {
                    Text(raw)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(Theme.brand)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let raw = auth.errorKeyRaw, !raw.isEmpty {
            Text(raw)
                .font(.system(size: 13))
                .foregroundStyle(Theme.brand)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// ช่องกรอกแบบมืด ใช้ร่วมกันทุกหน้าล็อกอิน
struct AuthField: View {
    let title: String
    @Binding var text: String
    var isSecure: Bool = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil

    var body: some View {
        Group {
            if isSecure {
                SecureField(title, text: $text)
            } else {
                TextField(title, text: $text)
                    .keyboardType(keyboard)
            }
        }
        .textContentType(contentType)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
    }
}

struct PrimaryButton: View {
    let title: String
    let isBusy: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if isBusy {
                    ProgressView()
                        .tint(Color.white)
                } else {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                }
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isEnabled ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.surfaceRaised))
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
    }
}

/// วันเกิดเริ่มต้น 18 ปีที่แล้ว เลือกได้ไม่เกินวันนี้
enum BirthDateDefaults {
    static var initial: Date {
        Calendar(identifier: .gregorian).date(byAdding: .year, value: -18, to: Date()) ?? Date()
    }

    static var range: ClosedRange<Date> {
        let calendar = Calendar(identifier: .gregorian)
        let oldest: Date = calendar.date(byAdding: .year, value: -100, to: Date()) ?? Date.distantPast
        return oldest...Date()
    }
}

enum UsernameRules {
    static let allowed: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789._")

    static func isValid(_ username: String) -> Bool {
        let count: Int = username.count
        guard count >= 2 && count <= 24 else { return false }
        return username.allSatisfy { allowed.contains($0) }
    }
}

// MARK: - Sign in / Sign up

struct SignInView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var loc: Localizer

    @State private var isSignUp: Bool = false
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var username: String = ""
    @State private var displayName: String = ""
    @State private var birthDate: Date = BirthDateDefaults.initial

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                FlickoLogo()
                    .padding(.top, 40)
                Text(loc.t(isSignUp ? "auth.signUpTitle" : "auth.signInTitle"))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                modePicker

                VStack(spacing: 12) {
                    AuthField(title: loc.t("auth.email"), text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                    AuthField(title: loc.t("auth.password"), text: $password, isSecure: true,
                              contentType: isSignUp ? .newPassword : .password)
                    if isSignUp {
                        signUpFields
                    }
                }

                AuthErrorText()

                PrimaryButton(
                    title: loc.t(isSignUp ? "auth.createAccount" : "auth.signIn"),
                    isBusy: auth.isBusy,
                    isEnabled: canSubmit,
                    action: submit
                )

                divider

                googleButton

                Text(loc.t("auth.terms"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
    }

    private var modePicker: some View {
        Picker("", selection: $isSignUp) {
            Text(loc.t("auth.signIn")).tag(false)
            Text(loc.t("auth.signUp")).tag(true)
        }
        .pickerStyle(.segmented)
        .onChange(of: isSignUp) { _, _ in
            auth.errorKey = nil
            auth.errorKeyRaw = nil
        }
    }

    @ViewBuilder
    private var signUpFields: some View {
        AuthField(title: loc.t("edit.username"), text: $username, contentType: .username)
            .onChange(of: username) { _, newValue in
                let lowered: String = newValue.lowercased()
                if lowered != newValue {
                    username = lowered
                }
            }
        if !username.isEmpty && !UsernameRules.isValid(username) {
            Text(loc.t("edit.usernameRule"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.brand)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        AuthField(title: loc.t("edit.name"), text: $displayName, contentType: .name)
        BirthDateRow(birthDate: $birthDate)
    }

    private var divider: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Theme.divider).frame(height: 0.5)
            Text(loc.t("auth.or"))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textTertiary)
            Rectangle().fill(Theme.divider).frame(height: 0.5)
        }
    }

    private var googleButton: some View {
        Button {
            Task { await auth.signInWithGoogle() }
        } label: {
            HStack(spacing: 10) {
                Text("G")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.black)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.white))
                Text(loc.t("auth.google"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.divider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(auth.isBusy)
    }

    private var canSubmit: Bool {
        let hasEmail: Bool = email.contains("@") && email.contains(".")
        let hasPassword: Bool = password.count >= 6
        if !isSignUp {
            return hasEmail && hasPassword
        }
        return hasEmail && hasPassword && UsernameRules.isValid(username)
    }

    private func submit() {
        Task {
            if isSignUp {
                await auth.signUp(
                    email: email,
                    password: password,
                    username: username,
                    displayName: displayName.trimmingCharacters(in: .whitespaces),
                    birthDate: birthDate
                )
            } else {
                await auth.signIn(email: email, password: password)
            }
        }
    }
}

struct BirthDateRow: View {
    @Binding var birthDate: Date

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DatePicker(
                loc.t("auth.birthDate"),
                selection: $birthDate,
                in: BirthDateDefaults.range,
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
            Text(loc.t("auth.birthDateHint"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
        }
    }
}

// MARK: - Check email

struct CheckEmailView: View {
    let email: String

    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "envelope.badge.fill")
                .font(.system(size: 52))
                .foregroundStyle(Theme.brandGradient)
            Text(loc.t("auth.checkEmailTitle"))
                .font(.system(size: 20, weight: .bold))
            Text(loc.format("auth.checkEmailBody", email))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            PrimaryButton(title: loc.t("auth.backToSignIn"), isBusy: false, isEnabled: true) {
                auth.backToSignIn()
            }
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

// MARK: - Onboarding (Google ครั้งแรก)

struct OnboardingView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var loc: Localizer

    @State private var username: String = ""
    @State private var displayName: String = ""
    @State private var birthDate: Date = BirthDateDefaults.initial
    @State private var prefilled: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                FlickoLogo(size: 60)
                    .padding(.top, 40)
                Text(loc.t("onboarding.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(loc.t("onboarding.body"))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 12) {
                    AuthField(title: loc.t("edit.username"), text: $username, contentType: .username)
                        .onChange(of: username) { _, newValue in
                            let lowered: String = newValue.lowercased()
                            if lowered != newValue {
                                username = lowered
                            }
                        }
                    Text(loc.t("edit.usernameRule"))
                        .font(.system(size: 12))
                        .foregroundStyle(UsernameRules.isValid(username) || username.isEmpty ? Theme.textTertiary : Theme.brand)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AuthField(title: loc.t("edit.name"), text: $displayName, contentType: .name)
                    BirthDateRow(birthDate: $birthDate)
                }

                AuthErrorText()

                PrimaryButton(
                    title: loc.t("onboarding.continue"),
                    isBusy: auth.isBusy,
                    isEnabled: UsernameRules.isValid(username)
                ) {
                    Task {
                        await auth.completeOnboarding(
                            username: username,
                            displayName: displayName.trimmingCharacters(in: .whitespaces),
                            birthDate: birthDate
                        )
                    }
                }

                Button(loc.t("settings.signOut")) {
                    Task { await auth.signOut() }
                }
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .background(Theme.background)
        .onAppear {
            guard !prefilled else { return }
            prefilled = true
            if let me = auth.me {
                if UsernameRules.isValid(me.username) && !me.username.hasPrefix("user") {
                    username = me.username
                }
                displayName = me.displayName
            }
        }
    }
}

// MARK: - Server setup (ใช้เมื่อ build ไม่มีค่า Supabase มาให้)

struct ServerSetupView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var loc: Localizer

    @State private var urlText: String = "https://"
    @State private var keyText: String = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                FlickoLogo(size: 60)
                    .padding(.top, 40)
                Text(loc.t("server.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(loc.t("server.body"))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                AuthField(title: "https://xxxx.supabase.co", text: $urlText, keyboard: .URL, contentType: .URL)
                AuthField(title: "sb_publishable_…", text: $keyText)
                AuthErrorText()
                PrimaryButton(title: loc.t("common.save"), isBusy: false, isEnabled: !keyText.isEmpty) {
                    Task { _ = await auth.saveServer(urlString: urlText, key: keyText) }
                }
            }
            .padding(.horizontal, 24)
        }
        .background(Theme.background)
    }
}
