import SwiftUI

extension View {
    /// ส่ง environment object ต่อให้ sheet / fullScreenCover อย่างชัดเจน
    @MainActor
    func flickoEnvironment(store: AppStore, localizer: Localizer) -> some View {
        self
            .environmentObject(store)
            .environmentObject(localizer)
            .environment(\.locale, localizer.locale)
    }
}
