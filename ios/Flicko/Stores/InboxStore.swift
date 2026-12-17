import Foundation
import SwiftUI

/// กล่องข้อความ: แจ้งเตือนในแอป + ข้อความส่วนตัว + ตัวเลขยังไม่อ่าน
/// ข้อมูลใหม่มาทาง Realtime ทันทีถ้าเชื่อมต่อได้ และเช็กซ้ำทุก 30 วินาทีเผื่อหลุด
@MainActor
final class InboxStore: ObservableObject {
    @Published private(set) var notifications: [AppNotification] = []
    @Published private(set) var conversations: [Conversation] = []
    @Published private(set) var threads: [String: [ChatMessage]] = [:]
    @Published private(set) var unreadNotifications: Int = 0
    @Published private(set) var unreadMessages: Int = 0
    @Published private(set) var isLoadingNotifications: Bool = false
    @Published private(set) var isLoadingConversations: Bool = false

    /// แชตที่เปิดอยู่ (ให้ Realtime โหลดข้อความใหม่ของห้องนี้ทันที)
    var openThreadID: String?

    private var myID: String = ""
    private let api: SupabaseAPI = SupabaseAPI.shared
    private let realtime = RealtimeClient()
    private var pollTask: Task<Void, Never>?

    var badgeCount: Int { unreadNotifications + unreadMessages }

    // MARK: - Lifecycle

    func start(myID newID: String) {
        guard !newID.isEmpty, newID != myID else { return }
        stop()
        myID = newID
        realtime.start(api: api, userID: newID) { [weak self] table in
            Task { await self?.handleChange(table: table) }
        }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshCounts()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    func stop() {
        realtime.stop()
        pollTask?.cancel()
        pollTask = nil
        myID = ""
        notifications = []
        conversations = []
        threads = [:]
        unreadNotifications = 0
        unreadMessages = 0
        openThreadID = nil
    }

    private func handleChange(table: String) async {
        await refreshCounts()
        if table == "messages" {
            await loadConversations()
            if let open = openThreadID {
                await loadThread(with: open)
            }
        } else if table == "notifications" && !notifications.isEmpty {
            await loadNotifications()
        }
    }

    // MARK: - Counts

    func refreshCounts() async {
        guard !myID.isEmpty else { return }
        guard let data = try? await api.rpcData("inbox_counts", body: Data("{}".utf8)),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        unreadNotifications = (object["notifications"] as? NSNumber)?.intValue ?? 0
        unreadMessages = (object["messages"] as? NSNumber)?.intValue ?? 0
        BackgroundRefresh.remember(notifications: unreadNotifications, messages: unreadMessages)
    }

    // MARK: - Notifications

    func loadNotifications() async {
        guard !myID.isEmpty else { return }
        isLoadingNotifications = notifications.isEmpty
        defer { isLoadingNotifications = false }
        if let rows: [AppNotification] = try? await api.select("notification_feed", [
            Q.item("select", "*"), Q.item("order", "created_at.desc"), Q.item("limit", "100")
        ]) {
            notifications = rows
        }
    }

    func markNotificationsRead() async {
        guard unreadNotifications > 0 else { return }
        unreadNotifications = 0
        BackgroundRefresh.remember(notifications: 0, messages: unreadMessages)
        try? await api.rpc("mark_notifications_read", body: Data("{}".utf8))
    }

    // MARK: - Messages

    func loadConversations() async {
        guard !myID.isEmpty else { return }
        isLoadingConversations = conversations.isEmpty
        defer { isLoadingConversations = false }
        if let rows: [Conversation] = try? await api.select("conversations", [Q.item("select", "*")]) {
            conversations = rows.sorted { $0.lastAt > $1.lastAt }
        }
    }

    func conversation(with otherID: String) -> Conversation? {
        conversations.first { $0.otherID == otherID }
    }

    func loadThread(with otherID: String) async {
        guard !myID.isEmpty else { return }
        let filter: String = "(and(sender_id.eq.\(myID),recipient_id.eq.\(otherID)),and(sender_id.eq.\(otherID),recipient_id.eq.\(myID)))"
        guard let rows: [ChatMessage] = try? await api.select("messages", [
            Q.item("select", "*"), Q.item("or", filter), Q.item("order", "created_at.asc"), Q.item("limit", "300")
        ]) else { return }
        let pending: [ChatMessage] = (threads[otherID] ?? []).filter { $0.isPending }
        threads[otherID] = rows + pending
        if rows.contains(where: { $0.senderID == otherID && $0.readAt == nil }) {
            try? await api.rpc("mark_thread_read", body: JSONBody.make(["p_other": otherID]))
            await refreshCounts()
            if let index = conversations.firstIndex(where: { $0.otherID == otherID }) {
                conversations[index].unreadCount = 0
            }
        }
    }

    /// ส่งข้อความ: โชว์ทันทีแบบรอส่ง แล้วโหลดห้องใหม่เมื่อส่งสำเร็จ
    func send(to otherID: String, body: String) async -> Bool {
        let text: String = String(body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard !text.isEmpty, !myID.isEmpty else { return false }
        let temp = ChatMessage(
            id: "pending-" + UUID().uuidString,
            senderID: myID,
            recipientID: otherID,
            body: text,
            createdAt: Date(),
            readAt: nil,
            isPending: true
        )
        threads[otherID, default: []].append(temp)
        do {
            try await api.insert("messages", body: JSONBody.make(["recipient_id": otherID, "body": text]))
            threads[otherID]?.removeAll { $0.id == temp.id }
            await loadThread(with: otherID)
            await loadConversations()
            return true
        } catch {
            threads[otherID]?.removeAll { $0.id == temp.id }
            return false
        }
    }

    /// กดอีโมจิให้ข้อความที่ได้รับ (nil = เอาออก) เปลี่ยนบนจอทันที แล้วค่อยส่งไปเซิร์ฟเวอร์
    func react(to message: ChatMessage, otherID: String, reaction: String?) async {
        guard message.recipientID == myID else { return }
        let previous: String? = message.reaction
        setReaction(reaction, messageID: message.id, otherID: otherID)
        do {
            let value: Any = reaction ?? NSNull()
            try await api.rpc("react_message", body: JSONBody.make(["p_message": message.id, "p_reaction": value]))
        } catch {
            setReaction(previous, messageID: message.id, otherID: otherID)
        }
    }

    private func setReaction(_ reaction: String?, messageID: String, otherID: String) {
        guard var list = threads[otherID], let index = list.firstIndex(where: { $0.id == messageID }) else { return }
        list[index].reaction = reaction
        threads[otherID] = list
    }

}
