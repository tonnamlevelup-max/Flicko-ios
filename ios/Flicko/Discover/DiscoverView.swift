import SwiftUI

/// ค้นหา: ผู้ใช้ แฮชแท็ก คลิปยอดนิยม (ค้นจาก Supabase)
struct DiscoverView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    @State private var query: String = ""
    @State private var feedLaunch: FeedLaunch? = nil
    @State private var results = AppStore.SearchResults()
    @State private var isSearching: Bool = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                ScrollView {
                    if trimmedQuery.isEmpty {
                        browseContent
                    } else {
                        resultsContent
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshable {
                    await store.refreshAll()
                }
            }
            .task(id: trimmedQuery) {
                await runSearch()
            }
            .background(Color.black)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProfileRoute.self) { route in
                ProfileView(userID: route.userID)
            }
            .fullScreenCover(item: $feedLaunch) { launch in
                FeedCover(launch: launch)
                    .flickoEnvironment(store: store, localizer: loc)
            }
        }
    }

    /// รอให้พิมพ์หยุด 0.35 วิ แล้วค่อยค้น (task เดิมถูกยกเลิกเมื่อพิมพ์ต่อ)
    private func runSearch() async {
        let current: String = trimmedQuery
        guard !current.isEmpty else {
            results = AppStore.SearchResults()
            isSearching = false
            return
        }
        isSearching = true
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        let found: AppStore.SearchResults = await store.search(current)
        if Task.isCancelled { return }
        results = found
        isSearching = false
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Search bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.textTertiary)
                TextField(loc.t("discover.searchPlaceholder"), text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searchFocused)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surfaceRaised))

            if searchFocused || !query.isEmpty {
                Button(loc.t("common.cancel")) {
                    query = ""
                    searchFocused = false
                }
                .foregroundStyle(Color.white)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .animation(.easeInOut(duration: 0.2), value: searchFocused)
    }

    // MARK: - Browse (no query)

    private var browseContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            sectionTitle(loc.t("discover.trending"))
            hashtagChips(Array(store.hashtagStats().prefix(12)))

            sectionTitle(loc.t("discover.creators"))
            VStack(spacing: 0) {
                ForEach(store.suggestedCreators) { user in
                    UserResultRow(user: user)
                }
            }

            sectionTitle(loc.t("discover.popular"))
            VideoGrid(videos: store.popularVideos) { video in
                feedLaunch = FeedLaunch(videos: store.popularVideos, startID: video.id)
            }
        }
        .padding(.vertical, 8)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .bold))
            .padding(.horizontal, 14)
    }

    private func hashtagChips(_ tags: [HashtagStat]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags) { tag in
                    Button {
                        query = "#" + tag.tag
                    } label: {
                        HStack(spacing: 4) {
                            Text("#")
                                .foregroundStyle(Theme.brand)
                                .fontWeight(.bold)
                            Text(tag.tag)
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.surfaceRaised))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Results

    @ViewBuilder
    private var resultsContent: some View {
        let users: [UserProfile] = results.users
        let tags: [HashtagStat] = results.hashtags
        let videos: [Video] = results.videos

        if isSearching && results.isEmpty {
            ProgressView()
                .padding(.top, 60)
                .frame(maxWidth: .infinity)
        } else if users.isEmpty && tags.isEmpty && videos.isEmpty {
            Text(loc.format("discover.noResults", trimmedQuery))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 60)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                if !users.isEmpty {
                    sectionTitle(loc.t("discover.users"))
                    VStack(spacing: 0) {
                        ForEach(users) { user in
                            UserResultRow(user: user)
                        }
                    }
                }
                if !tags.isEmpty {
                    sectionTitle(loc.t("discover.hashtags"))
                    VStack(spacing: 0) {
                        ForEach(tags) { tag in
                            hashtagRow(tag)
                        }
                    }
                }
                if !videos.isEmpty {
                    sectionTitle(loc.t("discover.videos"))
                    VideoGrid(videos: videos) { video in
                        feedLaunch = FeedLaunch(videos: videos, startID: video.id)
                    }
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func hashtagRow(_ tag: HashtagStat) -> some View {
        Button {
            query = "#" + tag.tag
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "number")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.surfaceRaised))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tag.tag)
                        .font(.system(size: 15, weight: .semibold))
                    Text(loc.format("discover.videoCount", String(tag.videoCount)))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct UserResultRow: View {
    let user: UserProfile

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: ProfileRoute(userID: user.id)) {
                HStack(spacing: 12) {
                    AvatarView(user: user, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(user.username)
                                .font(.system(size: 15, weight: .semibold))
                            if user.isVerified {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.brandSecondary)
                            }
                        }
                        Text(user.displayName + " · " + loc.format("discover.followerCount", CountFormatter.compact(store.followerCount(user.id))))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            followButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var followButton: some View {
        let following: Bool = store.isFollowing(user.id)
        return Button {
            store.toggleFollow(user.id)
        } label: {
            Text(following ? loc.t("profile.followingState") : loc.t("profile.follow"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(following ? Theme.surfaceRaised : Theme.brand)
                )
        }
        .buttonStyle(.plain)
    }
}
