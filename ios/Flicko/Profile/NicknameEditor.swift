import SwiftUI

/// ตั้งชื่อเล่นให้คนอื่น (เห็นแค่เราคนเดียว) — กล่องถามแบบมีช่องพิมพ์
struct NicknameEditorModifier: ViewModifier {
    @Binding var target: UserProfile?

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    @State private var editing: UserProfile? = nil
    @State private var text: String = ""

    func body(content: Content) -> some View {
        content
            .alert(loc.t("nickname.title"), isPresented: isPresented) {
                TextField(loc.t("nickname.placeholder"), text: $text)
                Button(loc.t("nickname.save")) {
                    save(text)
                }
                if hasNickname {
                    Button(loc.t("nickname.reset"), role: .destructive) {
                        save("")
                    }
                }
                Button(loc.t("common.cancel"), role: .cancel) {}
            } message: {
                Text(loc.format("nickname.body", "@" + (editing?.username ?? "")))
            }
            .onChange(of: target?.id) { _, _ in
                guard let user = target else { return }
                editing = user
                text = store.nickname(user.id) ?? ""
            }
    }

    private var hasNickname: Bool {
        guard let user = editing else { return false }
        return store.nickname(user.id) != nil
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { target != nil },
            set: { shown in
                if !shown {
                    target = nil
                }
            }
        )
    }

    private func save(_ value: String) {
        guard let user = editing else { return }
        Task {
            _ = await store.setNickname(user.id, value)
        }
    }
}

extension View {
    func nicknameEditor(_ target: Binding<UserProfile?>) -> some View {
        modifier(NicknameEditorModifier(target: target))
    }
}
