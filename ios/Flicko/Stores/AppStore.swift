import Foundation
import SwiftUI

/// แหล่งข้อมูลกลางของแอป เฟส 1 ใช้ MockData + เก็บสถานะใน UserDefaults
/// เฟส 2 จะเปลี่ยนให้โหลด/บันทึกผ่าน Supabase โดยหน้าจอไม่ต้องแก้มาก
@MainActor
final class AppStore: ObservableObject {
    static let meID: String = MockData.meID
    private static let stateKey: String = "flicko.localState.v1"

    @Published private(set) var videos: [Video]
    @Published private(set) var state: LocalState

    private let seedUsers: [String: UserProfile]
    private let soundsByID: [String: Sound]
    private let seedComments: [Comment]

    init() {
        var usersByID: [String: UserProfile] = [:]
        for user in MockData.users {
            usersByID[user.id] = user
        }
        seedUsers = usersByID

        var sounds: [String: Sound] = [:]
        for sound in MockData.sounds {
            sounds[sound.id] = sound
        }
        soundsByID = sounds

        videos = MockData.videos
        seedComments = MockData.comments
        state = AppStore.loadState() ?? MockData.initialState
    }

    // MARK: - Users

    var me: UserProfile { state.me }

    func user(_ id: String) -> UserProfile? {
        if id == AppStore.meID { return state.me }
        return seedUsers[id]
    }

    var allCreators: [UserProfile] {
        MockData.users
    }

    func isFollowing(_ userID: String) -> Bool {
        state.followingIDs.contains(userID)
    }

    func toggleFollow(_ userID: String) {
        guard userID != AppStore.meID else { return }
        if state.followingIDs.contains(userID) {
            state.followingIDs.remove(userID)
        } else {
            state.followingIDs.insert(userID)
        }
        save()
    }

    func followerCount(_ userID: String) -> Int {
        guard let profile = user(userID) else { return 0 }
        let bonus: Int = isFollowing(userID) ? 1 : 0
        return profile.followerCount + bonus
    }

    func followingCount(_ userID: String) -> Int {
        if userID == AppStore.meID { return state.followingIDs.count }
        return user(userID)?.followingCount ?? 0
    }

    func totalLikes(_ userID: String) -> Int {
        if userID == AppStore.meID {
            return videosOf(userID).reduce(0) { partial, video in partial + likeCount(video) }
        }
        return user(userID)?.likeCount ?? 0
    }

    func updateProfile(displayName: String, username: String, bio: String, avatarHue: Double) {
        state.me.displayName = displayName
        state.me.username = username
        state.me.bio = bio
        state.me.avatarHue = avatarHue
        save()
    }

    // MARK: - Videos

    var forYouVideos: [Video] { videos }

    var followingVideos: [Video] {
        videos.filter { state.followingIDs.contains($0.authorID) }
    }

    func videosOf(_ userID: String) -> [Video] {
        videos.filter { $0.authorID == userID }
    }

    var likedVideos: [Video] {
        videos.filter { state.likedVideoIDs.contains($0.id) }
    }

    var savedVideos: [Video] {
        videos.filter { state.savedVideoIDs.contains($0.id) }
    }

    var popularVideos: [Video] {
        let sorted: [Video] = videos.sorted { $0.viewCount > $1.viewCount }
        return Array(sorted.prefix(9))
    }

    func sound(_ id: String) -> Sound? {
        soundsByID[id]
    }

    func isLiked(_ videoID: String) -> Bool {
        state.likedVideoIDs.contains(videoID)
    }

    func likeCount(_ video: Video) -> Int {
        video.likeCount + (isLiked(video.id) ? 1 : 0)
    }

    func toggleLike(_ videoID: String) {
        setLiked(videoID, !isLiked(videoID))
    }

    func setLiked(_ videoID: String, _ liked: Bool) {
        if liked {
            state.likedVideoIDs.insert(videoID)
        } else {
            state.likedVideoIDs.remove(videoID)
        }
        save()
    }

    func isSaved(_ videoID: String) -> Bool {
        state.savedVideoIDs.contains(videoID)
    }

    func saveCount(_ video: Video) -> Int {
        video.saveCount + (isSaved(video.id) ? 1 : 0)
    }

    func toggleSave(_ videoID: String) {
        if state.savedVideoIDs.contains(videoID) {
            state.savedVideoIDs.remove(videoID)
        } else {
            state.savedVideoIDs.insert(videoID)
        }
        save()
    }

    // MARK: - Comments

    private func allComments(for videoID: String) -> [Comment] {
        let seeded: [Comment] = seedComments.filter { $0.videoID == videoID }
        let mine: [Comment] = state.myComments.filter { $0.videoID == videoID }
        return seeded + mine
    }

    func commentCount(_ video: Video) -> Int {
        allComments(for: video.id).count
    }

    /// คอมเมนต์หลัก เรียงใหม่สุดของฉันก่อน แล้วตามด้วยยอดไลก์
    func topLevelComments(for videoID: String) -> [Comment] {
        let top: [Comment] = allComments(for: videoID).filter { $0.parentID == nil }
        return top.sorted { lhs, rhs in
            let lhsMine: Bool = lhs.authorID == AppStore.meID
            let rhsMine: Bool = rhs.authorID == AppStore.meID
            if lhsMine != rhsMine { return lhsMine }
            if lhsMine && rhsMine { return lhs.createdAt > rhs.createdAt }
            return commentLikeCount(lhs) > commentLikeCount(rhs)
        }
    }

    func replies(to commentID: String, videoID: String) -> [Comment] {
        let replies: [Comment] = allComments(for: videoID).filter { $0.parentID == commentID }
        return replies.sorted { $0.createdAt < $1.createdAt }
    }

    func comment(_ id: String, videoID: String) -> Comment? {
        allComments(for: videoID).first { $0.id == id }
    }

    func addComment(videoID: String, text: String, parentID: String?) {
        let trimmed: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let comment = Comment(
            id: "my_" + UUID().uuidString,
            videoID: videoID,
            authorID: AppStore.meID,
            text: trimmed,
            likeCount: 0,
            createdAt: Date(),
            parentID: parentID
        )
        state.myComments.append(comment)
        save()
    }

    func isCommentLiked(_ commentID: String) -> Bool {
        state.likedCommentIDs.contains(commentID)
    }

    func commentLikeCount(_ comment: Comment) -> Int {
        comment.likeCount + (isCommentLiked(comment.id) ? 1 : 0)
    }

    func toggleCommentLike(_ commentID: String) {
        if state.likedCommentIDs.contains(commentID) {
            state.likedCommentIDs.remove(commentID)
        } else {
            state.likedCommentIDs.insert(commentID)
        }
        save()
    }

    // MARK: - Discover

    func hashtagStats() -> [HashtagStat] {
        var counts: [String: Int] = [:]
        var views: [String: Int] = [:]
        for video in videos {
            for tag in AppStore.hashtags(in: video.caption) {
                counts[tag, default: 0] += 1
                views[tag, default: 0] += video.viewCount
            }
        }
        let stats: [HashtagStat] = counts.map { key, value in
            HashtagStat(tag: key, videoCount: value, viewCount: views[key] ?? 0)
        }
        return stats.sorted { lhs, rhs in
            if lhs.viewCount != rhs.viewCount { return lhs.viewCount > rhs.viewCount }
            return lhs.tag < rhs.tag
        }
    }

    static func hashtags(in caption: String) -> [String] {
        let words: [Substring] = caption.split(whereSeparator: { $0 == " " || $0 == "\n" })
        var tags: [String] = []
        for word in words where word.hasPrefix("#") {
            let body: String = String(word.dropFirst())
            let cleaned: String = body.filter { $0.isLetter || $0.isNumber || $0 == "_" }
            if !cleaned.isEmpty {
                tags.append(cleaned.lowercased())
            }
        }
        return tags
    }

    func searchUsers(_ query: String) -> [UserProfile] {
        let q: String = AppStore.normalized(query)
        guard !q.isEmpty else { return [] }
        return allCreators.filter { user in
            user.username.lowercased().contains(q) || user.displayName.lowercased().contains(q)
        }
    }

    func searchHashtags(_ query: String) -> [HashtagStat] {
        let q: String = AppStore.normalized(query)
        guard !q.isEmpty else { return [] }
        return hashtagStats().filter { $0.tag.contains(q) }
    }

    func searchVideos(_ query: String) -> [Video] {
        let q: String = AppStore.normalized(query)
        guard !q.isEmpty else { return [] }
        return videos.filter { $0.caption.lowercased().contains(q) }
    }

    private static func normalized(_ query: String) -> String {
        var q: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while q.hasPrefix("#") || q.hasPrefix("@") {
            q.removeFirst()
        }
        return q
    }

    // MARK: - Persistence

    private func save() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: AppStore.stateKey)
    }

    private static func loadState() -> LocalState? {
        guard let data = UserDefaults.standard.data(forKey: stateKey) else { return nil }
        return try? JSONDecoder().decode(LocalState.self, from: data)
    }
}
