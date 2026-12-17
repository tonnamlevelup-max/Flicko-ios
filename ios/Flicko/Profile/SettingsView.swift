import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmSignOut: Bool = false
    @State private var selectedLanguage: AppLanguage = .english
    @AppStorage(BackgroundRefresh.enabledKey) private var backgroundCheck: Bool = true
    @State private var cacheBytes: Int64 = -1
    @State private var showFollowing: Bool = true
    @State private var showFollowers: Bool = true
    @State private var privacyLoaded: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(loc.t("settings.language"), selection: $selectedLanguage) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.nativeName).tag(language)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text(loc.t("settings.language"))
                }

                Section {
                    row(title: loc.t("settings.email"), value: auth.email ?? "-")
                    row(title: loc.t("settings.server"), value: auth.serverHost)
                    Button(role: .destructive) {
                        confirmSignOut = true
                    } label: {
                        Text(loc.t("settings.signOut"))
                    }
                } header: {
                    Text(loc.t("settings.account"))
                }

                if store.isAdmin {
                    Section {
                        NavigationLink {
                            ModerationView()
                        } label: {
                            Label(loc.t("mod.title"), systemImage: "checkmark.shield")
                        }
                    } header: {
                        Text(loc.t("mod.section"))
                    }
                }

                Section {
                    Toggle(isOn: $showFollowing) {
                        Text(loc.t("privacy.showFollowing"))
                    }
                    .tint(Theme.brand)
                    Toggle(isOn: $showFollowers) {
                        Text(loc.t("privacy.showFollowers"))
                    }
                    .tint(Theme.brand)
                } header: {
                    Text(loc.t("privacy.title"))
                } footer: {
                    Text(loc.t("privacy.note"))
                }

                Section {
                    Toggle(isOn: $backgroundCheck) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc.t("settings.backgroundCheck"))
                            Text(loc.t("settings.backgroundCheckNote"))
                                .font(.footnote)
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .tint(Theme.brand)
                } header: {
                    Text(loc.t("settings.notifications"))
                }

                Section {
                    row(title: loc.t("settings.videoCache"), value: cacheText)
                    Button {
                        Task {
                            await VideoCache.shared.clear()
                            await refreshCacheSize()
                            store.toastKey = "settings.cacheCleared"
                        }
                    } label: {
                        Text(loc.t("settings.clearCache"))
                    }
                } header: {
                    Text(loc.t("settings.storage"))
                }

                Section {
                    row(title: loc.t("settings.version"), value: versionText)
                    row(title: loc.t("settings.phase"), value: loc.t("settings.phaseValue"))
                } header: {
                    Text(loc.t("settings.about"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle(loc.t("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc.t("common.done")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog(loc.t("settings.signOutConfirm"), isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button(loc.t("settings.signOut"), role: .destructive) {
                    Task {
                        store.reset()
                        BackgroundRefresh.cancel()
                        BackgroundRefresh.forget()
                        await auth.signOut()
                        dismiss()
                    }
                }
                Button(loc.t("common.cancel"), role: .cancel) {}
            }
            .onAppear {
                selectedLanguage = loc.language
            }
            .onChange(of: selectedLanguage) { _, newValue in
                loc.setLanguage(newValue)
            }
            .onChange(of: backgroundCheck) { _, isOn in
                if isOn {
                    BackgroundRefresh.requestPermissionIfNeeded()
                    BackgroundRefresh.schedule()
                } else {
                    BackgroundRefresh.cancel()
                }
            }
            .task {
                await refreshCacheSize()
            }
            .onAppear {
                showFollowing = store.me.showFollowing
                showFollowers = store.me.showFollowers
                privacyLoaded = true
            }
            .onChange(of: showFollowing) { _, _ in
                savePrivacy()
            }
            .onChange(of: showFollowers) { _, _ in
                savePrivacy()
            }
        }
    }

    /// บันทึกทันทีที่สลับ ถ้าไม่สำเร็จจะคืนค่าเดิม
    private func savePrivacy() {
        guard privacyLoaded else { return }
        let following: Bool = showFollowing
        let followers: Bool = showFollowers
        guard following != store.me.showFollowing || followers != store.me.showFollowers else { return }
        Task {
            let ok: Bool = await store.setFollowPrivacy(showFollowing: following, showFollowers: followers)
            if !ok {
                privacyLoaded = false
                showFollowing = store.me.showFollowing
                showFollowers = store.me.showFollowers
                privacyLoaded = true
            }
        }
    }

    private var cacheText: String {
        guard cacheBytes >= 0 else { return "…" }
        return ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file)
    }

    private func refreshCacheSize() async {
        cacheBytes = await VideoCache.shared.sizeBytes()
    }

    private var versionText: String {
        let info: [String: Any] = Bundle.main.infoDictionary ?? [:]
        let version: String = info["CFBundleShortVersionString"] as? String ?? "-"
        let build: String = info["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }

    private func row(title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
