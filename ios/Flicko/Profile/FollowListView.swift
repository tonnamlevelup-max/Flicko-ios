import SwiftUI

/// รายชื่อ กำลังติดตาม / ผู้ติดตาม (สลับแท็บได้ด้านบน)
struct FollowListView: View {
    let userID: String
    @State var kind: FollowListKind

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var state: FollowListState = .loading

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $kind) {
                Text(loc.t("profile.following") + " " + CountFormatter.compact(store.followingCount(userID)))
                    .tag(FollowListKind.following)
                Text(loc.t("profile.followers") + " " + CountFormatter.compact(store.followerCount(userID)))
                    .tag(FollowListKind.followers)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            content
        }
        .background(Theme.background)
        .navigationTitle("@" + (store.user(userID)?.username ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: kind) {
            state = .loading
            state = await store.followList(of: userID, kind: kind)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .hidden:
            message(icon: "lock.fill", text: loc.t(kind == .followers ? "follow.hiddenFollowers" : "follow.hiddenFollowing"))
        case .failed:
            message(icon: "wifi.exclamationmark", text: loc.t("error.generic"))
        case .loaded(let users):
            if users.isEmpty {
                message(icon: "person.2", text: loc.t(kind == .followers ? "follow.emptyFollowers" : "follow.emptyFollowing"))
            } else {
                List(users) { user in
                    FollowRow(
                        user: user,
                        isFollowersTab: kind == .followers,
                        canRemove: kind == .followers && userID == store.myID,
                        onRemove: { remove(user) }
                    )
                        .listRowBackground(Theme.background)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    /// เอาผู้ติดตามคนนี้ออก (เฉพาะรายชื่อผู้ติดตามของตัวเอง)
    private func remove(_ user: UserProfile) {
        guard case .loaded(let users) = state else { return }
        state = .loaded(users.filter { $0.id != user.id })
        Task {
            let ok: Bool = await store.removeFollower(user.id)
            if !ok {
                state = .loaded(users)
            }
        }
    }

    private func message(icon: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(Theme.brand)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum FollowListKind: String, Hashable {
    case followers, following
}

enum FollowListState {
    case loading
    case loaded([UserProfile])
    case hidden
    case failed
}

private struct FollowRow: View {
    let user: UserProfile
    var isFollowersTab: Bool = false
    var canRemove: Bool = false
    var onRemove: () -> Void = {}

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: ProfileRoute(userID: user.id)) {
                HStack(spacing: 12) {
                    AvatarView(user: user, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(user.shownName)
                                .font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                            if user.isVerified {
                                VerifiedBadge(size: 13)
                            }
                        }
                        Text("@" + user.username)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            if user.id != store.myID {
                followButton
            }
            if canRemove {
                Menu {
                    Button(role: .destructive, action: onRemove) {
                        Label(loc.t("follow.remove"), systemImage: "person.badge.minus")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(loc.t("safety.options")))
            }
        }
        .padding(.vertical, 4)
    }

    private var followButton: some View {
        let following: Bool = store.isFollowing(user.id)
        return Button {
            store.rememberUser(user)
            store.toggleFollow(user.id)
        } label: {
            // ในรายชื่อผู้ติดตาม ถ้าเราติดตามกลับแล้ว = เพื่อนกัน
            Text(loc.t(following ? (isFollowersTab ? "follow.friends" : "profile.followingState") : (isFollowersTab ? "follow.followBack" : "action.follow")))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 104, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(following ? AnyShapeStyle(Theme.surfaceRaised) : AnyShapeStyle(Theme.brandGradient))
                )
        }
        .buttonStyle(.borderless)
    }
}
