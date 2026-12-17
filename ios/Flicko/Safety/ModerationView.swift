import AVKit
import SwiftUI

/// รายงาน 1 รายการในคิวผู้ดูแล (มาจาก RPC admin_report_queue)
struct ModerationItem: Identifiable, Codable, Hashable {
    var id: String
    var reason: String
    var details: String
    var createdAt: Date
    var reporterUsername: String
    var videoID: String?
    var videoURL: String?
    var videoThumbnailURL: String?
    var videoCaption: String?
    var videoIsHidden: Bool
    var videoReportCount: Int
    var targetUserID: String?
    var targetUsername: String?
    var targetIsBanned: Bool
    var commentID: String?
    var commentText: String?

    enum CodingKeys: String, CodingKey {
        case id = "report_id"
        case reason, details
        case createdAt = "created_at"
        case reporterUsername = "reporter_username"
        case videoID = "video_id"
        case videoURL = "video_url"
        case videoThumbnailURL = "video_thumbnail_url"
        case videoCaption = "video_caption"
        case videoIsHidden = "video_is_hidden"
        case videoReportCount = "video_report_count"
        case targetUserID = "target_user_id"
        case targetUsername = "target_username"
        case targetIsBanned = "target_is_banned"
        case commentID = "comment_id"
        case commentText = "comment_text"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? "other"
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        reporterUsername = try c.decodeIfPresent(String.self, forKey: .reporterUsername) ?? ""
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID)
        videoURL = try c.decodeIfPresent(String.self, forKey: .videoURL)
        videoThumbnailURL = try c.decodeIfPresent(String.self, forKey: .videoThumbnailURL)
        videoCaption = try c.decodeIfPresent(String.self, forKey: .videoCaption)
        videoIsHidden = try c.decodeIfPresent(Bool.self, forKey: .videoIsHidden) ?? false
        videoReportCount = try c.decodeIfPresent(Int.self, forKey: .videoReportCount) ?? 0
        targetUserID = try c.decodeIfPresent(String.self, forKey: .targetUserID)
        targetUsername = try c.decodeIfPresent(String.self, forKey: .targetUsername)
        targetIsBanned = try c.decodeIfPresent(Bool.self, forKey: .targetIsBanned) ?? false
        commentID = try c.decodeIfPresent(String.self, forKey: .commentID)
        commentText = try c.decodeIfPresent(String.self, forKey: .commentText)
    }
}

/// หน้าผู้ดูแล: ดูรายงาน แล้วเลือก ปล่อยผ่าน / ซ่อนคลิป / คืนคลิป / ลบคอมเมนต์ / แบน
struct ModerationView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @State private var items: [ModerationItem] = []
    @State private var isLoading: Bool = true
    @State private var failed: Bool = false
    @State private var preview: ModerationPreview?
    @State private var confirmBan: ModerationItem?
    @State private var showBanDialog: Bool = false

    var body: some View {
        List {
            if isLoading && items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } else if failed {
                Text(loc.t("error.generic"))
                    .foregroundStyle(Theme.textSecondary)
                    .listRowBackground(Color.clear)
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 40))
                        .foregroundStyle(Theme.brand)
                    Text(loc.t("mod.empty"))
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowBackground(Color.clear)
            } else {
                ForEach(items) { item in
                    row(item)
                        .listRowBackground(Theme.surfaceRaised)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
        .navigationTitle(loc.t("mod.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
        .refreshable { await reload() }
        .sheet(item: $preview) { item in
            VideoPlayer(player: AVPlayer(url: item.url))
                .ignoresSafeArea()
        }
        .confirmationDialog(
            loc.t("mod.banConfirm"),
            isPresented: $showBanDialog,
            titleVisibility: .visible
        ) {
            Button(loc.t("mod.ban"), role: .destructive) {
                if let item = confirmBan {
                    act(item, "ban_user")
                }
                confirmBan = nil
            }
            Button(loc.t("common.cancel"), role: .cancel) {
                confirmBan = nil
            }
        }
    }

    private func row(_ item: ModerationItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnail(item)
            VStack(alignment: .leading, spacing: 4) {
                Text(loc.t(ReportSheet.reasonKey(item.reason)))
                    .font(.system(size: 15, weight: .bold))
                if let username = item.targetUsername {
                    Text(loc.format("mod.target", username))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                if let comment = item.commentText {
                    Text("“" + comment + "”")
                        .font(.system(size: 13))
                        .lineLimit(3)
                } else if let caption = item.videoCaption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 13))
                        .lineLimit(2)
                }
                if !item.details.isEmpty {
                    Text(item.details)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(3)
                }
                HStack(spacing: 6) {
                    Text(loc.format("mod.reportedBy", item.reporterUsername))
                    if item.videoReportCount > 1 {
                        Text("· " + loc.format("mod.reportCount", String(item.videoReportCount)))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
                badges(item)
                actions(item)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func thumbnail(_ item: ModerationItem) -> some View {
        if item.videoID != nil {
            Button {
                if let text = item.videoURL, let url = URL(string: text) {
                    preview = ModerationPreview(url: url)
                }
            } label: {
                FillImage(name: item.videoThumbnailURL)
                    .frame(width: 60, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        Image(systemName: "play.fill")
                            .foregroundStyle(Color.white)
                            .shadow(radius: 2)
                    }
            }
            .buttonStyle(.plain)
        } else {
            Image(systemName: item.commentID != nil ? "text.bubble" : "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 26))
                .foregroundStyle(Theme.brand)
                .frame(width: 60, height: 60)
        }
    }

    @ViewBuilder
    private func badges(_ item: ModerationItem) -> some View {
        HStack(spacing: 6) {
            if item.videoIsHidden {
                badge(loc.t("mod.hidden"))
            }
            if item.targetIsBanned {
                badge(loc.t("mod.banned"))
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Theme.brand.opacity(0.25)))
    }

    private func actions(_ item: ModerationItem) -> some View {
        HStack(spacing: 8) {
            actionButton(loc.t("mod.dismiss")) { act(item, "dismiss") }
            if item.videoID != nil {
                if item.videoIsHidden {
                    actionButton(loc.t("mod.restore")) { act(item, "restore_video") }
                } else {
                    actionButton(loc.t("mod.hide"), destructive: true) { act(item, "hide_video") }
                }
            }
            if item.commentID != nil {
                actionButton(loc.t("mod.deleteComment"), destructive: true) { act(item, "delete_comment") }
            }
            if item.targetUserID != nil {
                if item.targetIsBanned {
                    actionButton(loc.t("mod.unban")) { act(item, "unban_user") }
                } else {
                    actionButton(loc.t("mod.ban"), destructive: true) {
                        confirmBan = item
                        showBanDialog = true
                    }
                }
            }
        }
    }

    private func actionButton(_ title: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(destructive ? Theme.brand : Color.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.borderless)
    }

    private func act(_ item: ModerationItem, _ action: String) {
        Task {
            let ok: Bool = await store.resolveReport(item.id, action: action)
            if ok {
                store.toastKey = "mod.done"
            }
            await reload()
        }
    }

    private func reload() async {
        isLoading = true
        let result: [ModerationItem]? = await store.moderationQueue()
        failed = result == nil
        items = result ?? []
        isLoading = false
    }
}

struct ModerationPreview: Identifiable {
    let id = UUID()
    let url: URL
}
