import SwiftUI

enum FeedKind: Hashable {
    case following
    case forYou
}

/// แท็บ Home: สลับ Following / For You ด้านบน
struct HomeView: View {
    let isActive: Bool
    let onSearch: () -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var feed: FeedKind = .forYou
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                feedContent
                    .environment(\.openFeedRoute, { route in path.append(route) })
                FeedTopBar(selection: $feed, onSearch: onSearch)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProfileRoute.self) { route in
                ProfileView(userID: route.userID)
            }
            .feedRouteDestinations()
        }
    }

    private var feedIsActive: Bool {
        isActive && path.isEmpty
    }

    @ViewBuilder
    private var feedContent: some View {
        switch feed {
        case .forYou:
            if store.forYouVideos.isEmpty {
                FeedStatusView(
                    isLoading: store.isLoadingFeed,
                    errorKey: store.feedErrorKey,
                    onRetry: { Task { await store.refreshFeeds() } }
                )
            } else {
                FeedView(videos: store.forYouVideos, isActive: feedIsActive, onOpenProfile: openProfile)
                    .ignoresSafeArea(.container, edges: .top)
            }
        case .following:
            if store.followingVideos.isEmpty {
                FollowingEmptyView(onGoForYou: { feed = .forYou })
            } else {
                FeedView(videos: store.followingVideos, isActive: feedIsActive, onOpenProfile: openProfile)
                    .ignoresSafeArea(.container, edges: .top)
            }
        }
    }

    private func openProfile(_ userID: String) {
        path.append(ProfileRoute(userID: userID))
    }
}

struct FeedTopBar: View {
    @Binding var selection: FeedKind
    let onSearch: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        ZStack {
            HStack(spacing: 24) {
                tabButton(.following, title: loc.t("feed.following"))
                tabButton(.forYou, title: loc.t("feed.forYou"))
            }
            HStack {
                Spacer()
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 21, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(loc.t("tab.discover")))
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .foregroundStyle(Color.white)
        .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 1)
    }

    private func tabButton(_ kind: FeedKind, title: String) -> some View {
        let selected: Bool = selection == kind
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selection = kind
            }
        } label: {
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 17, weight: selected ? .bold : .semibold))
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.6))
                Capsule()
                    .fill(selected ? Color.white : Color.clear)
                    .frame(width: 26, height: 3)
            }
        }
        .buttonStyle(.plain)
    }
}

struct FollowingEmptyView: View {
    let onGoForYou: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.brandGradient)
            Text(loc.t("feed.followingEmpty.title"))
                .font(.system(size: 18, weight: .bold))
                .multilineTextAlignment(.center)
            Text(loc.t("feed.followingEmpty.body"))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: onGoForYou) {
                Text(loc.t("feed.followingEmpty.action"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Theme.brand))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}

/// ฟีดว่าง: กำลังโหลด / โหลดไม่ได้ / ยังไม่มีคลิป
struct FeedStatusView: View {
    let isLoading: Bool
    let errorKey: String?
    let onRetry: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 14) {
            if isLoading {
                ProgressView()
                    .tint(Color.white)
            } else {
                Image(systemName: errorKey == nil ? "play.rectangle.on.rectangle" : "wifi.exclamationmark")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.brandGradient)
                Text(loc.t(errorKey ?? "feed.empty"))
                    .font(.system(size: 16, weight: .semibold))
                    .multilineTextAlignment(.center)
                Button(action: onRetry) {
                    Text(loc.t("common.retry"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.brand))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}
