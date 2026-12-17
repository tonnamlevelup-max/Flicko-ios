import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en"
    case thai = "th"

    var id: String { rawValue }

    /// แสดงชื่อภาษาด้วยภาษานั้นเอง
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .thai: return "ไทย"
        }
    }
}

/// ตัวจัดการภาษาในแอป ค่าเริ่มต้นเป็นอังกฤษ ผู้ใช้เปลี่ยนเป็นไทยได้ในหน้าตั้งค่า
@MainActor
final class Localizer: ObservableObject {
    static let storageKey = "flicko.language"

    @Published private(set) var language: AppLanguage
    private var bundle: Bundle
    private let fallbackBundle: Bundle

    init() {
        let saved: String = UserDefaults.standard.string(forKey: Localizer.storageKey) ?? ""
        let lang: AppLanguage = AppLanguage(rawValue: saved) ?? .english
        language = lang
        bundle = Localizer.makeBundle(for: lang)
        fallbackBundle = Localizer.makeBundle(for: .english)
    }

    var locale: Locale {
        switch language {
        case .english: return Locale(identifier: "en_US")
        case .thai: return Locale(identifier: "th_TH")
        }
    }

    func setLanguage(_ newValue: AppLanguage) {
        guard newValue != language else { return }
        UserDefaults.standard.set(newValue.rawValue, forKey: Localizer.storageKey)
        bundle = Localizer.makeBundle(for: newValue)
        language = newValue
    }

    /// ดึงข้อความตาม key ถ้าไม่มีในภาษาที่เลือกจะ fallback ไปภาษาอังกฤษ
    func t(_ key: String) -> String {
        let missing = "\u{0}missing"
        let value: String = bundle.localizedString(forKey: key, value: missing, table: nil)
        if value != missing { return value }
        return fallbackBundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// ข้อความที่มีตัวแปร ใช้ %@ เท่านั้น (ส่งเป็น String ทุกตัว)
    func format(_ key: String, _ args: String...) -> String {
        let template: String = t(key)
        let cArgs: [CVarArg] = args.map { $0 as NSString }
        return String(format: template, locale: locale, arguments: cArgs)
    }

    func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private static func makeBundle(for language: AppLanguage) -> Bundle {
        if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
           let languageBundle = Bundle(path: path) {
            return languageBundle
        }
        return Bundle.main
    }
}

enum CountFormatter {
    /// 999 → "999", 12_300 → "12.3K", 1_250_000 → "1.3M"
    static func compact(_ value: Int) -> String {
        let doubleValue: Double = Double(value)
        if value >= 1_000_000 {
            return trimmed(doubleValue / 1_000_000.0) + "M"
        }
        if value >= 10_000 {
            return trimmed(doubleValue / 1_000.0) + "K"
        }
        return String(value)
    }

    private static func trimmed(_ value: Double) -> String {
        let text: String = String(format: "%.1f", value)
        if text.hasSuffix(".0") {
            return String(text.dropLast(2))
        }
        return text
    }
}

enum CaptionFormatter {
    /// ทำ #แฮชแท็ก และ @mention ให้เป็นตัวหนา (ต่อ Text ทีละคำ)
    static func text(_ caption: String) -> Text {
        let words: [Substring] = caption.split(separator: " ", omittingEmptySubsequences: false)
        var result: Text = Text(verbatim: "")
        for (index, word) in words.enumerated() {
            let value: String = String(word)
            let isTag: Bool = value.hasPrefix("#") || value.hasPrefix("@")
            let piece: Text = isTag ? Text(verbatim: value).bold() : Text(verbatim: value)
            if index == 0 {
                result = piece
            } else {
                result = result + Text(verbatim: " ") + piece
            }
        }
        return result
    }

    /// แบบแตะได้: #แฮชแท็ก เป็นลิงก์ flicko://tag/<แท็ก> (จัดการด้วย OpenURLAction)
    @MainActor
    static func attributed(_ caption: String) -> AttributedString {
        let words: [Substring] = caption.split(separator: " ", omittingEmptySubsequences: false)
        var result = AttributedString()
        for (index, word) in words.enumerated() {
            if index > 0 {
                result.append(AttributedString(" "))
            }
            let value: String = String(word)
            var piece = AttributedString(value)
            if value.hasPrefix("#") || value.hasPrefix("@") {
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            if value.hasPrefix("#"), let tag = AppStore.hashtags(in: value).first, let url = tagURL(tag) {
                piece.link = url
            }
            result.append(piece)
        }
        return result
    }

    static func tagURL(_ tag: String) -> URL? {
        var components = URLComponents()
        components.scheme = "flicko"
        components.host = "tag"
        components.path = "/" + tag
        return components.url
    }

    /// อ่านแท็กกลับจากลิงก์ flicko://tag/<แท็ก>
    static func tag(from url: URL) -> String? {
        guard url.scheme == "flicko", url.host == "tag" else { return nil }
        let tag: String = String(url.path.dropFirst())
        return tag.isEmpty ? nil : tag
    }
}
