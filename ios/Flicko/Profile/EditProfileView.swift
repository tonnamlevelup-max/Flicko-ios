import PhotosUI
import SwiftUI
import UIKit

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
    @State private var photoItem: PhotosPickerItem?
    @State private var pickedImage: UIImage?
    @State private var removePhoto: Bool = false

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
        VStack(spacing: 10) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                AvatarView(user: previewUser, size: 88, localImage: pickedImage)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Theme.brand))
                    }
            }
            .buttonStyle(.plain)
            HStack(spacing: 16) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Text(loc.t("edit.changePhoto"))
                        .font(.system(size: 13, weight: .semibold))
                }
                if hasPhoto {
                    Button(loc.t("edit.removePhoto")) {
                        pickedImage = nil
                        photoItem = nil
                        removePhoto = true
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                } else {
                    Button(loc.t("edit.changeColor")) {
                        avatarHue = (avatarHue + 0.13).truncatingRemainder(dividingBy: 1.0)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .onChange(of: photoItem) { _, item in
            guard let item = item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    pickedImage = AvatarImageMaker.square(image)
                    removePhoto = false
                } else {
                    errorKey = "edit.photoFailed"
                }
            }
        }
    }

    private var hasPhoto: Bool {
        if pickedImage != nil { return true }
        if removePhoto { return false }
        return store.me.avatarURL != nil
    }

    private var previewUser: UserProfile {
        var user: UserProfile = store.me
        user.displayName = displayName.isEmpty ? store.me.displayName : displayName
        user.avatarHue = avatarHue
        if removePhoto {
            user.avatarURL = nil
        }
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
            var photoFailure: String? = nil
            if failure == nil {
                if let image = pickedImage {
                    if let jpeg = AvatarImageMaker.jpeg(image) {
                        photoFailure = await store.setAvatar(jpeg: jpeg)
                    } else {
                        photoFailure = "edit.photoFailed"
                    }
                } else if removePhoto && store.me.avatarURL != nil {
                    photoFailure = await store.setAvatar(jpeg: nil)
                }
            }
            isSaving = false
            if let failure = failure ?? photoFailure {
                errorKey = failure
            } else {
                dismiss()
            }
        }
    }
}

/// ทำรูปโปรไฟล์: ครอปตรงกลางเป็นสี่เหลี่ยมจัตุรัส 400x400 แล้วบีบเป็น JPEG (ไม่เกิน ~100 KB)
enum AvatarImageMaker {
    static let side: CGFloat = 400

    static func square(_ image: UIImage) -> UIImage {
        let width: CGFloat = image.size.width
        let height: CGFloat = image.size.height
        let shortest: CGFloat = min(width, height)
        guard shortest > 0 else { return image }
        let scale: CGFloat = side / shortest
        let drawWidth: CGFloat = width * scale
        let drawHeight: CGFloat = height * scale
        let origin = CGPoint(x: (side - drawWidth) / 2, y: (side - drawHeight) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: origin, size: CGSize(width: drawWidth, height: drawHeight)))
        }
    }

    static func jpeg(_ image: UIImage) -> Data? {
        image.jpegData(compressionQuality: 0.8)
    }
}
