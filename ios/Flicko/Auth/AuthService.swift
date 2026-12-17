import Foundation
import SwiftUI
import AuthenticationServices
import UIKit

enum AuthPhase: Equatable {
    case loading
    case needsServer
    case signedOut
    case awaitingEmailConfirmation(String)
    case needsOnboarding
    case signedIn
}

/// สถานะการล็อกอินของทั้งแอป
@MainActor
final class AuthService: ObservableObject {
    @Published private(set) var phase: AuthPhase = .loading
    @Published private(set) var me: UserProfile?
    @Published private(set) var email: String?
    @Published private(set) var isBusy: Bool = false
    @Published var errorKey: String?
    @Published private(set) var serverHost: String = ""

    private let api: SupabaseAPI = SupabaseAPI.shared
    private let webAuth = WebAuthenticator()

    // MARK: - Startup

    func bootstrap() async {
        guard let config = BackendConfigStore.load() else {
            phase = .needsServer
            return
        }
        serverHost = config.host
        await api.configure(config)
        guard let session = await api.currentSession() else {
            phase = .signedOut
            return
        }
        email = session.email
        await loadMe(userID: session.userID)
    }

    func saveServer(urlString: String, key: String) async -> Bool {
        guard let config = BackendConfigStore.make(urlString: urlString, key: key) else {
            errorKey = "server.invalid"
            return false
        }
        BackendConfigStore.save(config)
        serverHost = config.host
        await api.configure(config)
        errorKey = nil
        phase = .signedOut
        return true
    }

    func resetServer() async {
        await api.signOut()
        BackendConfigStore.clear()
        me = nil
        phase = .needsServer
    }

    private func loadMe(userID: String) async {
        var targetID: String = userID
        if targetID.isEmpty {
            // session เก่าที่ไม่มี user id: ถามเซิร์ฟเวอร์
            do {
                let renewed: AuthSession = try await api.refreshSession()
                targetID = renewed.userID
            } catch {
                phase = .signedOut
                return
            }
        }
        do {
            let rows: [UserProfile] = try await api.select("profile_stats", [Q.item("select", "*"), Q.eq("id", targetID)])
            guard let profile = rows.first else {
                // trigger สร้างโปรไฟล์ไม่สำเร็จ (ไม่ควรเกิด) ให้กรอกข้อมูลใหม่
                me = UserProfile(id: targetID, username: "", displayName: "", onboarded: false)
                phase = .needsOnboarding
                return
            }
            me = profile
            phase = profile.onboarded ? .signedIn : .needsOnboarding
        } catch let error as APIError {
            if error == .notSignedIn {
                phase = .signedOut
            } else {
                errorKey = AuthService.errorKey(for: error)
                // ยังมี session อยู่ ให้เข้าแอปไปก่อนถ้าเคยรู้โปรไฟล์ ไม่งั้นกลับหน้าล็อกอิน
                phase = me == nil ? .signedOut : .signedIn
            }
        } catch {
            errorKey = "error.generic"
            phase = .signedOut
        }
    }

    // MARK: - Email

    func signIn(email: String, password: String) async {
        await run {
            let session: AuthSession = try await self.api.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
            self.email = session.email
            await self.loadMe(userID: session.userID)
        }
    }

    func signUp(email: String, password: String, username: String, displayName: String, birthDate: Date) async {
        guard AuthService.isOldEnough(birthDate) else {
            errorKey = "auth.error.under13"
            return
        }
        let trimmedEmail: String = email.trimmingCharacters(in: .whitespaces)
        let metadata: [String: String] = [
            "username": username.lowercased(),
            "display_name": displayName,
            "birth_date": AuthService.isoDate(birthDate)
        ]
        await run {
            if let session = try await self.api.signUp(email: trimmedEmail, password: password, metadata: metadata) {
                self.email = session.email
                await self.loadMe(userID: session.userID)
            } else {
                self.phase = .awaitingEmailConfirmation(trimmedEmail)
            }
        }
    }

    // MARK: - Google (OAuth + PKCE ผ่าน ASWebAuthenticationSession)

    func signInWithGoogle() async {
        if await api.isProviderEnabled("google") == false {
            errorKey = "auth.error.googleDisabled"
            errorKeyRaw = nil
            return
        }
        await run {
            let verifier: String = PKCE.makeVerifier()
            let challenge: String = PKCE.challenge(for: verifier)
            let url: URL = try await self.api.authorizeURL(provider: "google", codeChallenge: challenge)
            let callback: URL = try await self.webAuth.start(url: url, callbackScheme: "flicko")
            let params: [String: String] = AuthService.parameters(of: callback)
            if let message = params["error_description"] ?? params["error"] {
                throw APIError.server(status: 400, message: message)
            }
            guard let code = params["code"] else {
                throw APIError.decoding("Missing code")
            }
            let session: AuthSession = try await self.api.exchangeCode(code, verifier: verifier)
            self.email = session.email
            await self.loadMe(userID: session.userID)
        }
    }

    // MARK: - Onboarding (อายุ 13+)

    func completeOnboarding(username: String, displayName: String, birthDate: Date) async {
        guard AuthService.isOldEnough(birthDate) else {
            errorKey = "auth.error.under13"
            return
        }
        let body: Data = JSONBody.make([
            "p_username": username.lowercased(),
            "p_display_name": displayName,
            "p_birth_date": AuthService.isoDate(birthDate)
        ])
        await run {
            try await self.api.rpc("complete_onboarding", body: body)
            if let id = self.me?.id {
                await self.loadMe(userID: id)
            }
        }
    }

    // MARK: - Links / sign out

    /// ลิงก์ยืนยันอีเมล flicko://auth-callback#access_token=...
    func handle(url: URL) async {
        guard url.scheme == "flicko" else { return }
        let params: [String: String] = AuthService.parameters(of: url)
        if let message = params["error_description"] {
            errorKey = nil
            errorKeyRaw = message
            return
        }
        guard let access = params["access_token"], let refresh = params["refresh_token"] else { return }
        let expiresIn: Double = Double(params["expires_in"] ?? "") ?? 3_600
        await run {
            let session: AuthSession = try await self.api.adoptSession(accessToken: access, refreshToken: refresh, expiresIn: expiresIn)
            self.email = session.email
            await self.loadMe(userID: session.userID)
        }
    }

    /// ข้อความดิบจากเซิร์ฟเวอร์ที่ไม่มี key แปลไว้
    @Published var errorKeyRaw: String?

    func signOut() async {
        await api.signOut()
        me = nil
        email = nil
        phase = .signedOut
    }

    func backToSignIn() {
        phase = .signedOut
    }

    func updateMe(_ profile: UserProfile) {
        me = profile
    }

    // MARK: - Helpers

    private func run(_ work: @escaping () async throws -> Void) async {
        isBusy = true
        errorKey = nil
        errorKeyRaw = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch let error as APIError {
            if error == .cancelled { return }
            errorKey = AuthService.errorKey(for: error)
            if errorKey == "error.generic" {
                errorKeyRaw = error.serverMessage
            }
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch {
            errorKey = "error.generic"
            errorKeyRaw = error.localizedDescription
        }
    }

    static func errorKey(for error: APIError) -> String {
        let message: String = error.serverMessage.lowercased()
        if message.contains("flicko_under_13") || message.contains("database error saving new user") {
            return "auth.error.under13"
        }
        if message.contains("flicko_username_taken") || message.contains("duplicate key") {
            return "auth.error.usernameTaken"
        }
        if message.contains("flicko_username_invalid") || message.contains("profiles_username_check") {
            return "auth.error.usernameInvalid"
        }
        if message.contains("invalid login credentials") {
            return "auth.error.invalidCredentials"
        }
        if message.contains("email not confirmed") {
            return "auth.error.emailNotConfirmed"
        }
        if message.contains("already registered") || message.contains("already exists") {
            return "auth.error.emailTaken"
        }
        if message.contains("password") {
            return "auth.error.weakPassword"
        }
        if message.contains("provider is not enabled") || message.contains("unsupported provider") {
            return "auth.error.googleDisabled"
        }
        if message.contains("rate limit") {
            return "auth.error.rateLimit"
        }
        if message.contains("flicko_list_hidden") {
            return "follow.hiddenFollowers"
        }
        switch error {
        case .network: return "error.network"
        case .notConfigured: return "server.invalid"
        default: return "error.generic"
        }
    }

    static func isOldEnough(_ birthDate: Date) -> Bool {
        let calendar = Calendar(identifier: .gregorian)
        guard let limit = calendar.date(byAdding: .year, value: -13, to: Date()) else { return false }
        return birthDate <= limit
    }

    static func isoDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// อ่านทั้ง query (?code=) และ fragment (#access_token=)
    static func parameters(of url: URL) -> [String: String] {
        var result: [String: String] = [:]
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items {
                result[item.name] = item.value ?? ""
            }
        }
        if let fragment = url.fragment {
            var parts = URLComponents()
            parts.query = fragment
            for item in parts.queryItems ?? [] {
                result[item.name] = item.value ?? ""
            }
        }
        return result
    }
}

/// เปิดหน้าล็อกอินของ Google ในหน้าต่างปลอดภัยของระบบ แล้วรอ redirect กลับ flicko://
final class WebAuthenticator: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private var anchor: ASPresentationAnchor?

    @MainActor
    func start(url: URL, callbackScheme: String) async throws -> URL {
        anchor = WebAuthenticator.keyWindow() ?? UIWindow(frame: .zero)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let authSession = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callbackURL, error in
                if let callbackURL = callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: error ?? APIError.cancelled)
                }
            }
            authSession.presentationContextProvider = self
            authSession.prefersEphemeralWebBrowserSession = false
            self.session = authSession
            if !authSession.start() {
                self.session = nil
                continuation.resume(throwing: APIError.cancelled)
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // start() ตั้งค่า anchor บน main thread ก่อนเปิดหน้าล็อกอินเสมอ
        return anchor!
    }

    @MainActor
    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let window = scene.windows.first(where: { $0.isKeyWindow }) {
                return window
            }
        }
        return scenes.first?.windows.first
    }
}
