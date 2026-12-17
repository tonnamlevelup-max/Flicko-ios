import Charts
import SwiftUI

/// สถิติครีเอเตอร์ (จาก RPC creator_stats)
struct CreatorStats: Decodable {
    struct Day: Decodable, Identifiable {
        var day: String
        var views: Int
        var followers: Int

        var id: String { day }

        enum CodingKeys: String, CodingKey {
            case day, views, followers
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            day = try c.decodeIfPresent(String.self, forKey: .day) ?? ""
            views = try c.decodeIfPresent(Int.self, forKey: .views) ?? 0
            followers = try c.decodeIfPresent(Int.self, forKey: .followers) ?? 0
        }

        /// "2026-12-18" → "18/12"
        var shortLabel: String {
            let parts: [Substring] = day.split(separator: "-")
            guard parts.count == 3 else { return day }
            let dayNumber: Int = Int(parts[2]) ?? 0
            let monthNumber: Int = Int(parts[1]) ?? 0
            return "\(dayNumber)/\(monthNumber)"
        }
    }

    struct TopVideo: Decodable, Identifiable {
        var id: String
        var thumbnailURL: String?
        var caption: String
        var viewCount: Int
        var likeCount: Int

        enum CodingKeys: String, CodingKey {
            case id
            case thumbnailURL = "thumbnail_url"
            case caption
            case viewCount = "view_count"
            case likeCount = "like_count"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            thumbnailURL = try c.decodeIfPresent(String.self, forKey: .thumbnailURL)
            caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
            viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
            likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        }
    }

    var totalViews: Int
    var totalLikes: Int
    var totalComments: Int
    var followers: Int
    var videoCount: Int
    var days: [Day]
    var top: [TopVideo]

    enum CodingKeys: String, CodingKey {
        case totalViews = "total_views"
        case totalLikes = "total_likes"
        case totalComments = "total_comments"
        case followers
        case videoCount = "video_count"
        case days, top
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalViews = try c.decodeIfPresent(Int.self, forKey: .totalViews) ?? 0
        totalLikes = try c.decodeIfPresent(Int.self, forKey: .totalLikes) ?? 0
        totalComments = try c.decodeIfPresent(Int.self, forKey: .totalComments) ?? 0
        followers = try c.decodeIfPresent(Int.self, forKey: .followers) ?? 0
        videoCount = try c.decodeIfPresent(Int.self, forKey: .videoCount) ?? 0
        days = try c.decodeIfPresent([Day].self, forKey: .days) ?? []
        top = try c.decodeIfPresent([TopVideo].self, forKey: .top) ?? []
    }

    var viewsLast7: Int {
        days.suffix(7).reduce(0) { sum, day in sum + day.views }
    }

    var newFollowersLast7: Int {
        days.suffix(7).reduce(0) { sum, day in sum + day.followers }
    }
}

struct StatsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss
    @State private var stats: CreatorStats?
    @State private var failed: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let stats = stats {
                    content(stats)
                } else if failed {
                    Text(loc.t("error.generic"))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 60)
                } else {
                    ProgressView()
                        .padding(.top, 60)
                }
            }
            .background(Theme.surface)
            .navigationTitle(loc.t("stats.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc.t("common.done")) { dismiss() }
                }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        let result: CreatorStats? = await store.creatorStats()
        if let result = result {
            stats = result
            failed = false
        } else if stats == nil {
            failed = true
        }
    }

    private func content(_ stats: CreatorStats) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                tile(loc.t("stats.views"), stats.totalViews, systemImage: "play.fill")
                tile(loc.t("stats.likes"), stats.totalLikes, systemImage: "heart.fill")
                tile(loc.t("stats.followers"), stats.followers, systemImage: "person.2.fill")
                tile(loc.t("stats.comments"), stats.totalComments, systemImage: "bubble.right.fill")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(loc.t("stats.viewsChart"))
                    .font(.system(size: 16, weight: .bold))
                Text(loc.format("stats.last7", CountFormatter.compact(stats.viewsLast7)))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                Chart(stats.days) { day in
                    BarMark(
                        x: .value("Day", day.shortLabel),
                        y: .value("Views", day.views)
                    )
                    .foregroundStyle(Theme.brandGradient)
                    .cornerRadius(3)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 7))
                }
                .frame(height: 180)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceRaised))

            Text(loc.format("stats.newFollowers7", String(stats.newFollowersLast7)))
                .font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 4)

            if !stats.top.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(loc.t("stats.topVideos"))
                        .font(.system(size: 16, weight: .bold))
                    ForEach(Array(stats.top.enumerated()), id: \.element.id) { index, video in
                        topRow(rank: index + 1, video: video)
                    }
                }
            }
            Text(loc.t("stats.note"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(16)
    }

    private func tile(_ title: String, _ value: Int, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.brand)
            Text(CountFormatter.compact(value))
                .font(.system(size: 24, weight: .heavy, design: .rounded))
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceRaised))
    }

    private func topRow(rank: Int, video: CreatorStats.TopVideo) -> some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.brand)
                .frame(width: 22)
            FillImage(name: video.thumbnailURL)
                .frame(width: 44, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 4) {
                Text(video.caption.isEmpty ? "—" : video.caption)
                    .font(.system(size: 14))
                    .lineLimit(2)
                HStack(spacing: 10) {
                    Label(CountFormatter.compact(video.viewCount), systemImage: "play.fill")
                    Label(CountFormatter.compact(video.likeCount), systemImage: "heart.fill")
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }
}
