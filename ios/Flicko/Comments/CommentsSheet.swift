import SwiftUI

/// sheet คอมเมนต์ครึ่งจอ: ตอบกลับ + ไลก์คอมเมนต์ (เฟส 1 เก็บในเครื่อง)
struct CommentsSheet: View {
    let videoID: String

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @State private var draft: String = ""
    @State private var replyTarget: Comment? = nil
    @State private var isLoading: Bool = true
    @State private var isSending: Bool = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.divider).frame(height: 0.5)
            commentList
            inputBar
        }
        .background(Theme.surface)
        .task {
            await store.loadComments(videoID)
            isLoading = false
        }
    }

    private var topLevel: [Comment] {
        store.topLevelComments(for: videoID)
    }

    private var totalCount: Int {
        guard let video = store.video(videoID) else { return 0 }
        return store.commentCount(video)
    }

    private var header: some View {
        ZStack {
            Text(loc.format("comments.title", CountFormatter.compact(totalCount)))
                .font(.system(size: 14, weight: .semibold))
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(loc.t("common.close")))
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 6)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var commentList: some View {
        if isLoading && topLevel.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if topLevel.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "ellipsis.bubble")
                    .font(.system(size: 36))
                    .foregroundStyle(Theme.textTertiary)
                Text(loc.t("comments.empty"))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(topLevel) { comment in
                        thread(for: comment)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func thread(for comment: Comment) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CommentRow(comment: comment, avatarSize: 36, onReply: { startReply(to: comment) })
            ForEach(store.replies(to: comment.id, videoID: videoID)) { reply in
                CommentRow(comment: reply, avatarSize: 26, onReply: { startReply(to: comment) })
                    .padding(.leading, 46)
            }
        }
    }

    private func startReply(to comment: Comment) {
        replyTarget = comment
        inputFocused = true
    }

    private var canSend: Bool {
        !isSending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// แตะอีโมจิเพื่อเติมลงช่องคอมเมนต์ (ส่งอีโมจิอย่างเดียว = สติกเกอร์ตัวใหญ่)
    private var stickerBar: some View {
        HStack(spacing: 0) {
            ForEach(EmojiSticker.commentPicks, id: \.self) { emoji in
                Button {
                    draft += emoji
                } label: {
                    Text(emoji)
                        .font(.system(size: 26))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.divider).frame(height: 0.5)
            if let target = replyTarget {
                replyBanner(for: target)
            }
            stickerBar
            HStack(alignment: .bottom, spacing: 10) {
                AvatarView(user: store.me, size: 32)
                TextField(loc.t("comments.placeholder"), text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.system(size: 15))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Theme.surfaceRaised))
                    .focused($inputFocused)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(canSend ? Theme.brand : Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel(Text(loc.t("comments.send")))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(Theme.surface)
    }

    private func replyBanner(for target: Comment) -> some View {
        let name: String = store.user(target.authorID)?.username ?? ""
        return HStack {
            Text(loc.format("comments.replyingTo", name))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Button {
                replyTarget = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.surfaceRaised.opacity(0.6))
    }

    private func send() {
        guard canSend else { return }
        // ตอบกลับคอมเมนต์ย่อยจะไปอยู่ใต้คอมเมนต์หลักเสมอ (ซ้อนแค่ 1 ชั้น)
        let parent: String? = replyTarget.map { $0.parentID ?? $0.id }
        let text: String = draft
        isSending = true
        Task {
            let ok: Bool = await store.addComment(videoID: videoID, text: text, parentID: parent)
            isSending = false
            if ok {
                draft = ""
                replyTarget = nil
                inputFocused = false
            }
        }
    }
}

struct CommentRow: View {
    let comment: Comment
    let avatarSize: CGFloat
    let onReply: () -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(user: author, size: avatarSize)
            VStack(alignment: .leading, spacing: 4) {
                Text(author?.username ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(comment.text)
                    .font(.system(size: EmojiSticker.isSticker(comment.text) ? 40 : 15))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Text(loc.relativeTime(comment.createdAt))
                    Button(action: onReply) {
                        Text(loc.t("comments.reply"))
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.plain)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 8)
            likeButton
        }
    }

    private var author: UserProfile? {
        store.user(comment.authorID) ?? comment.authorStub
    }

    private var likeButton: some View {
        let liked: Bool = store.isCommentLiked(comment)
        return Button {
            store.toggleCommentLike(comment)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: liked ? "heart.fill" : "heart")
                    .font(.system(size: 15))
                    .foregroundStyle(liked ? Theme.brand : Theme.textTertiary)
                    .symbolEffect(.bounce, value: liked)
                Text(CountFormatter.compact(store.commentLikeCount(comment)))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(minWidth: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("action.like")))
    }
}
