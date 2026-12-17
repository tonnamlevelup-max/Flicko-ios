import AVFoundation
import SwiftUI
import UIKit

/// จัดการ AVPlayer ของฟีด: สร้างไว้เฉพาะคลิปรอบๆ คลิปปัจจุบัน
/// - ก่อนหน้า 1 คลิป + ปัจจุบัน + ถัดไป 2 คลิป (โหลดล่วงหน้า)
/// - คลิปปัจจุบันเล่นและวนซ้ำด้วย AVPlayerLooper คลิปอื่นหยุดไว้
@MainActor
final class FeedPlayerPool: ObservableObject {
    @Published private(set) var players: [String: AVQueuePlayer] = [:]
    @Published private(set) var isUserPaused: Bool = false

    private var loopers: [String: AVPlayerLooper] = [:]
    private var currentID: String?
    private var isActive: Bool = false
    /// คลิปในหน้าต่างปัจจุบัน (ใช้ตอนดาวน์โหลดล่วงหน้าเสร็จ)
    private var windowVideos: [String: Video] = [:]
    private var prefetching: Set<String> = []

    private let keepBehind: Int = 1
    private let preloadAhead: Int = 2

    func update(videos: [Video], currentID newID: String?, isActive active: Bool) {
        isActive = active
        guard let newID = newID,
              let index = videos.firstIndex(where: { $0.id == newID }) else {
            pauseAll()
            return
        }

        let lower: Int = max(0, index - keepBehind)
        let upper: Int = min(videos.count - 1, index + preloadAhead)
        let window: [Video] = Array(videos[lower...upper])
        let keepIDs: Set<String> = Set(window.map { $0.id })
        windowVideos = Dictionary(window.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let staleIDs: [String] = players.keys.filter { !keepIDs.contains($0) }
        for id in staleIDs {
            removePlayer(id)
        }
        for video in window where players[video.id] == nil {
            prepare(video, isCurrent: video.id == newID)
        }

        if currentID != newID {
            isUserPaused = false
            players[newID]?.seek(to: CMTime.zero)
            currentID = newID
        }
        applyPlayback()
    }

    func togglePause() {
        isUserPaused.toggle()
        applyPlayback()
    }

    func pauseAll() {
        for player in players.values {
            player.pause()
        }
    }

    func releaseAll() {
        let ids: [String] = Array(players.keys)
        for id in ids {
            removePlayer(id)
        }
        currentID = nil
        windowVideos = [:]
    }

    /// คลิปที่อยู่ในแคชแล้ว → สร้าง player จากไฟล์ในเครื่องทันที
    /// คลิปปัจจุบันที่ยังไม่มีในแคช → เล่นสตรีมเลย (ไม่ให้ผู้ใช้รอ)
    /// คลิปถัดไปที่ยังไม่มีในแคช → ดาวน์โหลดเก็บก่อน เสร็จแล้วค่อยสร้าง player จากไฟล์
    private func prepare(_ video: Video, isCurrent: Bool) {
        guard let remote = video.playableURL else { return }
        if let local = VideoCache.cachedFile(for: remote) {
            makePlayer(id: video.id, url: local)
            return
        }
        if isCurrent {
            makePlayer(id: video.id, url: remote)
            return
        }
        guard !prefetching.contains(video.id) else { return }
        prefetching.insert(video.id)
        let id: String = video.id
        Task { [weak self] in
            let local: URL? = await VideoCache.shared.prefetch(remote)
            self?.prefetchFinished(id: id, local: local, remote: remote)
        }
    }

    private func prefetchFinished(id: String, local: URL?, remote: URL) {
        prefetching.remove(id)
        guard windowVideos[id] != nil, players[id] == nil else { return }
        makePlayer(id: id, url: local ?? remote)
        applyPlayback()
    }

    private func applyPlayback() {
        for (id, player) in players {
            let shouldPlay: Bool = id == currentID && isActive && !isUserPaused
            if shouldPlay {
                player.play()
            } else {
                player.pause()
            }
        }
    }

    private func makePlayer(id: String, url: URL) {
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 5
        let player = AVQueuePlayer()
        player.automaticallyWaitsToMinimizeStalling = true
        // AVPlayerLooper เริ่มโหลดไอเท็มทันที = preload คลิปถัดไป
        let looper = AVPlayerLooper(player: player, templateItem: item)
        players[id] = player
        loopers[id] = looper
    }

    private func removePlayer(_ id: String) {
        players[id]?.pause()
        loopers[id]?.disableLooping()
        players[id]?.removeAllItems()
        loopers[id] = nil
        players[id] = nil
    }
}

/// แสดงวิดีโอด้วย AVPlayerLayer (ไม่มีปุ่มควบคุมของระบบ)
struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer?

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        // layerClass กำหนดเป็น AVPlayerLayer ไว้แล้ว จึงแปลงได้เสมอ
        layer as! AVPlayerLayer
    }
}
