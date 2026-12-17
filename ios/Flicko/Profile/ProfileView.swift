import SwiftUI

enum ProfileTab: Hashable {
    case videos
    case liked
    case saved
}

/// หน้าโปรไฟล์ (ของฉัน และของคนอื่น)
struct ProfileView: View {
    let userID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var inbox: InboxStore

    @State private var tab: ProfileTab = .videos
    @State private var feedLaunch: FeedLaunch? = nil
    @State private var showEdit: Bool = false
    @State private var showStats: Bool = false
    @State private var showTotalLikes: Bool = false
    @State private var showSettings: Bool = false
    @State private var reportTarget: ReportTarget? = nil
    @State private var confirmBlock: Bool = false
    @State private var showChat: Bool = false
    @State private var nicknameTarget: UserProfile? = nil
    @State private var showDrafts: Bool = false
    @ObservedObject private var drafts: DraftLibrary = DraftLibrary.shared

    private var isMe: Bool { userID == store.myID }

    private var profile: UserProfile? { store.user(userID) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ProfileHeader(userID: userID, onLikes: { showTotalLikes = true })
                    .padding(.top, 12)
                actionRow
                    .padding(.top, 16)
                bioText
                    .padding(.top, 14)
                    .padding(.horizontal, 32)
                tabBar
                    .padding(.top, 18)
                if isMe && tab == .videos && !drafts.drafts.isEmpty {
                    DraftsEntryRow(count: drafts.drafts.count) {
                        showDrafts = true
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                }
                grid
            }
        }
        .background(Theme.background)
        .overlay {
            if showTotalLikes {
                TotalLikesDialog(
                    username: profile?.username ?? "",
                    total: store.totalLikes(userID),
                    onClose: { showTotalLikes = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: showTotalLikes)
        .refreshable {
            await reload()
        }
        .task(id: userID) {
            await reload()
        }
        .onChange(of: tab) { _, newTab in
            if isMe && newTab != .videos {
                Task { await store.loadLikedAndSaved() }
            }
        }
        .navigationTitle(profile.map { store.displayName($0) } ?? "")
        .nicknameEditor($nicknameTarget)
        .fullScreenCover(isPresented: $showDrafts) {
            DraftsView()
                .flickoEnvironment(store: store, localizer: loc)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isMe {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(Text(loc.t("settings.title")))
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            nicknameTarget = profile
                        } label: {
                            Label(loc.t("nickname.customize"), systemImage: "pencil")
                        }
                        Button {
                            reportTarget = ReportTarget(videoID: nil, userID: userID, commentID: nil)
                        } label: {
                            Label(loc.t("safety.reportUser"), systemImage: "flag")
                        }
                        if store.isBlocked(userID) {
                            Button {
                                Task { _ = await store.setBlocked(userID, false) }
                            } label: {
                                Label(loc.t("safety.unblock"), systemImage: "hand.raised.slash")
                            }
                        } else {
                            Button(role: .destructive) {
                                confirmBlock = true
                            } label: {
                                Label(loc.t("safety.block"), systemImage: "hand.raised")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text(loc.t("safety.options")))
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            EditProfileView()
                .flickoEnvironment(store: store, localizer: loc)
        }
        .sheet(isPresented: $showStats) {
            StatsView()
                .flickoEnvironment(store: store, localizer: loc)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .flickoEnvironment(store: store, localizer: loc)
                .environmentObject(auth)
        }
        .sheet(isPresented: $showChat) {
            NavigationStack {
                ChatView(otherID: userID)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(loc.t("common.close")) { showChat = false }
                        }
                    }
            }
            .flickoEnvironment(store: store, localizer: loc)
            .environmentObject(inbox)
        }
        .sheet(item: $reportTarget) { target in
            ReportSheet(target: target, onDone: {})
                .flickoEnvironment(store: store, localizer: loc)
        }
        .confirmationDialog(
            loc.format("safety.blockConfirm", profile?.username ?? ""),
            isPresented: $confirmBlock,
            titleVisibility: .visible
        ) {
            Button(loc.t("safety.block"), role: .destructive) {
                Task { _ = await store.setBlocked(userID, true) }
            }
            Button(loc.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(loc.t("safety.blockExplain"))
        }
        .fullScreenCover(item: $feedLaunch) { launch in
            FeedCover(launch: launch)
                .flickoEnvironment(store: store, localizer: loc)
        }
    }

    private func reload() async {
        await store.loadProfile(userID)
        if isMe {
            await store.loadLikedAndSaved()
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private var actionRow: some View {
        if isMe {
            HStack(spacing: 8) {
                Button {
                    showEdit = true
                } label: {
                    SecondaryButtonLabel(title: loc.t("profile.edit"))
                }
                .buttonStyle(.plain)
                Button {
                    showStats = true
                } label: {
                    SecondaryButtonLabel(title: loc.t("stats.title"))
                }
                .buttonStyle(.plain)
                Button {
                    showSettings = true
                } label: {
                    SecondaryButtonLabel(title: loc.t("settings.title"))
                }
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 8) {
                followButton
                Button {
                    showChat = true
                } label: {
                    SecondaryButtonLabel(title: loc.t("profile.message"))
                }
                .buttonStyle(.plain)
                .disabled(store.isBlocked(userID))
                .opacity(store.isBlocked(userID) ? 0.5 : 1)
            }
        }
    }

    private var followButton: some View {
        let following: Bool = store.isFollowing(userID)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                store.toggleFollow(userID)
            }
        } label: {
            Text(following ? loc.t("profile.followingState") : loc.t("profile.follow"))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 150, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(following ? Theme.surfaceRaised : Theme.brand)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var bioText: some View {
        let bio: String = profile?.bio ?? ""
        if bio.isEmpty {
            Text(isMe ? loc.t("profile.noBioMe") : loc.t("profile.noBio"))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textTertiary)
        } else {
            Text(bio)
                .font(.system(size: 14))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Tabs + grid

    private var availableTabs: [ProfileTab] {
        isMe ? [.videos, .liked, .saved] : [.videos]
    }

    private var tabBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(availableTabs, id: \.self) { item in
                    tabButton(item)
                }
            }
            Rectangle().fill(Theme.divider).frame(height: 0.5)
        }
    }

    private func tabButton(_ item: ProfileTab) -> some View {
        let selected: Bool = tab == item
        return Button {
            tab = item
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon(for: item))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? Color.white : Theme.textTertiary)
                Rectangle()
                    .fill(selected ? Color.white : Color.clear)
                    .frame(width: 44, height: 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title(for: item)))
    }

    private func icon(for item: ProfileTab) -> String {
        switch item {
        case .videos: return "square.grid.3x3.fill"
        case .liked: return "heart"
        case .saved: return "bookmark"
        }
    }

    private func title(for item: ProfileTab) -> String {
        switch item {
        case .videos: return loc.t("profile.tab.videos")
        case .liked: return loc.t("profile.tab.liked")
        case .saved: return loc.t("profile.tab.saved")
        }
    }

    private var gridVideos: [Video] {
        switch tab {
        case .videos: return store.videosOf(userID)
        case .liked: return store.likedVideos
        case .saved: return store.savedVideos
        }
    }

    private var emptyText: String {
        switch tab {
        case .videos: return isMe ? loc.t("profile.empty.myVideos") : loc.t("profile.empty.userVideos")
        case .liked: return loc.t("profile.empty.liked")
        case .saved: return loc.t("profile.empty.saved")
        }
    }

    @ViewBuilder
    private var grid: some View {
        let items: [Video] = gridVideos
        if !isMe && store.isBlocked(userID) {
            VStack(spacing: 12) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.textTertiary)
                Text(loc.t("safety.blockedProfile"))
                    .font(.system(size: 15, weight: .semibold))
                    .multilineTextAlignment(.center)
                Button(loc.t("safety.unblock")) {
                    Task { _ = await store.setBlocked(userID, false) }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.brand)
            }
            .padding(.top, 56)
            .padding(.horizontal, 32)
        } else if items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: tab == .videos ? "video.badge.plus" : icon(for: tab))
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.textTertiary)
                Text(emptyText)
                    .font(.system(size: 15, weight: .semibold))
                    .multilineTextAlignment(.center)
                if isMe && tab == .videos {
                    Text(loc.t("profile.empty.myVideosBody"))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 56)
            .padding(.horizontal, 32)
        } else {
            VideoGrid(videos: items, showPins: tab == .videos) { video in
                feedLaunch = FeedLaunch(videos: items, startID: video.id)
            }
            .padding(.top, 2)
        }
    }
}

struct ProfileHeader: View {
    let userID: String
    var onLikes: () -> Void = {}

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 10) {
            AvatarView(user: store.user(userID), size: 96)
            if userID != store.myID, let nickname = store.nickname(userID) {
                Text(nickname)
                    .font(.system(size: 19, weight: .bold))
                    .lineLimit(1)
            }
            HStack(spacing: 4) {
                Text("@" + (store.user(userID)?.username ?? ""))
                    .font(.system(size: 17, weight: .semibold))
                if store.user(userID)?.isVerified == true {
                    VerifiedBadge(size: 16)
                }
            }
            HStack(spacing: 0) {
                NavigationLink(value: FeedRoute.follows(userID: userID, kind: .following)) {
                    stat(value: store.followingCount(userID), label: loc.t("profile.following"))
                }
                .buttonStyle(.plain)
                divider
                NavigationLink(value: FeedRoute.follows(userID: userID, kind: .followers)) {
                    stat(value: store.followerCount(userID), label: loc.t("profile.followers"))
                }
                .buttonStyle(.plain)
                divider
                Button(action: onLikes) {
                    stat(value: store.totalLikes(userID), label: loc.t("profile.likes"))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.divider)
            .frame(width: 0.5, height: 14)
    }

    private func stat(value: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text(CountFormatter.compact(value))
                .font(.system(size: 17, weight: .bold))
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(minWidth: 90)
    }
}

struct SecondaryButtonLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.surfaceRaised)
            )
    }
}

/// ตารางคลิป 3 คอลัมน์
struct VideoGrid: View {
    let videos: [Video]
    /// แสดงป้าย "ปักหมุด" (เฉพาะแท็บคลิปในโปรไฟล์)
    var showPins: Bool = false
    let onSelect: (Video) -> Void

    private var columns: [GridItem] {
        // iPhone ได้ 3 คอลัมน์ iPad ได้มากขึ้นตามความกว้างจอ
        [GridItem(.adaptive(minimum: 110, maximum: 200), spacing: 2)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(videos) { video in
                Button {
                    onSelect(video)
                } label: {
                    VideoGridCell(video: video, showPin: showPins && video.pinnedAt != nil)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct VideoGridCell: View {
    let video: Video
    var showPin: Bool = false

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        FillImage(name: video.thumbnailName)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                if showPin {
                    Text(loc.t("pin.badge"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.brand))
                        .padding(6)
                }
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 3) {
                    Image(systemName: "play")
                        .font(.system(size: 11, weight: .bold))
                    Text(CountFormatter.compact(video.viewCount))
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.6), radius: 2)
                .padding(6)
            }
    }
}

/// การ์ด "ยอดถูกใจทั้งหมด" เมื่อแตะตัวเลขถูกใจในโปรไฟล์ (ภาพประกอบของ Flicko เอง)
struct TotalLikesDialog: View {
    let username: String
    let total: Int
    let onClose: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 0) {
                artwork
                    .padding(.top, 28)
                Text(loc.t("likes.title"))
                    .font(.system(size: 22, weight: .heavy))
                    .padding(.top, 18)
                Text(loc.format("likes.body", username, total.formatted()))
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 22)
                Rectangle()
                    .fill(Theme.divider)
                    .frame(height: 0.5)
                Button(action: onClose) {
                    Text(loc.t("common.ok"))
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surfaceRaised))
            .padding(.horizontal, 32)
        }
    }

    /// หัวใจไล่สีแบรนด์ในวงกลม มีประกายรอบ ๆ
    private var artwork: some View {
        ZStack {
            Circle()
                .fill(Theme.brand.opacity(0.18))
                .frame(width: 128, height: 128)
            Circle()
                .fill(Theme.brandSecondary.opacity(0.18))
                .frame(width: 96, height: 96)
            Image(systemName: "heart.fill")
                .font(.system(size: 58, weight: .bold))
                .foregroundStyle(Theme.brandGradient)
                .shadow(color: Theme.brand.opacity(0.5), radius: 12, x: 0, y: 6)
            Image(systemName: "sparkle")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.brandSecondary)
                .offset(x: 58, y: -44)
            Image(systemName: "sparkle")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.brandPink)
                .offset(x: -60, y: -30)
            Image(systemName: "sparkle")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.8))
                .offset(x: -44, y: 50)
        }
        .frame(height: 140)
    }
}
