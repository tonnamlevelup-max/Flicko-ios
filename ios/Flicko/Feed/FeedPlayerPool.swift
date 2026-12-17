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

        let staleIDs: [String] = players.keys.filter { !keepIDs.contains($0) }
        for id in staleIDs {
            removePlayer(id)
        }
        for video in window where players[video.id] == nil {
            makePlayer(for: video)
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

    private func makePlayer(for video: Video) {
        guard let url = video.playableURL else { return }
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 5
        let player = AVQueuePlayer()
        player.automaticallyWaitsToMinimizeStalling = true
        // AVPlayerLooper เริ่มโหลดไอเท็มทันที = preload คลิปถัดไป
        let looper = AVPlayerLooper(player: player, templateItem: item)
        players[video.id] = player
        loopers[video.id] = looper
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
