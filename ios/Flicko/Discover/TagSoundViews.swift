import SwiftUI

/// หน้าที่เปิดได้จากแคปชัน/ชื่อเพลงในฟีด และจากหน้าค้นหา
enum FeedRoute: Hashable, Identifiable {
    case tag(String)
    case sound(id: String, title: String, artist: String, hue: Double)
    case follows(userID: String, kind: FollowListKind)

    var id: String {
        switch self {
        case .tag(let tag):
            return "tag:" + tag
        case .sound(let soundID, _, _, _):
            return "sound:" + soundID
        case .follows(let userID, let kind):
            return "follows:" + userID + "|" + kind.rawValue
        }
    }

    static func soundRoute(for video: Video) -> FeedRoute {
        .sound(id: video.soundKey, title: video.soundTitle, artist: video.soundArtist, hue: video.soundHue)
    }
}

private struct FeedRouteOpenerKey: EnvironmentKey {
    static let defaultValue: ((FeedRoute) -> Void)? = nil
}

extension EnvironmentValues {
    /// ตัวเปิดหน้าแฮชแท็ก/เพลง ของ NavigationStack ที่ใกล้ที่สุด
    var openFeedRoute: ((FeedRoute) -> Void)? {
        get { self[FeedRouteOpenerKey.self] }
        set { self[FeedRouteOpenerKey.self] = newValue }
    }
}

struct FeedRouteView: View {
    let route: FeedRoute

    var body: some View {
        switch route {
        case .tag(let tag):
            TagView(tag: tag)
        case .sound(let soundID, let title, let artist, let hue):
            SoundView(soundID: soundID, title: title, artist: artist, hue: hue)
        case .follows(let userID, let kind):
            FollowListView(userID: userID, kind: kind)
        }
    }
}

/// หน้ารวมคลิปของ #แฮชแท็ก
struct TagView: View {
    let tag: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var videos: [Video] = []
    @State private var isLoading: Bool = true
    @State private var feedLaunch: FeedLaunch?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                content
            }
        }
        .background(Theme.background)
        .navigationTitle("#" + tag)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: tag) {
            isLoading = videos.isEmpty
            videos = await store.videos(withTag: tag)
            isLoading = false
        }
        .fullScreenCover(item: $feedLaunch) { launch in
            FeedCover(launch: launch)
                .flickoEnvironment(store: store, localizer: loc)
        }
    }

    private var totalViews: Int {
        videos.reduce(0) { sum, video in sum + video.viewCount }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: "number")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 96, height: 96)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.brandGradient))
            VStack(alignment: .leading, spacing: 6) {
                Text("#" + tag)
                    .font(.system(size: 22, weight: .bold))
                    .lineLimit(2)
                Text(loc.format("discover.videoCount", String(videos.count)))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                Text(loc.format("tag.views", CountFormatter.compact(totalViews)))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
        .padding(16)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView()
                .padding(.top, 40)
        } else if videos.isEmpty {
            Text(loc.t("tag.empty"))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 40)
        } else {
            VideoGrid(videos: videos) { video in
                feedLaunch = FeedLaunch(videos: videos, startID: video.id)
            }
        }
    }
}

/// หน้ารวมคลิปที่ใช้เพลง/เสียงเดียวกัน
struct SoundView: View {
    let soundID: String
    let title: String
    let artist: String
    let hue: Double

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var videos: [Video] = []
    @State private var isLoading: Bool = true
    @State private var feedLaunch: FeedLaunch?
    @State private var useSound: SoundChoice?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                content
            }
        }
        .background(Theme.background)
        .navigationTitle(loc.t("sound.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: soundID) {
            isLoading = videos.isEmpty
            videos = await store.videos(withSoundID: soundID)
            isLoading = false
        }
        .fullScreenCover(item: $feedLaunch) { launch in
            FeedCover(launch: launch)
                .flickoEnvironment(store: store, localizer: loc)
        }
        .fullScreenCover(item: $useSound) { choice in
            CreateView(sound: choice)
                .flickoEnvironment(store: store, localizer: loc)
        }
    }

    private var discColor: Color {
        Color(hue: hue, saturation: 0.75, brightness: 0.85)
    }

    private var header: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(discColor)
                Image(systemName: "music.note")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .lineLimit(2)
                if !artist.isEmpty {
                    Text(artist)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(loc.format("discover.videoCount", String(videos.count)))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                if let source = soundSourceURL {
                    Button {
                        useSound = SoundChoice(title: title, artist: artist, hue: hue, sourceURL: source, soundID: soundID)
                    } label: {
                        Label(loc.t("sound.use"), systemImage: "video.badge.plus")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.brand))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            Spacer()
        }
        .padding(16)
    }

    /// คลิปที่เก่าที่สุดของเสียงนี้ = ต้นฉบับ (ใช้เป็นแหล่งเสียง)
    /// คลิปต้นฉบับของเสียงนี้ (ไม่มีแล้ว = คลิปที่เก่าที่สุดที่ใช้เสียงนี้)
    private var soundSourceURL: URL? {
        // เพลงจากคลังของ Flicko: ใช้ไฟล์ในแอป (เสียงเต็ม ไม่ต้องโหลด)
        if let track = MusicLibrary.track(id: soundID), let url = track.url {
            return url
        }
        let playable: [Video] = videos.filter { $0.videoURL.hasPrefix("http") }
        let original: Video? = playable.first { $0.id == soundID }
            ?? playable.sorted { $0.createdAt < $1.createdAt }.first
        guard let source = original else { return nil }
        return URL(string: source.videoURL)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView()
                .padding(.top, 40)
        } else if videos.isEmpty {
            Text(loc.t("tag.empty"))
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 40)
        } else {
            VideoGrid(videos: videos) { video in
                feedLaunch = FeedLaunch(videos: videos, startID: video.id)
            }
        }
    }
}

extension View {
    /// ลงทะเบียนหน้าแฮชแท็ก/เพลงให้ NavigationStack นี้
    func feedRouteDestinations() -> some View {
        navigationDestination(for: FeedRoute.self) { route in
            FeedRouteView(route: route)
        }
    }
}
