import SwiftUI

/// สิ่งที่ถูกรายงาน
struct ReportTarget: Identifiable {
    let id: UUID = UUID()
    let videoID: String?
    let userID: String?
    let commentID: String?
}

/// เมนู "..." ของคลิป: รายงาน, ไม่สนใจ (ซ่อน), บล็อก, ลบ (คลิปของเรา)
struct VideoOptionsSheet: View {
    let video: Video
    var onRemix: ((RemixChoice.Kind) -> Void)? = nil

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var reportTarget: ReportTarget? = nil
    @State private var confirmBlock: Bool = false
    @State private var confirmDelete: Bool = false
    @State private var isWorking: Bool = false

    private var isMine: Bool { video.authorID == store.myID }

    private var authorName: String {
        store.user(video.authorID)?.username ?? video.authorUsername
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(loc.t("safety.options"))
                .font(.system(size: 15, weight: .semibold))
                .padding(.top, 18)
                .padding(.bottom, 10)
            VStack(spacing: 0) {
                if let onRemix = onRemix, video.videoURL.hasPrefix("http") {
                    row(icon: "rectangle.split.2x1", key: "remix.duet", destructive: false) {
                        onRemix(.duet)
                    }
                    row(icon: "scissors", key: "remix.stitch", destructive: false) {
                        onRemix(.stitch)
                    }
                }
                if isMine {
                    let pinned: Bool = store.video(video.id)?.pinnedAt != nil
                    row(icon: pinned ? "pin.slash" : "pin", key: pinned ? "pin.remove" : "pin.add", destructive: false) {
                        Task {
                            await store.setPinned(video.id, pinned: !pinned)
                            dismiss()
                        }
                    }
                    row(icon: "trash", key: "safety.delete", destructive: true) {
                        confirmDelete = true
                    }
                } else {
                    row(icon: "flag", key: "safety.report", destructive: false) {
                        reportTarget = ReportTarget(videoID: video.id, userID: nil, commentID: nil)
                    }
                    row(icon: "eye.slash", key: "safety.notInterested", destructive: false) {
                        Task {
                            await store.hideVideo(video.id)
                            dismiss()
                        }
                    }
                    row(icon: "hand.raised", text: loc.format("safety.blockUser", authorName), destructive: true) {
                        confirmBlock = true
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceRaised))
            .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .disabled(isWorking)
        .sheet(item: $reportTarget) { target in
            ReportSheet(target: target, onDone: { dismiss() })
                .flickoEnvironment(store: store, localizer: loc)
                .presentationDetents([.large])
        }
        .confirmationDialog(loc.format("safety.blockConfirm", authorName), isPresented: $confirmBlock, titleVisibility: .visible) {
            Button(loc.t("safety.block"), role: .destructive) {
                isWorking = true
                Task {
                    _ = await store.setBlocked(video.authorID, true)
                    isWorking = false
                    dismiss()
                }
            }
            Button(loc.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(loc.t("safety.blockExplain"))
        }
        .confirmationDialog(loc.t("safety.deleteConfirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(loc.t("safety.delete"), role: .destructive) {
                isWorking = true
                Task {
                    _ = await store.deleteVideo(video)
                    isWorking = false
                    dismiss()
                }
            }
            Button(loc.t("common.cancel"), role: .cancel) {}
        }
    }

    private func row(icon: String, key: String, destructive: Bool, action: @escaping () -> Void) -> some View {
        row(icon: icon, text: loc.t(key), destructive: destructive, action: action)
    }

    private func row(icon: String, text: String, destructive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .frame(width: 24)
                Text(text)
                    .font(.system(size: 16, weight: .medium))
                Spacer()
            }
            .foregroundStyle(destructive ? Theme.brand : Color.white)
            .padding(.horizontal, 16)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// เลือกเหตุผลที่รายงาน + รายละเอียด (ไม่บังคับ)
struct ReportSheet: View {
    let target: ReportTarget
    let onDone: () -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var reason: String? = nil
    @State private var details: String = ""
    @State private var isSending: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(AppStore.reportReasons, id: \.self) { item in
                        Button {
                            reason = item
                        } label: {
                            HStack {
                                Text(loc.t(ReportSheet.reasonKey(item)))
                                    .foregroundStyle(Color.white)
                                Spacer()
                                if reason == item {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Theme.brand)
                                }
                            }
                        }
                    }
                } header: {
                    Text(loc.t("report.why"))
                }
                Section {
                    TextField(loc.t("report.detailsPlaceholder"), text: $details, axis: .vertical)
                        .lineLimit(2...5)
                } footer: {
                    Text(loc.t("report.footer"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle(loc.t("safety.report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loc.t("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button(loc.t("report.submit"), action: submit)
                            .fontWeight(.semibold)
                            .disabled(reason == nil)
                    }
                }
            }
        }
    }

    static func reasonKey(_ reason: String) -> String {
        "report.reason.\(reason)"
    }

    private func submit() {
        guard let reason = reason else { return }
        isSending = true
        Task {
            let ok: Bool = await store.report(
                videoID: target.videoID,
                userID: target.userID,
                commentID: target.commentID,
                reason: reason,
                details: details.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            isSending = false
            if ok {
                dismiss()
                onDone()
            }
        }
    }
}
