import BackgroundTasks
import Foundation
import UserNotifications

/// แจ้งเตือนตอนปิดแอป แบบไม่ใช้ Apple Push (Apple ID ฟรีใช้ push ไม่ได้)
/// - ขอให้ iOS ปลุกแอปมาเช็กเบื้องหลัง (BGAppRefreshTask) ทุก ~15 นาทีขึ้นไป
/// - iOS เป็นคนเลือกเวลาเอง ขึ้นกับการใช้งานและแบต อาจนานเป็นชั่วโมง หรือไม่ปลุกเลยถ้าปัดแอปทิ้ง
/// - ถ้ามีกิจกรรม/ข้อความใหม่กว่าที่เห็นครั้งล่าสุด → แจ้งเตือนในเครื่อง (local notification)
/// ทุกฟังก์ชันที่นี่ไม่ผูกกับ MainActor เพราะถูกเรียกจากคิวเบื้องหลังของระบบ
enum BackgroundRefresh {
    static let taskID: String = "com.flicko.app.inbox-refresh"
    static let enabledKey: String = "flicko.backgroundCheck"
    private static let notificationsKey: String = "flicko.lastCount.notifications"
    private static let messagesKey: String = "flicko.lastCount.messages"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// ต้องเรียกตอนแอปเริ่ม (ก่อน launch เสร็จ)
    static func register() {
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refresh)
        }
    }

    /// เรียกตอนแอปเข้าเบื้องหลัง
    static func schedule() {
        guard isEnabled else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: notificationsKey)
        UserDefaults.standard.removeObject(forKey: messagesKey)
    }

    /// แอปเปิดอยู่เห็นตัวเลขแล้ว → จำไว้ จะได้ไม่แจ้งซ้ำ
    static func remember(notifications: Int, messages: Int) {
        UserDefaults.standard.set(notifications, forKey: notificationsKey)
        UserDefaults.standard.set(messages, forKey: messagesKey)
        let total: Int = notifications + messages
        UNUserNotificationCenter.current().setBadgeCount(total) { _ in }
        if total == 0 {
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        }
    }

    /// ขอสิทธิ์แจ้งเตือน (ถามแค่ครั้งแรก ครั้งต่อไประบบจะไม่ถามซ้ำ)
    static func requestPermissionIfNeeded() {
        guard isEnabled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task {
            let ok: Bool = await check()
            task.setTaskCompleted(success: ok)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }

    /// เช็ก 1 รอบ
    static func check() async -> Bool {
        guard isEnabled, let config = BackendConfigStore.load() else { return true }
        let api: SupabaseAPI = SupabaseAPI.shared
        await api.configure(config)
        guard let data = try? await api.rpcData("inbox_counts", body: Data("{}".utf8)),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return false
        }
        let notifications: Int = (object["notifications"] as? NSNumber)?.intValue ?? 0
        let messages: Int = (object["messages"] as? NSNumber)?.intValue ?? 0
        let newNotifications: Int = notifications - UserDefaults.standard.integer(forKey: notificationsKey)
        let newMessages: Int = messages - UserDefaults.standard.integer(forKey: messagesKey)
        remember(notifications: notifications, messages: messages)
        if newNotifications > 0 || newMessages > 0 {
            await post(notifications: max(0, newNotifications), messages: max(0, newMessages))
        }
        return true
    }

    private static func post(notifications: Int, messages: Int) async {
        var parts: [String] = []
        if messages > 0 {
            parts.append(text("notify.messages", messages))
        }
        if notifications > 0 {
            parts.append(text("notify.activity", notifications))
        }
        let content = UNMutableNotificationContent()
        content.title = "Flicko"
        content.body = parts.joined(separator: " · ")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "flicko.inbox", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// ข้อความตามภาษาที่ผู้ใช้เลือกในแอป (อ่านเองตรงนี้ เพราะ Localizer เป็น MainActor)
    private static func text(_ key: String, _ count: Int) -> String {
        let saved: String = UserDefaults.standard.string(forKey: "flicko.language") ?? "en"
        let code: String = saved == "th" ? "th" : "en"
        var bundle: Bundle = Bundle.main
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"), let found = Bundle(path: path) {
            bundle = found
        }
        let template: String = bundle.localizedString(forKey: key, value: key, table: nil)
        return String(format: template, String(count) as NSString)
    }
}
