import SwiftUI
import AVFoundation
import UIKit

/// หนึ่งคลิปในฟีด: วิดีโอ + แตะหยุด + แตะสองครั้งกดหัวใจ + ปุ่มด้านขวา + ข้อมูลด้านล่าง
struct VideoCell: View {
    let video: Video
    let player: AVPlayer?
    let isCurrent: Bool
    let isPaused: Bool
    let isPlaying: Bool
    let bottomInset: CGFloat
    let onTogglePause: () -> Void
    let onOpenProfile: ((String) -> Void)?

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var bursts: [HeartBurst] = []
    @State private var showComments: Bool = false
    @State private var showOptions: Bool = false
    @State private var remix: RemixChoice?

    var body: some View {
        GeometryReader { geo in
            content
                .frame(width: VideoCell.columnWidth(for: geo.size))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.black)
        .clipped()
        .sheet(isPresented: $showComments) {
            CommentsSheet(videoID: video.id)
                .presentationDetents([.fraction(0.68), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.surface)
                .presentationCornerRadius(18)
                .flickoEnvironment(store: store, localizer: loc)
        }
        .sheet(isPresented: $showOptions) {
            VideoOptionsSheet(video: video, onRemix: startRemix)
                .presentationDetents([.height(canRemix ? 420 : 300)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.surface)
                .flickoEnvironment(store: store, localizer: loc)
        }
        .fullScreenCover(item: $remix) { choice in
            CreateView(remix: choice)
                .flickoEnvironment(store: store, localizer: loc)
        }
    }

    private var canRemix: Bool {
        video.videoURL.hasPrefix("http")
    }

    /// ปิดเมนูก่อน แล้วค่อยเปิดหน้าอัด Duet / Stitch
    private func startRemix(_ kind: RemixChoice.Kind) {
        guard let url = URL(string: video.videoURL) else { return }
        let username: String = store.user(video.authorID)?.username ?? video.authorUsername
        let choice = RemixChoice(
            kind: kind,
            sourceURL: url,
            username: username,
            soundTitle: video.soundTitle,
            soundArtist: video.soundArtist,
            soundHue: video.soundHue,
            soundID: video.soundKey
        )
        showOptions = false
        Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            remix = choice
        }
    }

    /// จอกว้าง (iPad / แนวนอน): แสดงคลิปเป็นคอลัมน์แนวตั้งตรงกลาง ไม่ครอปจนเหลือแต่กลางภาพ
    static func columnWidth(for size: CGSize) -> CGFloat {
        let portraitWidth: CGFloat = size.height * 9.0 / 16.0 + 96.0
        return min(size.width, portraitWidth)
    }

    private var content: some View {
        ZStack {
            VideoSurface(thumbnailName: video.thumbnailName, player: player)
            tapLayer
            ShadeOverlay()
            if isPaused {
                PausedIndicator()
            }
            HeartBurstLayer(bursts: bursts)
            overlayControls
        }
        .clipped()
    }

    private var tapLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { location in
                handleDoubleTap(at: location)
            }
            .onTapGesture(count: 1) {
                onTogglePause()
            }
    }

    private var overlayControls: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VideoInfoView(video: video, isPlaying: isPlaying, onOpenProfile: onOpenProfile)
            ActionColumn(
                video: video,
                isPlaying: isPlaying,
                onComment: { showComments = true },
                onMore: { showOptions = true },
                onOpenProfile: onOpenProfile
            )
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.bottom, 14 + bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func handleDoubleTap(at location: CGPoint) {
        let angle: Double = Double.random(in: -18.0...18.0)
        let burst = HeartBurst(location: location, angle: angle)
        bursts.append(burst)
        if !store.isLiked(video.id) {
            store.setLiked(video.id, true)
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let burstID: UUID = burst.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            bursts.removeAll { $0.id == burstID }
        }
    }
}

/// ภาพปก + วิดีโอซ้อนกัน (ภาพปกโชว์ระหว่างรอเฟรมแรก)
struct VideoSurface: View {
    let thumbnailName: String?
    let player: AVPlayer?

    var body: some View {
        ZStack {
            FillImage(name: thumbnailName)
            PlayerLayerView(player: player)
        }
        .allowsHitTesting(false)
    }
}

/// ไล่เงาบนและล่างให้ตัวหนังสืออ่านง่าย
struct ShadeOverlay: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.black.opacity(0.35), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 140)
            Spacer(minLength: 0)
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 300)
        }
        .allowsHitTesting(false)
    }
}

struct PausedIndicator: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 64, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.75))
            .shadow(color: Color.black.opacity(0.35), radius: 8)
            .transition(.scale(scale: 1.3).combined(with: .opacity))
            .allowsHitTesting(false)
    }
}
