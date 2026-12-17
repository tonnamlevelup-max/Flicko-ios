import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmSignOut: Bool = false
    @State private var selectedLanguage: AppLanguage = .english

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
        }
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
