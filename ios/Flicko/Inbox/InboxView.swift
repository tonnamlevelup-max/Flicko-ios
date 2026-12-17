import SwiftUI

enum InboxTab: Hashable {
    case activity
    case messages
}

enum InboxRoute: Hashable {
    case chat(String)
    case group(String)
}

/// แถวในรายการข้อความ: แชตส่วนตัว หรือแชตกลุ่ม
enum InboxThreadItem: Identifiable {
    case direct(Conversation)
    case group(GroupConversation)

    var id: String {
        switch self {
        case .direct(let conversation): return "dm-" + conversation.otherID
        case .group(let group): return "group-" + group.groupID
        }
    }

    var lastAt: Date {
        switch self {
        case .direct(let conversation): return conversation.lastAt
        case .group(let group): return group.lastAt
        }
    }
}

/// กล่องข้อความ: กิจกรรม (ไลก์ คอมเมนต์ ผู้ติดตามใหม่) + ข้อความส่วนตัว
struct InboxView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer

    @State private var tab: InboxTab = .activity
    @State private var path = NavigationPath()
    @State private var feedLaunch: FeedLaunch? = nil
    @State private var showNewMessage: Bool = false
    @State private var showNewGroup: Bool = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text(badgeTitle(loc.t("inbox.activity"), count: inbox.unreadNotifications)).tag(InboxTab.activity)
                    Text(badgeTitle(loc.t("inbox.messages"), count: inbox.unreadMessages)).tag(InboxTab.messages)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if tab == .activity {
                    activityList
                } else {
                    conversationList
                }
            }
            .background(Theme.background)
            .navigationTitle(loc.t("tab.inbox"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if tab == .messages {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                showNewMessage = true
                            } label: {
                                Label(loc.t("inbox.newMessage"), systemImage: "person")
                            }
                            Button {
                                showNewGroup = true
                            } label: {
                                Label(loc.t("group.new"), systemImage: "person.3")
                            }
                        } label: {
                            Image(systemName: "square.and.pencil")
                        }
                        .accessibilityLabel(Text(loc.t("inbox.newMessage")))
                    }
                }
            }
            .navigationDestination(for: InboxRoute.self) { route in
                switch route {
                case .chat(let otherID):
                    ChatView(otherID: otherID)
                case .group(let groupID):
                    GroupChatView(groupID: groupID)
                }
            }
            .navigationDestination(for: FeedRoute.self) { route in
                FeedRouteView(route: route)
            }
            .navigationDestination(for: ProfileRoute.self) { route in
                ProfileView(userID: route.userID)
            }
            .task {
                await inbox.loadNotifications()
                await inbox.loadConversations()
                await inbox.loadGroups()
                if tab == .activity {
                    await inbox.markNotificationsRead()
                }
            }
            .onChange(of: tab) { _, newTab in
                Task {
                    if newTab == .activity {
                        await inbox.loadNotifications()
                        await inbox.markNotificationsRead()
                    } else {
                        await inbox.loadConversations()
                        await inbox.loadGroups()
                    }
                }
            }
            .sheet(isPresented: $showNewMessage) {
                NewMessageSheet { userID in
                    showNewMessage = false
                    path.append(InboxRoute.chat(userID))
                }
                .flickoEnvironment(store: store, localizer: loc)
            }
            .sheet(isPresented: $showNewGroup) {
                NewGroupSheet { groupID in
                    showNewGroup = false
                    path.append(InboxRoute.group(groupID))
                }
                .flickoEnvironment(store: store, localizer: loc)
                .environmentObject(inbox)
            }
            .fullScreenCover(item: $feedLaunch) { launch in
                FeedCover(launch: launch)
                    .flickoEnvironment(store: store, localizer: loc)
            }
        }
    }

    private func badgeTitle(_ title: String, count: Int) -> String {
        count > 0 ? "\(title) (\(count))" : title
    }

    // MARK: - Activity

    @ViewBuilder
    private var activityList: some View {
        if inbox.isLoadingNotifications {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if inbox.notifications.isEmpty {
            InboxEmptyView(icon: "bell.fill", titleKey: "inbox.activityEmpty.title", bodyKey: "inbox.activityEmpty.body")
        } else {
            List {
                ForEach(inbox.notifications) { item in
                    NotificationRow(item: item, onOpenProfile: {
                        path.append(ProfileRoute(userID: item.actorID))
                    }, onOpenVideo: {
                        openVideo(item.videoID)
                    })
                    .listRowBackground(item.readAt == nil ? Theme.surfaceRaised.opacity(0.5) : Color.black)
                    .listRowSeparatorTint(Theme.divider)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable {
                await inbox.loadNotifications()
                await inbox.markNotificationsRead()
            }
        }
    }

    private func openVideo(_ videoID: String?) {
        guard let videoID = videoID else { return }
        Task {
            if let video = await store.fetchVideo(videoID) {
                feedLaunch = FeedLaunch(videos: [video], startID: video.id)
            } else {
                store.toastKey = "inbox.videoGone"
            }
        }
    }

    // MARK: - Messages

    @ViewBuilder
    private var conversationList: some View {
        if inbox.isLoadingConversations {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if inbox.conversations.isEmpty && inbox.groups.isEmpty {
            VStack(spacing: 16) {
                InboxEmptyView(icon: "paperplane.fill", titleKey: "inbox.messagesEmpty.title", bodyKey: "inbox.messagesEmpty.body")
                    .frame(maxHeight: 260)
                Button {
                    showNewMessage = true
                } label: {
                    Text(loc.t("inbox.newMessage"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.brand))
                }
                .buttonStyle(.plain)
                Spacer()
            }
        } else {
            List {
                ForEach(threadItems) { item in
                    threadRow(item)
                        .listRowBackground(Theme.background)
                        .listRowSeparatorTint(Theme.divider)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable {
                await inbox.loadConversations()
                await inbox.loadGroups()
            }
        }
    }
}

extension InboxView {
    /// แชตส่วนตัว + แชตกลุ่ม เรียงตามข้อความล่าสุด
    var threadItems: [InboxThreadItem] {
        let direct: [InboxThreadItem] = inbox.conversations.map { InboxThreadItem.direct($0) }
        let groups: [InboxThreadItem] = inbox.groups.map { InboxThreadItem.group($0) }
        return (direct + groups).sorted { $0.lastAt > $1.lastAt }
    }

    @ViewBuilder
    func threadRow(_ item: InboxThreadItem) -> some View {
        switch item {
        case .direct(let conversation):
            Button {
                path.append(InboxRoute.chat(conversation.otherID))
            } label: {
                ConversationRow(conversation: conversation, myID: store.myID)
            }
            .buttonStyle(.plain)
        case .group(let group):
            Button {
                path.append(InboxRoute.group(group.groupID))
            } label: {
                GroupConversationRow(group: group, myID: store.myID)
            }
            .buttonStyle(.plain)
        }
    }
}

struct InboxEmptyView: View {
    let icon: String
    let titleKey: String
    let bodyKey: String

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 42))
                .foregroundStyle(Theme.brandGradient)
            Text(loc.t(titleKey))
                .font(.system(size: 17, weight: .bold))
                .multilineTextAlignment(.center)
            Text(loc.t(bodyKey))
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// หนึ่งรายการแจ้งเตือน
struct NotificationRow: View {
    let item: AppNotification
    let onOpenProfile: () -> Void
    let onOpenVideo: () -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpenProfile) {
                AvatarView(user: item.actorStub, size: 44)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                (Text(item.actorUsername).fontWeight(.semibold) + Text(verbatim: " ") + Text(actionText))
                    .font(.system(size: 14))
                    .lineLimit(3)
                Text(loc.relativeTime(item.createdAt))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                if item.videoID != nil {
                    onOpenVideo()
                } else {
                    onOpenProfile()
                }
            }

            trailing
        }
        .padding(.vertical, 4)
    }

    private var actionText: String {
        switch item.type {
        case "like":
            return loc.t("inbox.liked")
        case "comment":
            return loc.format("inbox.commented", item.commentText ?? "")
        case "reply":
            return loc.format("inbox.replied", item.commentText ?? "")
        case "follow":
            return loc.t("inbox.followed")
        default:
            return ""
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if item.type == "follow" {
            let following: Bool = store.isFollowing(item.actorID) || (store.user(item.actorID) == nil && item.followingActor)
            if !following {
                Button {
                    if store.user(item.actorID) == nil {
                        store.rememberUser(item.actorStub)
                    }
                    store.toggleFollow(item.actorID)
                } label: {
                    Text(loc.t("inbox.followBack"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.brand))
                }
                .buttonStyle(.plain)
            }
        } else if let thumb = item.videoThumbnailURL {
            Button(action: onOpenVideo) {
                FillImage(name: thumb)
                    .frame(width: 42, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}

struct ConversationRow: View {
    let conversation: Conversation
    let myID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: conversation.otherStub, size: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.displayName(conversation.otherStub))
                    .font(.system(size: 15, weight: conversation.unreadCount > 0 ? .bold : .semibold))
                Text(preview)
                    .font(.system(size: 14, weight: conversation.unreadCount > 0 ? .semibold : .regular))
                    .foregroundStyle(conversation.unreadCount > 0 ? Color.white : Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(loc.relativeTime(conversation.lastAt))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                if conversation.unreadCount > 0 {
                    Text("\(conversation.unreadCount)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(Theme.brand))
                }
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var preview: String {
        conversation.lastSenderID == myID ? loc.format("inbox.youSaid", conversation.lastBody) : conversation.lastBody
    }
}

// MARK: - Chat

struct ChatView: View {
    let otherID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer

    @State private var draft: String = ""
    @State private var failed: Bool = false
    @State private var sharedLaunch: FeedLaunch?
    @State private var showProfile: Bool = false
    @FocusState private var inputFocused: Bool

    private var other: UserProfile? {
        store.user(otherID) ?? inbox.conversation(with: otherID)?.otherStub
    }

    private var messages: [ChatMessage] {
        inbox.threads[otherID] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if messages.isEmpty {
                            VStack(spacing: 10) {
                                AvatarView(user: other, size: 72)
                                Text(other.map { store.displayName($0) } ?? "")
                                    .font(.system(size: 17, weight: .bold))
                                Text("@" + (other?.username ?? ""))
                                    .font(.system(size: 14))
                                    .foregroundStyle(Theme.textSecondary)
                                Text(loc.t("chat.start"))
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.textTertiary)
                                    .padding(.top, 6)
                            }
                            .padding(.top, 40)
                        }
                        ForEach(messages) { message in
                            ChatBubble(
                                message: message,
                                isMine: message.senderID == store.myID,
                                onReact: { reaction in
                                    Task { await inbox.react(to: message, otherID: otherID, reaction: reaction) }
                                },
                                onOpenVideo: { video in
                                    sharedLaunch = FeedLaunch(videos: [video], startID: video.id)
                                }
                            )
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .fullScreenCover(item: $sharedLaunch) { launch in
                    FeedCover(launch: launch)
                        .flickoEnvironment(store: store, localizer: loc)
                }
                .onChange(of: messages.count) { _, _ in
                    scrollToBottom(proxy)
                }
                .onAppear {
                    scrollToBottom(proxy)
                }
            }
            if store.isBlocked(otherID) {
                Text(loc.t("chat.blocked"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(14)
            } else {
                inputBar
            }
        }
        .background(Theme.background)
        .navigationTitle(other.map { store.displayName($0) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showProfile = true
                } label: {
                    AvatarView(user: other, size: 28)
                }
                .accessibilityLabel(Text(loc.t("tab.profile")))
            }
        }
        .navigationDestination(isPresented: $showProfile) {
            ProfileView(userID: otherID)
        }
        .task {
            inbox.openThreadID = otherID
            if store.user(otherID) == nil, let stub = inbox.conversation(with: otherID)?.otherStub {
                store.rememberUser(stub)
            }
            await inbox.loadThread(with: otherID)
        }
        .onDisappear {
            if inbox.openThreadID == otherID {
                inbox.openThreadID = nil
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = messages.last else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var inputBar: some View {
        VStack(spacing: 4) {
            if failed {
                Text(loc.t("chat.failed"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.brand)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(loc.t("chat.placeholder"), text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.system(size: 15))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surfaceRaised))
                    .focused($inputFocused)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(canSend ? Theme.brand : Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel(Text(loc.t("comments.send")))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.surface)
    }

    private func send() {
        let text: String = draft
        draft = ""
        failed = false
        Task {
            let ok: Bool = await inbox.send(to: otherID, body: text)
            if !ok {
                failed = true
                if draft.isEmpty {
                    draft = text
                }
            }
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    let isMine: Bool
    /// ผู้รับกดอีโมจิให้ข้อความ (nil = เอาออก)
    var onReact: ((String?) -> Void)? = nil
    /// เปิดคลิปที่แชร์มา
    var onOpenVideo: ((Video) -> Void)? = nil

    var body: some View {
        HStack {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: -6) {
                if let videoID = message.videoID {
                    SharedVideoCard(videoID: videoID) { video in
                        onOpenVideo?(video)
                    }
                    .padding(.bottom, message.body == "🎬" ? 0 : 10)
                }
                if message.videoID == nil || message.body != "🎬" {
                    bubble
                }
                if let reaction = message.reaction {
                    Text(reaction)
                        .font(.system(size: 14))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.surface))
                        .overlay(Capsule().stroke(Theme.divider, lineWidth: 1))
                        .padding(.horizontal, 8)
                }
            }
            if !isMine { Spacer(minLength: 48) }
        }
    }

    private var isSticker: Bool {
        EmojiSticker.isSticker(message.body)
    }

    @ViewBuilder
    private var bubble: some View {
        let base = Text(message.body)
            .font(.system(size: isSticker ? 44 : 15))
            .foregroundStyle(Color.white)
            .padding(.horizontal, isSticker ? 4 : 13)
            .padding(.vertical, isSticker ? 2 : 9)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(bubbleFill)
            )
            .opacity(message.isPending ? 0.6 : 1)
        if let onReact = onReact, !isMine, !message.isPending {
            base
                .onTapGesture(count: 2) {
                    onReact(message.reaction == "❤️" ? nil : "❤️")
                }
                .contextMenu {
                    ForEach(EmojiSticker.reactions, id: \.self) { emoji in
                        Button(emoji) { onReact(emoji) }
                    }
                    if message.reaction != nil {
                        Button(role: .destructive) {
                            onReact(nil)
                        } label: {
                            Label("—", systemImage: "xmark")
                        }
                    }
                }
        } else {
            base
        }
    }

    private var bubbleFill: AnyShapeStyle {
        if isSticker { return AnyShapeStyle(Color.clear) }
        return isMine ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.surfaceRaised)
    }
}

// MARK: - New message

struct NewMessageSheet: View {
    let onPick: (String) -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var results: [UserProfile] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(listedUsers) { user in
                    Button {
                        store.rememberUser(user)
                        onPick(user.id)
                    } label: {
                        HStack(spacing: 12) {
                            AvatarView(user: user, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.shownName)
                                    .font(.system(size: 15, weight: .semibold))
                                Text("@" + user.username)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(loc.t("inbox.searchPeople")))
            .navigationTitle(loc.t("inbox.newMessage"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.cancel")) { dismiss() }
                }
            }
            .task(id: query) {
                let text: String = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else {
                    results = []
                    return
                }
                try? await Task.sleep(nanoseconds: 300_000_000)
                if Task.isCancelled { return }
                let found: AppStore.SearchResults = await store.search(text)
                if Task.isCancelled { return }
                results = found.users
            }
        }
    }

    private var listedUsers: [UserProfile] {
        let base: [UserProfile] = query.trimmingCharacters(in: .whitespaces).isEmpty ? store.suggestedCreators : results
        return base.filter { $0.id != store.myID && !store.isBlocked($0.id) }
    }
}
