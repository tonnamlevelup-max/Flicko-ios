import SwiftUI

/// ข้อมูลด้านล่าง: @ชื่อผู้ใช้, แคปชัน, ชื่อเพลงเลื่อนวิ่ง
struct VideoInfoView: View {
    let video: Video
    let isPlaying: Bool
    let onOpenProfile: ((String) -> Void)?

    @EnvironmentObject private var store: AppStore
    @Environment(\.openFeedRoute) private var openFeedRoute

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            usernameButton
            Text(CaptionFormatter.attributed(video.caption))
                .font(.system(size: 15))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .tint(Color.white)
                .environment(\.openURL, OpenURLAction { url in
                    if let tag = CaptionFormatter.tag(from: url) {
                        openFeedRoute?(.tag(tag))
                        return .handled
                    }
                    return .discarded
                })
            soundRow
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color.black.opacity(0.45), radius: 2, x: 0, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var author: UserProfile? {
        store.user(video.authorID)
    }

    private var usernameButton: some View {
        Button {
            onOpenProfile?(video.authorID)
        } label: {
            HStack(spacing: 4) {
                Text("@" + (author?.username ?? ""))
                    .font(.system(size: 16, weight: .bold))
                if author?.isVerified == true {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.brandSecondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var soundTitle: String {
        video.soundDisplayTitle
    }

    private var soundRow: some View {
        Button {
            openFeedRoute?(FeedRoute.soundRoute(for: video))
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "music.note")
                    .font(.system(size: 13, weight: .semibold))
                MarqueeText(text: soundTitle, isAnimating: isPlaying)
                    .frame(width: 190, height: 18)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct TextWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// ข้อความเลื่อนวิ่งแบบวนต่อเนื่อง (เลื่อนเฉพาะเมื่อยาวเกินกรอบ)
struct MarqueeText: View {
    let text: String
    let isAnimating: Bool
    var font: Font = .system(size: 14, weight: .medium)
    var pointsPerSecond: Double = 30
    var gap: CGFloat = 36

    @State private var textWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            content(containerWidth: geo.size.width)
        }
        .clipped()
        .background(measurer)
    }

    private var measurer: some View {
        Text(text)
            .font(font)
            .lineLimit(1)
            .fixedSize()
            .hidden()
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: TextWidthKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(TextWidthKey.self) { width in
                textWidth = width
            }
    }

    @ViewBuilder
    private func content(containerWidth: CGFloat) -> some View {
        if textWidth <= containerWidth {
            Text(text)
                .font(font)
                .lineLimit(1)
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: !isAnimating)) { context in
                HStack(spacing: gap) {
                    Text(text).font(font).lineLimit(1).fixedSize()
                    Text(text).font(font).lineLimit(1).fixedSize()
                }
                .offset(x: offset(at: context.date))
            }
        }
    }

    private func offset(at date: Date) -> CGFloat {
        let cycle: Double = Double(textWidth + gap)
        guard cycle > 0 else { return 0 }
        let travelled: Double = date.timeIntervalSinceReferenceDate * pointsPerSecond
        let position: Double = travelled.truncatingRemainder(dividingBy: cycle)
        return CGFloat(-position)
    }
}
