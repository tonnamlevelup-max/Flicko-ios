import SwiftUI
import AVFoundation

/// ฟีดแนวตั้ง ปัดขึ้นลงทีละคลิปแบบเต็มจอ
struct FeedView: View {
    let videos: [Video]
    let isActive: Bool
    var bottomInset: CGFloat = 0
    var onOpenProfile: ((String) -> Void)? = nil

    @EnvironmentObject private var store: AppStore
    @StateObject private var pool = FeedPlayerPool()
    @State private var currentID: String?
    @State private var isVisible: Bool = false
    @State private var userHasScrolled: Bool = false
    private let startID: String?

    init(
        videos: [Video],
        isActive: Bool,
        startID: String? = nil,
        bottomInset: CGFloat = 0,
        onOpenProfile: ((String) -> Void)? = nil
    ) {
        self.videos = videos
        self.isActive = isActive
        self.startID = startID
        self.bottomInset = bottomInset
        self.onOpenProfile = onOpenProfile
        _currentID = State(initialValue: startID ?? videos.first?.id)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(videos) { video in
                        cell(for: video)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(video.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $currentID, anchor: .top)
            .scrollIndicators(.hidden)
            .background(Color.black)
            .onAppear {
                isVisible = true
                if let startID = startID {
                    proxy.scrollTo(startID, anchor: .top)
                    currentID = startID
                    // ตอนเปิดแบบเต็มจอ ขนาดจอยังเปลี่ยนระหว่างแอนิเมชัน ตัวแบ่งหน้าอาจไปค้างคลิปถัดไป
                    // จึงยืนยันตำแหน่งเริ่มต้นอีกครั้งหลังแอนิเมชันจบ
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        if currentID != startID && !userHasScrolled {
                            proxy.scrollTo(startID, anchor: .top)
                            currentID = startID
                        }
                    }
                }
                syncPlayback()
            }
            .onDisappear {
                isVisible = false
                pool.pauseAll()
            }
            .onChange(of: currentID) { _, _ in
                syncPlayback()
            }
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { _ in
                userHasScrolled = true
            })
            .onChange(of: isActive) { _, _ in
                syncPlayback()
            }
            .task(id: viewKey) {
                await countViewAfterDelay()
            }
            .onChange(of: videoIDs) { _, newIDs in
                if let id = currentID, newIDs.contains(id) {
                    syncPlayback()
                } else {
                    currentID = newIDs.first
                }
            }
        }
    }

    /// เปลี่ยนเมื่อคลิปปัจจุบัน / การเล่น / การหยุด เปลี่ยน → เริ่มจับเวลานับวิวใหม่
    private var viewKey: String {
        let playing: Bool = isActive && isVisible && !pool.isUserPaused
        return (currentID ?? "") + (playing ? "|playing" : "|stopped")
    }

    /// นับ 1 วิว เมื่อคลิปเล่นอยู่บนจอครบ 2 วินาที
    private func countViewAfterDelay() async {
        guard let id = currentID, isActive, isVisible, !pool.isUserPaused else { return }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        guard !Task.isCancelled, currentID == id else { return }
        await store.recordView(id)
    }

    private var videoIDs: [String] {
        videos.map { $0.id }
    }

    private func cell(for video: Video) -> some View {
        let isCurrent: Bool = video.id == currentID
        let isPaused: Bool = isCurrent && pool.isUserPaused
        return VideoCell(
            video: video,
            player: pool.players[video.id],
            isCurrent: isCurrent,
            isPaused: isPaused,
            isPlaying: isCurrent && !pool.isUserPaused && isActive,
            bottomInset: bottomInset,
            onTogglePause: { pool.togglePause() },
            onOpenProfile: onOpenProfile
        )
    }

    private func syncPlayback() {
        pool.update(videos: videos, currentID: currentID, isActive: isActive && isVisible)
    }
}

/// เปิดฟีดเต็มจอจากตารางคลิป (โปรไฟล์ / ค้นหา)
struct FeedLaunch: Identifiable {
    let id = UUID()
    let videos: [Video]
    let startID: String
}

struct FeedCover: View {
    let launch: FeedLaunch

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var route: FeedRoute?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.black.ignoresSafeArea()
                FeedView(
                    videos: launch.videos,
                    isActive: scenePhase == .active && route == nil,
                    startID: launch.startID,
                    bottomInset: geo.safeAreaInsets.bottom,
                    onOpenProfile: { _ in dismiss() }
                )
                .environment(\.openFeedRoute, { newRoute in route = newRoute })
                .ignoresSafeArea()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 44, height: 44)
                        .shadow(color: Color.black.opacity(0.4), radius: 3)
                }
                .padding(.leading, 8)
            }
        }
        .sheet(item: $route) { current in
            NavigationStack {
                FeedRouteView(route: current)
                    .feedRouteDestinations()
                    .navigationDestination(for: ProfileRoute.self) { route in
                        ProfileView(userID: route.userID)
                    }
            }
            .flickoEnvironment(store: store, localizer: loc)
            .preferredColorScheme(.dark)
        }
    }
}
