import SwiftUI

/// Inbox (เฟส 1 เป็นหน้าว่าง แจ้งเตือน/ข้อความจริงมาในเฟส 4)
struct InboxView: View {
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Theme.brandGradient)
                Text(loc.t("inbox.empty.title"))
                    .font(.system(size: 18, weight: .bold))
                Text(loc.t("inbox.empty.body"))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .navigationTitle(loc.t("tab.inbox"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
