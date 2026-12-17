import SwiftUI

// MARK: - Row

/// แถวแชตกลุ่มในรายการข้อความ
struct GroupConversationRow: View {
    let group: GroupConversation
    let myID: String

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 12) {
            GroupAvatar(name: group.name, size: 50)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(group.name)
                        .font(.system(size: 15, weight: group.unreadCount > 0 ? .bold : .semibold))
                        .lineLimit(1)
                    Text("· \(group.memberCount)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text(preview)
                    .font(.system(size: 14, weight: group.unreadCount > 0 ? .semibold : .regular))
                    .foregroundStyle(group.unreadCount > 0 ? Color.white : Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(loc.relativeTime(group.lastAt))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                if group.unreadCount > 0 {
                    Text("\(group.unreadCount)")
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
        if group.lastBody.isEmpty {
            return loc.t("group.created")
        }
        if group.lastSenderID == myID {
            return loc.format("inbox.youSaid", group.lastBody)
        }
        return group.lastSenderUsername + ": " + group.lastBody
    }
}

/// รูปกลุ่ม: วงกลมไล่สีพร้อมตัวอักษรแรกของชื่อกลุ่ม
struct GroupAvatar: View {
    let name: String
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Theme.brandGradient)
            Image(systemName: "person.3.fill")
                .font(.system(size: size * 0.34, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text(name))
    }
}

// MARK: - Thread

struct GroupChatView: View {
    let groupID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var draft: String = ""
    @State private var failed: Bool = false
    @State private var sharedLaunch: FeedLaunch?
    @State private var showMembers: Bool = false
    @State private var confirmLeave: Bool = false

    private var messages: [GroupMessage] {
        inbox.groupThreads[groupID] ?? []
    }

    private var title: String {
        inbox.group(groupID)?.name ?? loc.t("group.title")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if messages.isEmpty {
                            emptyHeader
                        }
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                            messageRow(message, showsSender: showsSender(at: index))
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
            inputBar
        }
        .background(Theme.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showMembers = true
                    } label: {
                        Label(loc.t("group.members"), systemImage: "person.3")
                    }
                    Button(role: .destructive) {
                        confirmLeave = true
                    } label: {
                        Label(loc.t("group.leave"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(Text(loc.t("safety.options")))
            }
        }
        .confirmationDialog(loc.t("group.leaveConfirm"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button(loc.t("group.leave"), role: .destructive) {
                Task {
                    if await inbox.leaveGroup(groupID) {
                        store.toastKey = "group.left"
                        dismiss()
                    } else {
                        store.toastKey = "error.generic"
                    }
                }
            }
            Button(loc.t("common.cancel"), role: .cancel) {}
        }
        .sheet(isPresented: $showMembers) {
            GroupMembersSheet(groupID: groupID)
                .flickoEnvironment(store: store, localizer: loc)
                .environmentObject(inbox)
        }
        .task {
            inbox.openGroupID = groupID
            if inbox.group(groupID) == nil {
                await inbox.loadGroups()
            }
            await inbox.loadGroupThread(groupID)
        }
        .onDisappear {
            if inbox.openGroupID == groupID {
                inbox.openGroupID = nil
            }
        }
    }

    private var emptyHeader: some View {
        VStack(spacing: 10) {
            GroupAvatar(name: title, size: 72)
            Text(title)
                .font(.system(size: 17, weight: .bold))
            Text(loc.t("group.start"))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.top, 40)
    }

    /// แสดงชื่อคนส่งเมื่อเปลี่ยนคนพูด (ข้อความของคนอื่นเท่านั้น)
    private func showsSender(at index: Int) -> Bool {
        let message: GroupMessage = messages[index]
        guard message.senderID != store.myID else { return false }
        guard index > 0 else { return true }
        return messages[index - 1].senderID != message.senderID
    }

    @ViewBuilder
    private func messageRow(_ message: GroupMessage, showsSender: Bool) -> some View {
        let isMine: Bool = message.senderID == store.myID
        VStack(alignment: .leading, spacing: 2) {
            if showsSender {
                HStack(spacing: 6) {
                    AvatarView(user: message.senderStub, size: 18)
                    Text(store.displayName(message.senderStub))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)
            }
            ChatBubble(
                message: message.asChatMessage,
                isMine: isMine,
                onReact: nil,
                onOpenVideo: { video in
                    sharedLaunch = FeedLaunch(videos: [video], startID: video.id)
                }
            )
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
        let me: UserProfile = store.me
        Task {
            let ok: Bool = await inbox.sendGroup(groupID, body: text, me: me)
            if !ok {
                failed = true
                if draft.isEmpty {
                    draft = text
                }
            }
        }
    }
}

// MARK: - Members

struct GroupMembersSheet: View {
    let groupID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var members: [UserProfile] = []
    @State private var isLoading: Bool = true
    @State private var showAdd: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Button {
                    showAdd = true
                } label: {
                    Label(loc.t("group.addMembers"), systemImage: "person.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.brand)
                }
                .listRowBackground(Theme.surface)
                .disabled(members.count >= 31)
                ForEach(members) { user in
                    HStack(spacing: 12) {
                        AvatarView(user: user, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(store.displayName(user))
                                    .font(.system(size: 15, weight: .semibold))
                                if user.isVerified {
                                    VerifiedBadge(size: 12)
                                }
                                if user.id == store.myID {
                                    Text(loc.t("group.you"))
                                        .font(.system(size: 12))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            Text("@" + user.username)
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .overlay {
                if isLoading {
                    ProgressView()
                }
            }
            .navigationTitle(loc.format("group.membersCount", "\(members.count)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.close")) { dismiss() }
                }
            }
            .task {
                await reload()
            }
            .sheet(isPresented: $showAdd) {
                PeoplePickerSheet(
                    titleKey: "group.addMembers",
                    actionKey: "group.add",
                    excluded: Set(members.map { $0.id }),
                    limit: max(0, 31 - members.count)
                ) { picked in
                    showAdd = false
                    Task {
                        if await inbox.addGroupMembers(groupID, members: picked) {
                            store.toastKey = "group.added"
                        } else {
                            store.toastKey = "error.generic"
                        }
                        await reload()
                    }
                }
                .flickoEnvironment(store: store, localizer: loc)
            }
        }
    }

    private func reload() async {
        members = await inbox.groupMembers(groupID)
        isLoading = false
    }
}

// MARK: - New group

struct NewGroupSheet: View {
    let onCreated: (String) -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var inbox: InboxStore
    @EnvironmentObject private var loc: Localizer

    @State private var name: String = ""
    @State private var isCreating: Bool = false

    var body: some View {
        PeoplePickerSheet(
            titleKey: "group.new",
            actionKey: "group.create",
            excluded: [],
            limit: 30,
            header: AnyView(nameField),
            canSubmit: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCreating
        ) { picked in
            create(with: picked)
        }
    }

    private var nameField: some View {
        TextField(loc.t("group.namePlaceholder"), text: $name)
            .font(.system(size: 15))
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceRaised))
            .onChange(of: name) { _, newValue in
                if newValue.count > 50 {
                    name = String(newValue.prefix(50))
                }
            }
    }

    private func create(with picked: [String]) {
        isCreating = true
        Task {
            if let groupID = await inbox.createGroup(name: name, members: picked) {
                onCreated(groupID)
            } else {
                store.toastKey = "group.createFailed"
            }
            isCreating = false
        }
    }
}

/// เลือกหลายคน (ค้นหาได้ เริ่มจากคนที่คุยด้วยล่าสุด + คนแนะนำ)
struct PeoplePickerSheet: View {
    let titleKey: String
    let actionKey: String
    let excluded: Set<String>
    let limit: Int
    var header: AnyView? = nil
    var canSubmit: Bool = true
    let onDone: ([String]) -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var recent: [UserProfile] = []
    @State private var results: [UserProfile] = []
    @State private var selected: [String] = []
    @State private var known: [String: UserProfile] = [:]

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if let header = header {
                    header
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                if !selected.isEmpty {
                    selectedStrip
                }
                List {
                    ForEach(listedUsers) { user in
                        row(user)
                            .listRowBackground(Theme.surface)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .background(Theme.surface)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(loc.t("inbox.searchPeople")))
            .navigationTitle(loc.t(titleKey))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? loc.t(actionKey) : loc.t(actionKey) + " (\(selected.count))") {
                        onDone(selected)
                    }
                    .disabled(selected.isEmpty || !canSubmit)
                }
            }
            .task {
                let partners: [UserProfile] = await store.recentChatPartners()
                recent = partners
                remember(partners)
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
                remember(found.users)
            }
        }
    }

    private var listedUsers: [UserProfile] {
        let typed: Bool = !query.trimmingCharacters(in: .whitespaces).isEmpty
        var base: [UserProfile] = typed ? results : recent + store.suggestedCreators
        var seen: Set<String> = []
        base = base.filter { seen.insert($0.id).inserted }
        return base.filter { $0.id != store.myID && !store.isBlocked($0.id) && !excluded.contains($0.id) }
    }

    private var selectedStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(selected, id: \.self) { id in
                    Button {
                        selected.removeAll { $0 == id }
                    } label: {
                        HStack(spacing: 4) {
                            Text(known[id].map { store.displayName($0) } ?? "")
                                .font(.system(size: 13, weight: .semibold))
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.brand.opacity(0.35)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private func row(_ user: UserProfile) -> some View {
        let isOn: Bool = selected.contains(user.id)
        return Button {
            toggle(user)
        } label: {
            HStack(spacing: 12) {
                AvatarView(user: user, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.displayName(user))
                        .font(.system(size: 15, weight: .semibold))
                    Text("@" + user.username)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? Theme.brand : Theme.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ user: UserProfile) {
        if let index = selected.firstIndex(of: user.id) {
            selected.remove(at: index)
        } else if selected.count < limit {
            selected.append(user.id)
            known[user.id] = user
            store.rememberUser(user)
        } else {
            store.toastKey = "group.limit"
        }
    }

    private func remember(_ users: [UserProfile]) {
        for user in users {
            known[user.id] = user
        }
    }
}
