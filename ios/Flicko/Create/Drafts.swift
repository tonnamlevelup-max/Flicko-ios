import SwiftUI
import AVFoundation
import UIKit

/// ร่างคลิป: เก็บในเครื่องเท่านั้น (ไม่อัปโหลด) ไฟล์อยู่ใน Application Support/Drafts/<id>/
struct VideoDraft: Identifiable, Codable, Equatable {
    var id: String
    var createdAt: Date
    var caption: String
    var filter: String
    var text: String
    var textPosition: String
    var soundTitle: String?
    var soundArtist: String?
    var soundHue: Double?
    var soundID: String?
    var soundURL: String?

    enum CodingKeys: String, CodingKey {
        case id, caption, filter, text
        case createdAt = "created_at"
        case textPosition = "text_position"
        case soundTitle = "sound_title"
        case soundArtist = "sound_artist"
        case soundHue = "sound_hue"
        case soundID = "sound_id"
        case soundURL = "sound_url"
    }

    init(id: String, caption: String, style: EditStyle, sound: SoundChoice?) {
        self.id = id
        self.createdAt = Date()
        self.caption = caption
        self.filter = style.filter.rawValue
        self.text = style.text
        self.textPosition = style.textPosition.rawValue
        self.soundTitle = sound?.title
        self.soundArtist = sound?.artist
        self.soundHue = sound?.hue
        self.soundID = sound?.soundID
        // เพลงจากคลังเก็บแค่ id (ที่อยู่ไฟล์ในแอปเปลี่ยนได้ทุกครั้งที่ติดตั้งใหม่)
        if let sound = sound, MusicLibrary.track(id: sound.soundID) == nil {
            self.soundURL = sound.sourceURL.absoluteString
        } else {
            self.soundURL = nil
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        filter = try c.decodeIfPresent(String.self, forKey: .filter) ?? VideoFilter.none.rawValue
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        textPosition = try c.decodeIfPresent(String.self, forKey: .textPosition) ?? TextPosition.center.rawValue
        soundTitle = try c.decodeIfPresent(String.self, forKey: .soundTitle)
        soundArtist = try c.decodeIfPresent(String.self, forKey: .soundArtist)
        soundHue = try c.decodeIfPresent(Double.self, forKey: .soundHue)
        soundID = try c.decodeIfPresent(String.self, forKey: .soundID)
        soundURL = try c.decodeIfPresent(String.self, forKey: .soundURL)
    }

    var style: EditStyle {
        var style = EditStyle()
        style.filter = VideoFilter(rawValue: filter) ?? .none
        style.text = text
        style.textPosition = TextPosition(rawValue: textPosition) ?? .center
        return style
    }

    var sound: SoundChoice? {
        if let track = MusicLibrary.track(id: soundID) {
            return track.soundChoice
        }
        guard let title = soundTitle, let link = soundURL, let url = URL(string: link) else { return nil }
        return SoundChoice(title: title, artist: soundArtist ?? "", hue: soundHue ?? 0.6, sourceURL: url, soundID: soundID)
    }
}

@MainActor
final class DraftLibrary: ObservableObject {
    static let shared = DraftLibrary()

    @Published private(set) var drafts: [VideoDraft] = []

    private init() {
        reload()
    }

    nonisolated static var root: URL {
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Drafts", isDirectory: true)
    }

    nonisolated static func folder(_ id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
    }

    nonisolated static func videoURL(_ id: String) -> URL {
        folder(id).appendingPathComponent("video.mp4")
    }

    nonisolated static func coverURL(_ id: String) -> URL {
        folder(id).appendingPathComponent("cover.jpg")
    }

    private static func metaURL(_ id: String) -> URL {
        folder(id).appendingPathComponent("draft.json")
    }

    func reload() {
        let fm = FileManager.default
        let ids: [String] = (try? fm.contentsOfDirectory(atPath: DraftLibrary.root.path)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var list: [VideoDraft] = []
        for id in ids {
            guard let data = try? Data(contentsOf: DraftLibrary.metaURL(id)),
                  let draft = try? decoder.decode(VideoDraft.self, from: data),
                  fm.fileExists(atPath: DraftLibrary.videoURL(id).path) else { continue }
            list.append(draft)
        }
        drafts = list.sorted { $0.createdAt > $1.createdAt }
    }

    /// บันทึกร่าง (ย้ายไฟล์วิดีโอเข้ามาเก็บ) ถ้ามี id เดิมจะเขียนทับ
    func save(video file: URL, cover: Data?, draft: VideoDraft) throws {
        let fm = FileManager.default
        let folder: URL = DraftLibrary.folder(draft.id)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let target: URL = DraftLibrary.videoURL(draft.id)
        if file.standardizedFileURL != target.standardizedFileURL {
            if fm.fileExists(atPath: target.path) {
                try fm.removeItem(at: target)
            }
            try fm.moveItem(at: file, to: target)
        }
        if let cover = cover {
            try cover.write(to: DraftLibrary.coverURL(draft.id), options: .atomic)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(draft).write(to: DraftLibrary.metaURL(draft.id), options: .atomic)
        // ร่างไม่ต้องสำรองขึ้น iCloud (ไฟล์ใหญ่)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var rootURL: URL = DraftLibrary.root
        try? rootURL.setResourceValues(values)
        reload()
    }

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: DraftLibrary.folder(id))
        reload()
    }
}

// MARK: - Profile entry

/// แถว "ร่าง (n)" บนโปรไฟล์ของเรา
struct DraftsEntryRow: View {
    let count: Int
    let onOpen: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text.image")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.brand)
                Text(loc.format("drafts.entry", "\(count)"))
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceRaised))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Drafts screen

struct DraftsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library: DraftLibrary = DraftLibrary.shared

    @State private var opened: VideoDraft? = nil
    @State private var pendingDelete: VideoDraft? = nil

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                if library.drafts.isEmpty {
                    Text(loc.t("drafts.empty"))
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 80)
                } else {
                    Text(loc.t("drafts.hint"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.vertical, 8)
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(library.drafts) { draft in
                            DraftCell(draft: draft)
                                .onTapGesture {
                                    opened = draft
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        pendingDelete = draft
                                    } label: {
                                        Label(loc.t("drafts.delete"), systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle(loc.t("drafts.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.close")) { dismiss() }
                }
            }
            .confirmationDialog(
                loc.t("drafts.deleteConfirm"),
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button(loc.t("drafts.delete"), role: .destructive) {
                    if let draft = pendingDelete {
                        library.delete(draft.id)
                    }
                    pendingDelete = nil
                }
                Button(loc.t("common.cancel"), role: .cancel) {
                    pendingDelete = nil
                }
            }
            .fullScreenCover(item: $opened) { draft in
                DraftEditorHost(draft: draft) {
                    opened = nil
                }
                .flickoEnvironment(store: store, localizer: loc)
            }
        }
    }
}

private struct DraftCell: View {
    let draft: VideoDraft

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Theme.surfaceRaised
            if let image = UIImage(contentsOfFile: DraftLibrary.coverURL(draft.id).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            LinearGradient(colors: [Color.clear, Color.black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            Text(loc.relativeTime(draft.createdAt))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(6)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fill)
        .clipped()
        .contentShape(Rectangle())
    }
}

/// เปิดร่างกลับเข้าหน้าตัดต่อ
struct DraftEditorHost: View {
    let draft: VideoDraft
    let onClose: () -> Void

    @State private var source: EditorSource? = nil
    @State private var failed: Bool = false

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let source = source {
                VideoEditorView(
                    source: source,
                    sound: draft.sound,
                    draft: draft,
                    onBack: onClose,
                    onPosted: onClose
                )
            } else if failed {
                VStack(spacing: 12) {
                    Text(loc.t("create.prepareFailed"))
                        .foregroundStyle(Color.white)
                    Button(loc.t("common.close"), action: onClose)
                }
            } else {
                ProgressView().tint(Color.white)
            }
        }
        .task {
            let asset = AVURLAsset(url: DraftLibrary.videoURL(draft.id))
            guard let duration = try? await asset.load(.duration), duration.seconds.isFinite, duration.seconds > 0 else {
                failed = true
                return
            }
            source = EditorSource(asset: asset, duration: duration.seconds)
        }
    }
}
