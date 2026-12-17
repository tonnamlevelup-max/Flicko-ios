import Foundation
import CryptoKit

struct AuthSession: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: String
    var email: String?
}

enum APIError: LocalizedError, Equatable {
    case notConfigured
    case notSignedIn
    case cancelled
    case network(String)
    case server(status: Int, message: String)
    case decoding(String)

    /// ข้อความดิบจากเซิร์ฟเวอร์ (ใช้หา error code ของเรา เช่น FLICKO_UNDER_13)
    var serverMessage: String {
        switch self {
        case .server(_, let message): return message
        case .network(let message): return message
        case .decoding(let message): return message
        default: return ""
        }
    }

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Server is not configured"
        case .notSignedIn: return "Not signed in"
        case .cancelled: return "Cancelled"
        case .network(let message): return message
        case .server(let status, let message): return "\(status): \(message)"
        case .decoding(let message): return message
        }
    }
}

/// สร้าง JSON body ฝั่งผู้เรียก แล้วส่งเป็น Data (Sendable) เข้า actor
enum JSONBody {
    static func make(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [])) ?? Data()
    }
}

enum PKCE {
    static func makeVerifier() -> String {
        var bytes: [UInt8] = Array(repeating: 0, count: 32)
        for index in 0..<bytes.count {
            bytes[index] = UInt8.random(in: 0...255)
        }
        return base64URL(Data(bytes))
    }

    static func challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum FlexibleDate {
    /// Postgres ส่งเวลาแบบ 2026-12-17T08:12:03.344123+00:00 (ทศนิยม 6 หลัก)
    static func parse(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: text) { return date }

        let trimmed: String = trimFraction(text)
        if let date = withFraction.date(from: trimmed) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: trimmed) { return date }
        return nil
    }

    /// ตัดทศนิยมของวินาทีให้เหลือ 3 หลัก
    private static func trimFraction(_ text: String) -> String {
        guard let dot = text.firstIndex(of: ".") else { return text }
        let afterDot: String.Index = text.index(after: dot)
        var end: String.Index = afterDot
        while end < text.endIndex, text[end].isNumber {
            end = text.index(after: end)
        }
        let digits: String = String(text[afterDot..<end])
        let kept: String = String(digits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
        return String(text[..<afterDot]) + kept + String(text[end...])
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { inner in
            let container = try inner.singleValueContainer()
            let text: String = try container.decode(String.self)
            if let date = FlexibleDate.parse(text) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date: \(text)")
        }
        return decoder
    }
}

/// ไคลเอนต์ Supabase แบบเบา (Auth + PostgREST) ผ่าน URLSession
/// เป็น actor เพื่อให้จัดการ token ได้ปลอดภัยเมื่อถูกเรียกพร้อมกันหลายที่
actor SupabaseAPI {
    static let shared = SupabaseAPI()

    static let redirectURL: String = "flicko://auth-callback"
    private static let sessionAccount: String = "auth.session"

    private var config: BackendConfig?
    private var session: AuthSession?
    private var refreshTask: Task<AuthSession, Error>?
    private let urlSession: URLSession = URLSession(configuration: .default)

    /// เข้ารหัส query เอง: URLComponents ไม่เข้ารหัส & = + ในค่า ทำให้ชื่อเพลงอย่าง "A & B" พัง
    nonisolated static func encodeQuery(_ items: [URLQueryItem]) -> String {
        var allowed: CharacterSet = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+#?/")
        let parts: [String] = items.map { item in
            let name: String = item.name.addingPercentEncoding(withAllowedCharacters: allowed) ?? item.name
            let raw: String = item.value ?? ""
            let value: String = raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
            return name + "=" + value
        }
        return parts.joined(separator: "&")
    }

    // MARK: - Setup

    func configure(_ newConfig: BackendConfig) {
        if config != newConfig {
            config = newConfig
        }
        if session == nil {
            session = SupabaseAPI.readStoredSession()
        }
    }

    func currentSession() -> AuthSession? {
        session
    }

    private static func readStoredSession() -> AuthSession? {
        guard let data = Keychain.read(sessionAccount) else { return nil }
        return try? JSONDecoder().decode(AuthSession.self, from: data)
    }

    private func store(_ newSession: AuthSession?) {
        session = newSession
        if let newSession = newSession, let data = try? JSONEncoder().encode(newSession) {
            Keychain.save(data, for: SupabaseAPI.sessionAccount)
        } else {
            Keychain.delete(SupabaseAPI.sessionAccount)
        }
    }

    // MARK: - Auth

    /// คืน nil ถ้าต้องยืนยันอีเมลก่อน
    func signUp(email: String, password: String, metadata: [String: String]) async throws -> AuthSession? {
        let body: Data = JSONBody.make(["email": email, "password": password, "data": metadata])
        let query: [URLQueryItem] = [URLQueryItem(name: "redirect_to", value: SupabaseAPI.redirectURL)]
        let data: Data = try await send("POST", path: "auth/v1/signup", query: query, body: body, authorized: false)
        guard let newSession = SupabaseAPI.parseSession(data) else {
            return nil
        }
        store(newSession)
        return newSession
    }

    func signIn(email: String, password: String) async throws -> AuthSession {
        let body: Data = JSONBody.make(["email": email, "password": password])
        let query: [URLQueryItem] = [URLQueryItem(name: "grant_type", value: "password")]
        let data: Data = try await send("POST", path: "auth/v1/token", query: query, body: body, authorized: false)
        guard let newSession = SupabaseAPI.parseSession(data) else {
            throw APIError.decoding("No session in response")
        }
        store(newSession)
        return newSession
    }

    func exchangeCode(_ code: String, verifier: String) async throws -> AuthSession {
        let body: Data = JSONBody.make(["auth_code": code, "code_verifier": verifier])
        let query: [URLQueryItem] = [URLQueryItem(name: "grant_type", value: "pkce")]
        let data: Data = try await send("POST", path: "auth/v1/token", query: query, body: body, authorized: false)
        guard let newSession = SupabaseAPI.parseSession(data) else {
            throw APIError.decoding("No session in response")
        }
        store(newSession)
        return newSession
    }

    /// ลิงก์ยืนยันอีเมลแบบ implicit: flicko://auth-callback#access_token=...&refresh_token=...
    func adoptSession(accessToken: String, refreshToken: String, expiresIn: Double) async throws -> AuthSession {
        let temp = AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(expiresIn),
            userID: "",
            email: nil
        )
        store(temp)
        let data: Data = try await send("GET", path: "auth/v1/user")
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let userID: String = object?["id"] as? String ?? ""
        let email: String? = object?["email"] as? String
        let finalSession = AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: temp.expiresAt,
            userID: userID,
            email: email
        )
        store(finalSession)
        return finalSession
    }

    func authorizeURL(provider: String, codeChallenge: String) throws -> URL {
        guard let config = config else { throw APIError.notConfigured }
        let base: URL = config.url.appendingPathComponent("auth/v1/authorize")
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw APIError.notConfigured
        }
        components.queryItems = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: SupabaseAPI.redirectURL),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "s256")
        ]
        guard let url = components.url else { throw APIError.notConfigured }
        return url
    }

    func signOut() async {
        if session != nil {
            _ = try? await send("POST", path: "auth/v1/logout", body: Data("{}".utf8))
        }
        store(nil)
    }

    func clearSession() {
        store(nil)
    }

    private static func parseSession(_ data: Data) -> AuthSession? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let access = object["access_token"] as? String,
              let refresh = object["refresh_token"] as? String else {
            return nil
        }
        let expiresIn: Double = (object["expires_in"] as? NSNumber)?.doubleValue ?? 3_600
        let user = object["user"] as? [String: Any]
        let userID: String = user?["id"] as? String ?? ""
        let email: String? = user?["email"] as? String
        return AuthSession(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(expiresIn),
            userID: userID,
            email: email
        )
    }

    private func validSession() async throws -> AuthSession {
        guard let current = session else { throw APIError.notSignedIn }
        if current.expiresAt.timeIntervalSinceNow > 60 {
            return current
        }
        return try await refreshSession()
    }

    @discardableResult
    func refreshSession() async throws -> AuthSession {
        if let running = refreshTask {
            return try await running.value
        }
        guard let current = session else { throw APIError.notSignedIn }
        let task = Task { () throws -> AuthSession in
            let body: Data = JSONBody.make(["refresh_token": current.refreshToken])
            let query: [URLQueryItem] = [URLQueryItem(name: "grant_type", value: "refresh_token")]
            let data: Data = try await self.send("POST", path: "auth/v1/token", query: query, body: body, authorized: false)
            guard let renewed = SupabaseAPI.parseSession(data) else {
                throw APIError.decoding("No session in refresh response")
            }
            return renewed
        }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            let renewed: AuthSession = try await task.value
            store(renewed)
            return renewed
        } catch {
            if case APIError.server(let status, _) = error, status == 400 || status == 401 {
                store(nil)
                throw APIError.notSignedIn
            }
            throw error
        }
    }

    // MARK: - REST (PostgREST)

    func select<T: Decodable>(_ resource: String, _ query: [URLQueryItem]) async throws -> [T] {
        let data: Data = try await send("GET", path: "rest/v1/" + resource, query: query)
        do {
            return try FlexibleDate.makeDecoder().decode([T].self, from: data)
        } catch {
            throw APIError.decoding(String(describing: error))
        }
    }

    func insert(_ table: String, body: Data) async throws {
        _ = try await send("POST", path: "rest/v1/" + table, body: body, prefer: "return=minimal")
    }

    func update(_ table: String, _ query: [URLQueryItem], body: Data) async throws {
        _ = try await send("PATCH", path: "rest/v1/" + table, query: query, body: body, prefer: "return=minimal")
    }

    func delete(_ table: String, _ query: [URLQueryItem]) async throws {
        _ = try await send("DELETE", path: "rest/v1/" + table, query: query, prefer: "return=minimal")
    }

    func rpc(_ function: String, body: Data) async throws {
        _ = try await send("POST", path: "rest/v1/rpc/" + function, body: body)
    }

    /// เรียก RPC แล้วคืนผลลัพธ์ดิบ (JSON)
    func rpcData(_ function: String, body: Data) async throws -> Data {
        try await send("POST", path: "rest/v1/rpc/" + function, body: body)
    }

    // MARK: - Realtime

    /// token ที่ยังไม่หมดอายุ (ต่ออายุให้ถ้าใกล้หมด)
    func accessToken() async throws -> String {
        try await validSession().accessToken
    }

    /// wss://<project>.supabase.co/realtime/v1/websocket?apikey=...&vsn=1.0.0
    func realtimeURL() throws -> URL {
        guard let config = config,
              var components = URLComponents(url: config.url, resolvingAgainstBaseURL: false) else {
            throw APIError.notConfigured
        }
        components.scheme = "wss"
        components.path = "/realtime/v1/websocket"
        components.queryItems = [
            URLQueryItem(name: "apikey", value: config.key),
            URLQueryItem(name: "vsn", value: "1.0.0")
        ]
        guard let url = components.url else { throw APIError.notConfigured }
        return url
    }

    // MARK: - Storage

    /// อัปโหลดไฟล์ไปที่ bucket (โฟลเดอร์แรกต้องเป็น user id ตาม policy)
    func upload(bucket: String, path: String, data: Data, contentType: String) async throws {
        _ = try await send(
            "POST",
            path: "storage/v1/object/\(bucket)/\(path)",
            body: data,
            contentType: contentType,
            extraHeaders: ["x-upsert": "false", "cache-control": "max-age=31536000"],
            timeout: 300
        )
    }

    func removeObjects(bucket: String, paths: [String]) async throws {
        guard !paths.isEmpty else { return }
        let body: Data = JSONBody.make(["prefixes": paths])
        _ = try await send("DELETE", path: "storage/v1/object/\(bucket)", body: body)
    }

    func publicURL(bucket: String, path: String) throws -> String {
        guard let config = config else { throw APIError.notConfigured }
        return config.url.absoluteString + "/storage/v1/object/public/\(bucket)/\(path)"
    }

    /// ตำแหน่งไฟล์ใน bucket จาก public URL (ใช้ตอนลบคลิป)
    static func storagePath(fromPublicURL url: String, bucket: String) -> String? {
        let marker: String = "/storage/v1/object/public/\(bucket)/"
        guard let range = url.range(of: marker) else { return nil }
        let path: String = String(url[range.upperBound...])
        return path.isEmpty ? nil : path
    }

    /// เซิร์ฟเวอร์เปิดการล็อกอินด้วย provider นี้หรือยัง (nil = เช็กไม่ได้)
    func isProviderEnabled(_ provider: String) async -> Bool? {
        guard let data = try? await send("GET", path: "auth/v1/settings", authorized: false),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let external = object["external"] as? [String: Any] else {
            return nil
        }
        return external[provider] as? Bool
    }

    // MARK: - HTTP

    private func send(
        _ method: String,
        path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        authorized: Bool = true,
        prefer: String? = nil,
        contentType: String = "application/json",
        extraHeaders: [String: String] = [:],
        timeout: TimeInterval = 30,
        isRetry: Bool = false
    ) async throws -> Data {
        guard let config = config else { throw APIError.notConfigured }
        let base: URL = config.url.appendingPathComponent(path)
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw APIError.notConfigured
        }
        if !query.isEmpty {
            components.percentEncodedQuery = SupabaseAPI.encodeQuery(query)
        }
        guard let url = components.url else { throw APIError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue(config.key, forHTTPHeaderField: "apikey")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        for (name, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let prefer = prefer {
            request.setValue(prefer, forHTTPHeaderField: "Prefer")
        }
        if authorized {
            let current: AuthSession = try await validSession()
            request.setValue("Bearer " + current.accessToken, forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            // หน้าจอปิด/เปลี่ยนก่อนโหลดเสร็จ (SwiftUI ยกเลิก task) ไม่ใช่ปัญหาเน็ต
            throw APIError.cancelled
        } catch is CancellationError {
            throw APIError.cancelled
        } catch {
            throw APIError.network(error.localizedDescription)
        }
        let status: Int = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && authorized && !isRetry {
            try await refreshSession()
            return try await send(
                method, path: path, query: query, body: body, authorized: authorized, prefer: prefer,
                contentType: contentType, extraHeaders: extraHeaders, timeout: timeout, isRetry: true
            )
        }
        guard (200..<300).contains(status) else {
            throw APIError.server(status: status, message: SupabaseAPI.errorMessage(from: data))
        }
        return data
    }

    private static func errorMessage(from data: Data) -> String {
        if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            let keys: [String] = ["message", "msg", "error_description", "error"]
            for key in keys {
                if let text = object[key] as? String, !text.isEmpty {
                    return text
                }
            }
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

/// ตัวช่วยสร้าง query ของ PostgREST
enum Q {
    static func item(_ name: String, _ value: String) -> URLQueryItem {
        URLQueryItem(name: name, value: value)
    }

    static func eq(_ column: String, _ value: String) -> URLQueryItem {
        URLQueryItem(name: column, value: "eq." + value)
    }

    /// ตัดอักขระที่มีความหมายพิเศษใน filter ของ PostgREST ออก
    static func sanitize(_ text: String) -> String {
        let banned: Set<Character> = [",", "(", ")", "*", "%", "\"", "'", "\\", ":"]
        return String(text.filter { !banned.contains($0) })
    }
}
