import SwiftUI

struct EditProfileView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var username: String = ""
    @State private var bio: String = ""
    @State private var avatarHue: Double = 0.08
    @State private var loaded: Bool = false
    @State private var isSaving: Bool = false
    @State private var errorKey: String? = nil

    private static let bioLimit: Int = 80
    private static let allowedUsernameCharacters: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789._")

    var body: some View {
        NavigationStack {
            Form {
                if let errorKey = errorKey {
                    Section {
                        Text(loc.t(errorKey))
                            .foregroundStyle(Theme.brand)
                    }
                }
                Section {
                    avatarPicker
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section {
                    TextField(loc.t("edit.name"), text: $displayName)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text(loc.t("edit.name"))
                }
                Section {
                    TextField(loc.t("edit.username"), text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: username) { _, newValue in
                            let lowered: String = newValue.lowercased()
                            if lowered != newValue {
                                username = lowered
                            }
                        }
                } header: {
                    Text(loc.t("edit.username"))
                } footer: {
                    Text(loc.t("edit.usernameRule"))
                        .foregroundStyle(isUsernameValid ? Theme.textTertiary : Theme.brand)
                }
                Section {
                    TextField(loc.t("edit.bio"), text: $bio, axis: .vertical)
                        .lineLimit(2...4)
                        .onChange(of: bio) { _, newValue in
                            if newValue.count > Self.bioLimit {
                                bio = String(newValue.prefix(Self.bioLimit))
                            }
                        }
                } header: {
                    Text(loc.t("edit.bio"))
                } footer: {
                    Text("\(bio.count)/\(Self.bioLimit)")
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle(loc.t("profile.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc.t("common.save"), action: save)
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: loadIfNeeded)
        }
    }

    private var avatarPicker: some View {
        VStack(spacing: 8) {
            Button {
                avatarHue = (avatarHue + 0.13).truncatingRemainder(dividingBy: 1.0)
            } label: {
                AvatarView(user: previewUser, size: 88)
            }
            .buttonStyle(.plain)
            Text(loc.t("edit.changeColor"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 4)
    }

    private var previewUser: UserProfile {
        var user: UserProfile = store.me
        user.displayName = displayName.isEmpty ? store.me.displayName : displayName
        user.avatarHue = avatarHue
        return user
    }

    private var isUsernameValid: Bool {
        let count: Int = username.count
        guard count >= 2 && count <= 24 else { return false }
        return username.allSatisfy { Self.allowedUsernameCharacters.contains($0) }
    }

    private var canSave: Bool {
        !isSaving && isUsernameValid && !displayName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        displayName = store.me.displayName
        username = store.me.username
        bio = store.me.bio
        avatarHue = store.me.avatarHue
    }

    private func save() {
        isSaving = true
        errorKey = nil
        Task {
            let failure: String? = await store.updateProfile(
                displayName: displayName.trimmingCharacters(in: .whitespaces),
                username: username,
                bio: bio.trimmingCharacters(in: .whitespacesAndNewlines),
                avatarHue: avatarHue
            )
            isSaving = false
            if let failure = failure {
                errorKey = failure
            } else {
                dismiss()
            }
        }
    }
}
