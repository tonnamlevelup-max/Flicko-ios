import SwiftUI
import AVFoundation

@main
struct FlickoApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var localizer = Localizer()
    @StateObject private var auth = AuthService()
    @StateObject private var inbox = InboxStore()

    init() {
        AudioSessionConfigurator.configure()
    }

    var body: some Scene {
        WindowGroup {
            AuthGateView()
                .environmentObject(auth)
                .environmentObject(store)
                .environmentObject(inbox)
                .environmentObject(localizer)
                .environment(\.locale, localizer.locale)
                .preferredColorScheme(.dark)
                .tint(Theme.brand)
        }
    }
}

enum AudioSessionConfigurator {
    /// ให้เสียงคลิปดังแม้เปิดโหมดเงียบ แบบเดียวกับแอปวิดีโอสั้นทั่วไป
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }
}
