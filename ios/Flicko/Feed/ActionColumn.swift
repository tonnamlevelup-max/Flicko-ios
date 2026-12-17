import SwiftUI

/// ปุ่มด้านขวา: โปรไฟล์+ติดตาม, ไลก์, คอมเมนต์, บันทึก, แชร์, แผ่นเสียง
struct ActionColumn: View {
    let video: Video
    let isPlaying: Bool
    let onComment: () -> Void
    let onMore: () -> Void
    let onOpenProfile: ((String) -> Void)?

    @Environment(\.openFeedRoute) private var openFeedRoute
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(spacing: 16) {
            avatarButton
            likeButton
            commentButton
            saveButton
            shareButton
            moreButton
            Button {
                openFeedRoute?(FeedRoute.soundRoute(for: video))
            } label: {
                SpinningDisc(hue: video.soundHue, isSpinning: isPlaying)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .frame(width: 62)
    }

    // MARK: - Avatar + follow

    private var showFollowBadge: Bool {
        video.authorID != store.myID && !store.isFollowing(video.authorID)
    }

    private var avatarButton: some View {
        ZStack(alignment: .bottom) {
            Button {
                onOpenProfile?(video.authorID)
            } label: {
                AvatarView(user: store.user(video.authorID), size: 50)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
            }
            .buttonStyle(.plain)

            if showFollowBadge {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        store.toggleFollow(video.authorID)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Theme.brand))
                }
                .buttonStyle(.plain)
                .offset(y: 11)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text(loc.t("action.follow")))
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: - Like / comment / save / share

    private var likeButton: some View {
        let liked: Bool = store.isLiked(video.id)
        return Button {
            store.toggleLike(video.id)
        } label: {
            ActionLabel(
                systemName: "heart.fill",
                text: CountFormatter.compact(store.likeCount(video)),
                tint: liked ? Theme.brand : Color.white,
                bounceValue: liked
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("action.like")))
    }

    private var commentButton: some View {
        Button(action: onComment) {
            ActionLabel(
                systemName: "ellipsis.bubble.fill",
                text: CountFormatter.compact(store.commentCount(video)),
                tint: Color.white,
                bounceValue: false
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("action.comment")))
    }

    private var saveButton: some View {
        let saved: Bool = store.isSaved(video.id)
        return Button {
            store.toggleSave(video.id)
        } label: {
            ActionLabel(
                systemName: "bookmark.fill",
                text: CountFormatter.compact(store.saveCount(video)),
                tint: saved ? Theme.saved : Color.white,
                bounceValue: saved
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("action.save")))
    }

    private var shareText: String {
        let username: String = store.user(video.authorID)?.username ?? ""
        return loc.format("share.text", username, video.caption)
    }

    private var shareButton: some View {
        ShareLink(item: shareText) {
            ActionLabel(
                systemName: "arrowshape.turn.up.right.fill",
                text: CountFormatter.compact(video.shareCount),
                tint: Color.white,
                bounceValue: false
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("action.share")))
    }
}

extension ActionColumn {
    var moreButton: some View {
        Button(action: onMore) {
            Image(systemName: "ellipsis")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 28)
                .shadow(color: Color.black.opacity(0.3), radius: 3, x: 0, y: 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("safety.options")))
    }
}

struct ActionLabel: View {
    let systemName: String
    let text: String
    let tint: Color
    let bounceValue: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemName)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: bounceValue)
                .shadow(color: Color.black.opacity(0.3), radius: 3, x: 0, y: 1)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white)
                .shadow(color: Color.black.opacity(0.4), radius: 2, x: 0, y: 1)
        }
        .frame(minWidth: 52)
        .contentShape(Rectangle())
    }
}

/// แผ่นเสียงหมุนขณะคลิปเล่น
struct SpinningDisc: View {
    let hue: Double
    let isSpinning: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !isSpinning)) { context in
            disc
                .rotationEffect(.degrees(rotation(at: context.date)))
        }
        .frame(width: 46, height: 46)
    }

    private func rotation(at date: Date) -> Double {
        let seconds: Double = date.timeIntervalSinceReferenceDate
        return (seconds * 60.0).truncatingRemainder(dividingBy: 360.0)
    }

    private var coverHue: Double {
        hue
    }

    private var disc: some View {
        let second: Double = (coverHue + 0.15).truncatingRemainder(dividingBy: 1.0)
        let cover = LinearGradient(
            colors: [Color(hue: coverHue, saturation: 0.7, brightness: 0.95), Color(hue: second, saturation: 0.8, brightness: 0.7)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let vinyl = AngularGradient(
            colors: [Color(white: 0.1), Color(white: 0.3), Color(white: 0.1), Color(white: 0.26), Color(white: 0.1)],
            center: .center,
            startAngle: .degrees(0),
            endAngle: .degrees(360)
        )
        return ZStack {
            Circle().fill(vinyl)
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                .padding(7)
            Circle()
                .fill(cover)
                .frame(width: 24, height: 24)
            Image(systemName: "music.note")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 46, height: 46)
    }
}
