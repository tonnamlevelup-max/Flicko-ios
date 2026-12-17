import Foundation

/// ไคลเอนต์ Supabase Realtime แบบเบา (Phoenix channel ผ่าน WebSocket)
/// ฟังเฉพาะแถวใหม่ใน messages / notifications ที่ส่งถึงเรา แล้วแจ้งชื่อตารางกลับไป
/// หลุดเมื่อไหร่จะต่อใหม่เอง (รอนานขึ้นเรื่อยๆ สูงสุด 30 วินาที)
@MainActor
final class RealtimeClient {
    private(set) var isConnected: Bool = false

    private var loop: Task<Void, Never>?
    private var socket: URLSessionWebSocketTask?
    private var ref: Int = 0
    private var currentToken: String = ""

    func start(api: SupabaseAPI, userID: String, onChange: @escaping (String) -> Void) {
        stop()
        loop = Task { [weak self] in
            var attempt: Int = 0
            while !Task.isCancelled {
                guard let self = self else { return }
                do {
                    try await self.runOnce(api: api, userID: userID, onChange: onChange)
                    attempt = 0
                } catch {
                    attempt += 1
                }
                self.isConnected = false
                if Task.isCancelled { return }
                let wait: UInt64 = UInt64(min(30, 2 * max(1, attempt)))
                try? await Task.sleep(nanoseconds: wait * 1_000_000_000)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        isConnected = false
    }

    private func nextRef() -> String {
        ref += 1
        return String(ref)
    }

    private func runOnce(api: SupabaseAPI, userID: String, onChange: @escaping (String) -> Void) async throws {
        let url: URL = try await api.realtimeURL()
        currentToken = try await api.accessToken()
        let task: URLSessionWebSocketTask = URLSession.shared.webSocketTask(with: url)
        socket = task
        task.resume()

        let topic: String = "realtime:flicko-inbox-\(userID)"
        let changes: [[String: Any]] = [
            ["event": "INSERT", "schema": "public", "table": "messages", "filter": "recipient_id=eq.\(userID)"],
            ["event": "INSERT", "schema": "public", "table": "notifications", "filter": "recipient_id=eq.\(userID)"],
            // อีกฝั่งกดอีโมจิให้ข้อความที่เราส่ง
            ["event": "UPDATE", "schema": "public", "table": "messages", "filter": "sender_id=eq.\(userID)"],
            // แชตกลุ่ม: เซิร์ฟเวอร์กรองตามสิทธิ์ (RLS) ส่งมาเฉพาะกลุ่มที่เราอยู่
            ["event": "INSERT", "schema": "public", "table": "group_messages"]
        ]
        let joinRef: String = nextRef()
        try await send(task, [
            "topic": topic,
            "event": "phx_join",
            "payload": [
                "config": [
                    "broadcast": ["ack": false, "self": false],
                    "presence": ["key": ""],
                    "postgres_changes": changes,
                    "private": false
                ],
                "access_token": currentToken
            ],
            "ref": joinRef,
            "join_ref": joinRef
        ])

        // heartbeat ทุก 25 วินาที + ส่ง token ใหม่เมื่อถูกต่ออายุ
        let heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard let self = self, !Task.isCancelled else { return }
                try? await self.send(task, ["topic": "phoenix", "event": "heartbeat", "payload": [String: Any](), "ref": self.nextRef()])
                if let fresh = try? await api.accessToken(), fresh != self.currentToken {
                    self.currentToken = fresh
                    try? await self.send(task, ["topic": topic, "event": "access_token", "payload": ["access_token": fresh], "ref": self.nextRef()])
                }
            }
        }
        defer {
            heartbeat.cancel()
            task.cancel(with: .goingAway, reason: nil)
        }

        while !Task.isCancelled {
            let message: URLSessionWebSocketTask.Message = try await task.receive()
            let text: String
            switch message {
            case .string(let value):
                text = value
            case .data(let data):
                text = String(data: data, encoding: .utf8) ?? ""
            @unknown default:
                continue
            }
            guard let data = text.data(using: .utf8),
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let event = object["event"] as? String else { continue }
            let payload = object["payload"] as? [String: Any]
            switch event {
            case "phx_reply":
                if let status = payload?["status"] as? String {
                    if status == "ok" {
                        isConnected = true
                    } else if (object["ref"] as? String) == joinRef {
                        throw APIError.server(status: 0, message: "realtime join failed")
                    }
                }
            case "postgres_changes":
                let change = payload?["data"] as? [String: Any]
                if let table = change?["table"] as? String {
                    onChange(table)
                }
            case "phx_error", "phx_close":
                throw APIError.network("realtime closed")
            default:
                break
            }
        }
    }

    private func send(_ task: URLSessionWebSocketTask, _ object: [String: Any]) async throws {
        let data: Data = try JSONSerialization.data(withJSONObject: object)
        let text: String = String(data: data, encoding: .utf8) ?? "{}"
        try await task.send(.string(text))
    }
}
