import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss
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
