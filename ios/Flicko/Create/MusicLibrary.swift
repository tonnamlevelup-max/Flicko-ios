import SwiftUI
import AVFoundation

/// เพลงบรรเลงของ Flicko Studio (แต่งเองทั้งหมด ฝังมากับแอป ไม่ติดลิขสิทธิ์)
/// id ต้องตรงกับตาราง music_tracks ในฐานข้อมูล
struct MusicTrack: Identifiable, Equatable {
    let id: String
    let title: String
    let hue: Double
    let fileName: String
    let duration: Int

    static let artist: String = "Flicko Studio"

    var url: URL? {
        Bundle.main.url(forResource: fileName, withExtension: "m4a")
    }

    var soundChoice: SoundChoice? {
        guard let url = url else { return nil }
        return SoundChoice(title: title, artist: MusicTrack.artist, hue: hue, sourceURL: url, soundID: id)
    }
}

enum MusicLibrary {
    static let tracks: [MusicTrack] = [
        MusicTrack(id: "cde3f9c7-b8ee-4ce8-87e6-d1868180f4bc", title: "Neon Drift", hue: 0.78, fileName: "music_neon_drift", duration: 30),
        MusicTrack(id: "905fa01c-20c5-4360-8d13-20a1b81a5d0b", title: "Sunny Steps", hue: 0.12, fileName: "music_sunny_steps", duration: 30),
        MusicTrack(id: "a108395f-b743-49a2-980c-2521748557bc", title: "Lo-fi Nap", hue: 0.58, fileName: "music_lofi_nap", duration: 30),
        MusicTrack(id: "61fd8575-ff9f-4377-801d-41c36de7f180", title: "Hype Train", hue: 0.98, fileName: "music_hype_train", duration: 30),
        MusicTrack(id: "3224d035-91a7-41c9-947c-6d08543e8c7e", title: "Chill Wave", hue: 0.50, fileName: "music_chill_wave", duration: 30),
        MusicTrack(id: "451e5844-ecfb-4b38-a893-a89e745387b9", title: "Bounce Pop", hue: 0.88, fileName: "music_bounce_pop", duration: 30)
    ]

    static func track(id: String?) -> MusicTrack? {
        guard let id = id?.lowercased() else { return nil }
        return tracks.first { $0.id == id }
    }
}

/// เลือกเพลงจากคลัง (แตะเพื่อฟังตัวอย่าง แล้วกด "ใช้")
struct MusicPickerSheet: View {
    var currentID: String? = nil
    let onPick: (SoundChoice) -> Void

    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer? = nil
    @State private var playingID: String? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(MusicLibrary.tracks) { track in
                        row(track)
                            .listRowBackground(Theme.surface)
                    }
                } footer: {
                    Text(loc.t("music.footer"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(loc.t("music.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.cancel")) { dismiss() }
                }
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
        }
    }

    private func row(_ track: MusicTrack) -> some View {
        let isPlaying: Bool = playingID == track.id
        return HStack(spacing: 12) {
            Button {
                togglePreview(track)
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(hue: track.hue, saturation: 0.55, brightness: 0.85).gradient)
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                }
                .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(loc.t(isPlaying ? "music.pause" : "music.preview")))
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 15, weight: .semibold))
                Text(MusicTrack.artist + " · 0:\(track.duration)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if currentID == track.id {
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.brand)
            }
            Button {
                guard let choice = track.soundChoice else { return }
                player?.pause()
                onPick(choice)
                dismiss()
            } label: {
                Text(loc.t("music.use"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(Theme.brandGradient))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func togglePreview(_ track: MusicTrack) {
        if playingID == track.id {
            player?.pause()
            playingID = nil
            return
        }
        guard let url = track.url else { return }
        player?.pause()
        let next = AVPlayer(url: url)
        player = next
        playingID = track.id
        next.play()
    }
}
