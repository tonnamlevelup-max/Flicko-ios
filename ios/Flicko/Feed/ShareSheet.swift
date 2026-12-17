import SwiftUI

/// แชร์คลิปให้เพื่อนใน Flicko (ส่งเข้าแชต) + ปุ่มแชร์ออกไปแอปอื่น
struct ShareToFriendsSheet: View {
    let video: Video
    let shareText: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var people: [UserProfile] = []
    @State private var selected: Set<String> = []
    @State private var query: String = ""
    @State private var note: String = ""
    @State private var isLoading: Bool = true
    @State private var isSending: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            Text(loc.t("share.title"))
                .font(.system(size: 16, weight: .bold))
                .padding(.top, 18)
                .padding(.bottom, 10)
            searchField
            list
            footer
        }
        .background(Theme.surface)
        .task { await loadPeople() }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textTertiary)
            TextField(loc.t("share.search"), text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceRaised))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var filtered: [UserProfile] {
        let text: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return people }
        return people.filter { $0.username.lowercased().contains(text) || $0.displayName.lowercased().contains(text) }
    }

    @ViewBuilder
    private var list: some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filtered.isEmpty {
            Text(loc.t(people.isEmpty ? "share.empty" : "follow.noResults"))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { person in
                        personRow(person)
                    }
                }
            }
        }
    }

    private func personRow(_ person: UserProfile) -> some View {
        let isOn: Bool = selected.contains(person.id)
        return Button {
            if isOn {
                selected.remove(person.id)
            } else if selected.count < 20 {
                selected.insert(person.id)
            }
        } label: {
            HStack(spacing: 12) {
                AvatarView(user: person, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(person.shownName)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                        if person.isVerified {
                            VerifiedBadge(size: 12)
                        }
                    }
                    Text("@" + person.username)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(isOn ? Theme.brand : Theme.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle().fill(Theme.divider).frame(height: 0.5)
            if !selected.isEmpty {
                TextField(loc.t("share.note"), text: $note)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceRaised))
                    .padding(.horizontal, 16)
            }
            HStack(spacing: 10) {
                ShareLink(item: shareText) {
                    Label(loc.t("share.more"), systemImage: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
                }
                Button(action: send) {
                    Group {
                        if isSending {
                            ProgressView().tint(Color.white)
                        } else {
                            Text(selected.isEmpty ? loc.t("share.send") : loc.format("share.sendCount", String(selected.count)))
                                .font(.system(size: 15, weight: .bold))
                        }
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(selected.isEmpty ? AnyShapeStyle(Theme.surfaceRaised) : AnyShapeStyle(Theme.brandGradient))
                    )
                }
                .buttonStyle(.plain)
                .disabled(selected.isEmpty || isSending)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    /// คนที่คุยด้วยล่าสุดก่อน แล้วตามด้วยคนที่เราติดตาม
    private func loadPeople() async {
        var list: [UserProfile] = await store.recentChatPartners()
        if case .loaded(let following) = await store.followList(of: store.myID, kind: .following) {
            for person in following where !list.contains(where: { $0.id == person.id }) {
                list.append(person)
            }
        }
        people = list.filter { $0.id != store.myID && !store.isBlocked($0.id) }
        isLoading = false
    }

    private func send() {
        let recipients: [String] = Array(selected)
        isSending = true
        Task {
            let ok: Bool = await store.shareVideo(video.id, to: recipients, note: note)
            isSending = false
            if ok {
                dismiss()
            }
        }
    }
}

/// การ์ดคลิปที่แชร์มาในแชต (แตะเพื่อดู)
struct SharedVideoCard: View {
    let videoID: String
    let onOpen: (Video) -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var video: Video?
    @State private var missing: Bool = false

    var body: some View {
        Button {
            if let video = video {
                onOpen(video)
            }
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let video = video {
                    FillImage(name: video.thumbnailName)
                } else {
                    Theme.surfaceRaised
                }
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    if let video = video {
                        Text("@" + video.authorUsername)
                            .font(.system(size: 13, weight: .bold))
                        if !video.caption.isEmpty {
                            Text(video.caption)
                                .font(.system(size: 12))
                                .lineLimit(2)
                        }
                    } else if missing {
                        Text(loc.t("share.unavailable"))
                            .font(.system(size: 12))
                    }
                }
                .foregroundStyle(Color.white)
                .padding(8)
                if video != nil {
                    Image(systemName: "play.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 150, height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .task(id: videoID) {
            video = await store.fetchVideo(videoID)
            missing = video == nil
        }
    }
}
