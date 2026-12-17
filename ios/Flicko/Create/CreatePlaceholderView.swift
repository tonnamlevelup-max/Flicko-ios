import SwiftUI

/// หน้าสร้างคลิป (เฟส 1 เป็น placeholder กล้อง/ตัดต่อ/โพสต์มาในเฟส 3)
struct CreatePlaceholderView: View {
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.brandGradient)
                        .frame(width: 88, height: 88)
                    Image(systemName: "video.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.white)
                }
                Text(loc.t("create.title"))
                    .font(.system(size: 22, weight: .bold))
                Text(loc.t("create.body"))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
            }
            .padding(.leading, 8)
            .accessibilityLabel(Text(loc.t("common.close")))
        }
    }
}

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
