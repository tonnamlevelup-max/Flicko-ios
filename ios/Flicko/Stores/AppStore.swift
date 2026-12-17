import Foundation
import SwiftUI

/// แหล่งข้อมูลกลางของแอป (เฟส 2: ดึง/บันทึกผ่าน Supabase)
/// ปุ่มต่างๆ อัปเดตหน้าจอทันที (optimistic) แล้วค่อยส่งไปเซิร์ฟเวอร์ ถ้าพังจะย้อนกลับ
@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var myID: String = ""
    @Published private(set) var users: [String: UserProfile] = [:]
    @Published private(set) var videosByID: [String: Video] = [:]
    @Published private(set) var forYouIDs: [String] = []
    @Published private(set) var followingFeedIDs: [String] = []
    @Published private(set) var popularIDs: [String] = []
    @Published private(set) var suggestedIDs: [String] = []
    @Published private(set) var profileVideoIDs: [String: [String]] = [:]
    @Published private(set) var likedIDs: [String] = []
    @Published private(set) var savedIDs: [String] = []
    @Published private(set) var commentsByVideo: [String: [Comment]] = [:]
    @Published private(set) var isLoadingFeed: Bool = false
    @Published private(set) var feedErrorKey: String?
    @Published var toastKey: String?
    /// ชื่อเล่นที่เราตั้งให้คนอื่น (เห็นแค่เรา) key = user id
    @Published private(set) var nicknames: [String: String] = [:]

    private var likeOverride: [String: Bool] = [:]
    private var saveOverride: [String: Bool] = [:]
    private var followOverride: [String: Bool] = [:]
    private var commentLikeOverride: [String: Bool] = [:]
    private var commentCountDelta: [String: Int] = [:]

    private let api: SupabaseAPI = SupabaseAPI.shared

    // MARK: - Session

    func start(me: UserProfile) {
        guard myID != me.id else {
            users[me.id] = me
            return
        }
        reset()
        myID = me.id
        users[me.id] = me
        Task {
            await refreshAll()
            await refreshAdmin()
            await loadNicknames()
        }
    }

    func reset() {
        isAdmin = false
        nicknames = [:]
        viewedThisSession = [:]
        myID = ""
        users = [:]
        videosByID = [:]
        forYouIDs = []
        followingFeedIDs = []
        popularIDs = []
        suggestedIDs = []
        profileVideoIDs = [:]
        likedIDs = []
        savedIDs = []
        commentsByVideo = [:]
        likeOverride = [:]
        saveOverride = [:]
        followOverride = [:]
        commentLikeOverride = [:]
        commentCountDelta = [:]
    }

    var me: UserProfile {
        users[myID] ?? UserProfile(id: myID, username: "", displayName: "")
    }

    func refreshAll() async {
        await refreshFeeds()
        await loadSuggested()
    }

    // MARK: - Loading

    private static let feedSelect: URLQueryItem = Q.item("select", "*")

    func refreshFeeds() async {
        isLoadingFeed = true
        feedErrorKey = nil
        defer { isLoadingFeed = false }
        do {
            let latest: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("order", "created_at.desc"), Q.item("limit", "50")
            ])
            let following: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("following_author", "is.true"),
                Q.item("order", "created_at.desc"), Q.item("limit", "50")
            ])
            let popular: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("order", "view_count.desc"), Q.item("limit", "9")
            ])
            ingest(latest + following + popular)
            forYouIDs = latest.map { $0.id }
            followingFeedIDs = following.map { $0.id }
            popularIDs = popular.map { $0.id }
            likeOverride = [:]
            saveOverride = [:]
        } catch let error as APIError {
            if error != .cancelled {
                feedErrorKey = AuthService.errorKey(for: error)
            }
        } catch {
            feedErrorKey = "error.generic"
        }
    }

    func loadSuggested() async {
        do {
            let rows: [UserProfile] = try await api.select("profile_stats", [
                Q.item("select", "*"), Q.item("id", "neq." + myID),
                Q.item("onboarded", "is.true"),
                Q.item("order", "follower_count.desc"), Q.item("limit", "20")
            ])
            for row in rows {
                users[row.id] = row
            }
            suggestedIDs = rows.map { $0.id }
        } catch {
            // ไม่สำคัญ หน้าค้นหาจะว่างไปก่อน
        }
    }

    func loadProfile(_ userID: String) async {
        do {
            let rows: [UserProfile] = try await api.select("profile_stats", [Q.item("select", "*"), Q.eq("id", userID)])
            if let profile = rows.first {
                users[userID] = profile
                followOverride[userID] = nil
            }
            let videos: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.eq("author_id", userID), Q.item("order", "pinned_at.desc.nullslast,created_at.desc")
            ])
            ingest(videos)
            profileVideoIDs[userID] = videos.map { $0.id }
        } catch let error as APIError {
            if error != .cancelled {
                toastKey = AuthService.errorKey(for: error)
            }
        } catch {
            if !(error is CancellationError) {
                toastKey = "error.generic"
            }
        }
    }

    func loadLikedAndSaved() async {
        do {
            let liked: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("liked_by_me", "is.true"), Q.item("order", "created_at.desc")
            ])
            let saved: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("saved_by_me", "is.true"), Q.item("order", "created_at.desc")
            ])
            ingest(liked + saved)
            likedIDs = liked.map { $0.id }
            savedIDs = saved.map { $0.id }
        } catch {
            // แสดงเท่าที่มี
        }
    }

    private func ingest(_ videos: [Video]) {
        for video in videos {
            videosByID[video.id] = video
            if users[video.authorID] == nil {
                users[video.authorID] = video.authorStub
            }
        }
    }

    // MARK: - Users

    func user(_ id: String) -> UserProfile? {
        users[id]
    }

    /// เก็บโปรไฟล์ย่อไว้ถ้ายังไม่เคยโหลด (เช่น คนที่ส่งข้อความมา)
    func rememberUser(_ profile: UserProfile) {
        if users[profile.id] == nil {
            users[profile.id] = profile
        }
    }

    var suggestedCreators: [UserProfile] {
        suggestedIDs.compactMap { users[$0] }
    }

    func isFollowing(_ userID: String) -> Bool {
        if let override = followOverride[userID] { return override }
        if let profile = users[userID] { return profile.followedByMe }
        return false
    }

    func followerCount(_ userID: String) -> Int {
        guard let profile = users[userID] else { return 0 }
        let server: Int = profile.followedByMe ? 1 : 0
        let local: Int = isFollowing(userID) ? 1 : 0
        return max(0, profile.followerCount - server + local)
    }

    func followingCount(_ userID: String) -> Int {
        guard let profile = users[userID] else { return 0 }
        guard userID == myID else { return profile.followingCount }
        var delta: Int = 0
        for (id, value) in followOverride {
            let server: Bool = users[id]?.followedByMe ?? false
            if value != server {
                delta += value ? 1 : -1
            }
        }
        return max(0, profile.followingCount + delta)
    }

    func totalLikes(_ userID: String) -> Int {
        users[userID]?.likeCount ?? 0
    }

    func toggleFollow(_ userID: String) {
        guard userID != myID, !userID.isEmpty else { return }
        let newValue: Bool = !isFollowing(userID)
        followOverride[userID] = newValue
        objectWillChange.send()
        Task {
            do {
                if newValue {
                    try await api.insert("follows", body: JSONBody.make(["followee_id": userID]))
                } else {
                    try await api.delete("follows", [Q.eq("follower_id", myID), Q.eq("followee_id", userID)])
                }
            } catch {
                followOverride[userID] = !newValue
                toastKey = "error.actionFailed"
            }
        }
    }

    func updateProfile(displayName: String, username: String, bio: String, avatarHue: Double) async -> String? {
        let body: Data = JSONBody.make([
            "display_name": displayName,
            "username": username.lowercased(),
            "bio": bio,
            "avatar_hue": avatarHue
        ])
        do {
            try await api.update("profiles", [Q.eq("id", myID)], body: body)
            var profile: UserProfile = me
            profile.displayName = displayName
            profile.username = username.lowercased()
            profile.bio = bio
            profile.avatarHue = avatarHue
            users[myID] = profile
            return nil
        } catch let error as APIError {
            return AuthService.errorKey(for: error)
        } catch {
            return "error.generic"
        }
    }

    /// อัปโหลดรูปโปรไฟล์ (JPEG สี่เหลี่ยมจัตุรัส) หรือ nil = ลบรูป คืน key ข้อความผิดพลาด หรือ nil ถ้าสำเร็จ
    func setAvatar(jpeg: Data?) async -> String? {
        let oldURL: String? = me.avatarURL
        do {
            var newURL: String? = nil
            if let jpeg = jpeg {
                let folder: String = myID.lowercased()
                let stamp: Int = Int(Date().timeIntervalSince1970)
                let path: String = "\(folder)/avatar-\(stamp).jpg"
                try await api.upload(bucket: "avatars", path: path, data: jpeg, contentType: "image/jpeg")
                newURL = try await api.publicURL(bucket: "avatars", path: path)
            }
            let value: Any = newURL ?? NSNull()
            try await api.rpc("set_my_avatar", body: JSONBody.make(["p_url": value]))
            var profile: UserProfile = me
            profile.avatarURL = newURL
            users[myID] = profile
            if let oldURL = oldURL, let oldPath = SupabaseAPI.storagePath(fromPublicURL: oldURL, bucket: "avatars") {
                try? await api.removeObjects(bucket: "avatars", paths: [oldPath])
            }
            return nil
        } catch let error as APIError {
            return AuthService.errorKey(for: error)
        } catch {
            return "edit.photoFailed"
        }
    }

    // MARK: - Views

    /// คลิปที่ส่งยอดวิวไปแล้วในรอบนี้ (เซิร์ฟเวอร์กันซ้ำ 1 ชั่วโมงอยู่แล้ว ตรงนี้แค่ลดการเรียกซ้ำ)
    private var viewedThisSession: [String: Date] = [:]

    func recordView(_ videoID: String) async {
        if let last = viewedThisSession[videoID], Date().timeIntervalSince(last) < 3600 { return }
        viewedThisSession[videoID] = Date()
        guard let data = try? await api.rpcData("record_view", body: JSONBody.make(["p_video": videoID])) else {
            viewedThisSession[videoID] = nil
            return
        }
        let text: String = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text == "true", var video = videosByID[videoID] {
            video.viewCount += 1
            videosByID[videoID] = video
        }
    }

    // MARK: - Share to chat

    /// คนที่เพิ่งคุยด้วย (ล่าสุดก่อน)
    func recentChatPartners() async -> [UserProfile] {
        guard let rows: [Conversation] = try? await api.select("conversations", [
            Q.item("select", "*"), Q.item("order", "last_at.desc"), Q.item("limit", "30")
        ]) else { return [] }
        return rows.map { $0.otherStub }
    }

    /// ส่งคลิปเข้าแชตของเพื่อน (สูงสุด 20 คน) ยอดแชร์ +1
    func shareVideo(_ videoID: String, to recipients: [String], note: String) async -> Bool {
        guard !recipients.isEmpty else { return false }
        do {
            try await api.rpc("share_video", body: JSONBody.make([
                "p_video": videoID,
                "p_recipients": recipients,
                "p_note": String(note.prefix(1000))
            ]))
            if var video = videosByID[videoID] {
                video.shareCount += 1
                videosByID[videoID] = video
            }
            toastKey = "share.sent"
            return true
        } catch let error as APIError {
            toastKey = AuthService.errorKey(for: error)
            return false
        } catch {
            toastKey = "error.generic"
            return false
        }
    }

    // MARK: - Pins

    var pinnedCount: Int {
        (profileVideoIDs[myID] ?? []).compactMap { videosByID[$0] }.filter { $0.pinnedAt != nil }.count
    }

    /// ปักหมุด / เลิกปักหมุดคลิปของตัวเอง (สูงสุด 3)
    func setPinned(_ videoID: String, pinned: Bool) async {
        do {
            try await api.rpc("set_pinned", body: JSONBody.make(["p_video": videoID, "p_pinned": pinned]))
            if var video = videosByID[videoID] {
                video.pinnedAt = pinned ? Date() : nil
                videosByID[videoID] = video
            }
            resortProfile(myID)
            toastKey = pinned ? "pin.done" : "pin.removed"
        } catch let error as APIError {
            toastKey = error.serverMessage.lowercased().contains("flicko_pin_limit") ? "pin.limit" : AuthService.errorKey(for: error)
        } catch {
            toastKey = "error.generic"
        }
    }

    /// เรียงคลิปในโปรไฟล์: ที่ปักหมุด (ล่าสุดก่อน) แล้วตามด้วยคลิปใหม่สุด
    private func resortProfile(_ userID: String) {
        guard let ids = profileVideoIDs[userID] else { return }
        let list: [Video] = ids.compactMap { videosByID[$0] }
        let sorted: [Video] = list.sorted { lhs, rhs in
            switch (lhs.pinnedAt, rhs.pinnedAt) {
            case let (left?, right?): return left > right
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): return lhs.createdAt > rhs.createdAt
            }
        }
        profileVideoIDs[userID] = sorted.map { $0.id }
    }

    // MARK: - Nicknames (เห็นคนเดียว)

    func loadNicknames() async {
        guard let rows: [NicknameRow] = try? await api.select("user_nicknames", [
            Q.item("select", "target_id,nickname")
        ]) else { return }
        var map: [String: String] = [:]
        for row in rows {
            map[row.targetID] = row.nickname
        }
        nicknames = map
    }

    func nickname(_ userID: String) -> String? {
        nicknames[userID]
    }

    /// ชื่อที่แสดง: ชื่อเล่นที่เราตั้ง > ชื่อที่เขาตั้ง > username
    func displayName(_ user: UserProfile) -> String {
        if user.id != myID, let nick = nicknames[user.id] {
            return nick
        }
        return user.shownName
    }

    /// ตั้ง/ลบชื่อเล่น (ช่องว่าง = ลบ)
    func setNickname(_ userID: String, _ name: String) async -> Bool {
        let cleaned: String = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        do {
            try await api.rpc("set_nickname", body: JSONBody.make(["p_target": userID, "p_nickname": cleaned]))
            nicknames[userID] = cleaned.isEmpty ? nil : cleaned
            toastKey = cleaned.isEmpty ? "nickname.cleared" : "nickname.saved"
            return true
        } catch {
            toastKey = "error.generic"
            return false
        }
    }

    // MARK: - Follow lists

    /// รายชื่อผู้ติดตาม / กำลังติดตาม (.hidden = เจ้าของปิดไว้)
    func followList(of userID: String, kind: FollowListKind) async -> FollowListState {
        do {
            let data: Data = try await api.rpcData(
                "follow_list",
                body: JSONBody.make(["p_user": userID, "p_kind": kind.rawValue])
            )
            let list: [UserProfile] = try FlexibleDate.makeDecoder().decode([UserProfile].self, from: data)
            for user in list {
                if var cached = users[user.id] {
                    // อัปเดตสถานะติดตามจากเซิร์ฟเวอร์ แต่เก็บตัวเลขที่โหลดไว้แล้ว
                    cached.followedByMe = user.followedByMe
                    users[user.id] = cached
                } else {
                    users[user.id] = user
                }
            }
            return .loaded(list)
        } catch let error as APIError {
            if error.serverMessage.lowercased().contains("flicko_list_hidden") {
                return .hidden
            }
            return error == .cancelled ? .loading : .failed
        } catch {
            return .failed
        }
    }

    /// เอาผู้ติดตามออก (เขาจะไม่ได้ติดตามเราแล้ว แต่เรายังติดตามเขาได้ตามเดิม)
    func removeFollower(_ userID: String) async -> Bool {
        do {
            try await api.rpc("remove_follower", body: JSONBody.make(["p_user": userID]))
            await loadProfile(myID)
            toastKey = "follow.removed"
            return true
        } catch {
            toastKey = "error.generic"
            return false
        }
    }

    /// ตั้งค่าให้คนอื่นดูรายชื่อของเราได้ไหม
    func setFollowPrivacy(showFollowing: Bool, showFollowers: Bool) async -> Bool {
        do {
            try await api.rpc("set_follow_privacy", body: JSONBody.make([
                "p_show_following": showFollowing,
                "p_show_followers": showFollowers
            ]))
            var profile: UserProfile = me
            profile.showFollowing = showFollowing
            profile.showFollowers = showFollowers
            users[myID] = profile
            return true
        } catch {
            toastKey = "error.generic"
            return false
        }
    }

    // MARK: - Creator stats

    /// คืน nil ถ้าโหลดไม่ได้
    func creatorStats() async -> CreatorStats? {
        do {
            let data: Data = try await api.rpcData("creator_stats", body: Data("{}".utf8))
            return try JSONDecoder().decode(CreatorStats.self, from: data)
        } catch {
            return nil
        }
    }

    // MARK: - Moderation (ผู้ดูแล)

    @Published private(set) var isAdmin: Bool = false

    func refreshAdmin() async {
        guard let data = try? await api.rpcData("is_admin", body: Data("{}".utf8)) else { return }
        let text: String = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        isAdmin = text == "true"
    }

    /// คืน nil ถ้าโหลดไม่ได้
    func moderationQueue() async -> [ModerationItem]? {
        do {
            let data: Data = try await api.rpcData("admin_report_queue", body: Data("{}".utf8))
            return try FlexibleDate.makeDecoder().decode([ModerationItem].self, from: data)
        } catch {
            return nil
        }
    }

    func resolveReport(_ reportID: String, action: String) async -> Bool {
        do {
            try await api.rpc("admin_resolve_report", body: JSONBody.make(["p_report": reportID, "p_action": action]))
            return true
        } catch let error as APIError {
            toastKey = AuthService.errorKey(for: error)
            return false
        } catch {
            toastKey = "error.generic"
            return false
        }
    }

    // MARK: - Videos

    var forYouVideos: [Video] { forYouIDs.compactMap { videosByID[$0] } }

    var followingVideos: [Video] {
        followingFeedIDs.compactMap { videosByID[$0] }.filter { isFollowing($0.authorID) }
    }

    var popularVideos: [Video] { popularIDs.compactMap { videosByID[$0] } }

    var likedVideos: [Video] { likedIDs.compactMap { videosByID[$0] } }

    var savedVideos: [Video] { savedIDs.compactMap { videosByID[$0] } }

    func videosOf(_ userID: String) -> [Video] {
        (profileVideoIDs[userID] ?? []).compactMap { videosByID[$0] }
    }

    func video(_ id: String) -> Video? {
        videosByID[id]
    }

    /// โหลดคลิปเดียว (ใช้ตอนกดจากการแจ้งเตือน)
    func fetchVideo(_ id: String) async -> Video? {
        if let cached = videosByID[id] { return cached }
        guard let rows: [Video] = try? await api.select("video_feed", [AppStore.feedSelect, Q.eq("id", id)]),
              let first = rows.first else { return nil }
        ingest([first])
        return first
    }

    func isLiked(_ videoID: String) -> Bool {
        if let override = likeOverride[videoID] { return override }
        return videosByID[videoID]?.likedByMe ?? false
    }

    func likeCount(_ video: Video) -> Int {
        let server: Int = video.likedByMe ? 1 : 0
        let local: Int = isLiked(video.id) ? 1 : 0
        return max(0, video.likeCount - server + local)
    }

    func toggleLike(_ videoID: String) {
        setLiked(videoID, !isLiked(videoID))
    }

    func setLiked(_ videoID: String, _ liked: Bool) {
        guard isLiked(videoID) != liked else { return }
        likeOverride[videoID] = liked
        objectWillChange.send()
        Task {
            do {
                if liked {
                    try await api.insert("likes", body: JSONBody.make(["video_id": videoID]))
                } else {
                    try await api.delete("likes", [Q.eq("user_id", myID), Q.eq("video_id", videoID)])
                }
            } catch {
                likeOverride[videoID] = !liked
                toastKey = "error.actionFailed"
            }
        }
    }

    func isSaved(_ videoID: String) -> Bool {
        if let override = saveOverride[videoID] { return override }
        return videosByID[videoID]?.savedByMe ?? false
    }

    func saveCount(_ video: Video) -> Int {
        let server: Int = video.savedByMe ? 1 : 0
        let local: Int = isSaved(video.id) ? 1 : 0
        return max(0, video.saveCount - server + local)
    }

    func toggleSave(_ videoID: String) {
        let saved: Bool = !isSaved(videoID)
        saveOverride[videoID] = saved
        objectWillChange.send()
        Task {
            do {
                if saved {
                    try await api.insert("saves", body: JSONBody.make(["video_id": videoID]))
                } else {
                    try await api.delete("saves", [Q.eq("user_id", myID), Q.eq("video_id", videoID)])
                }
            } catch {
                saveOverride[videoID] = !saved
                toastKey = "error.actionFailed"
            }
        }
    }

    // MARK: - Comments

    func loadComments(_ videoID: String) async {
        do {
            let rows: [Comment] = try await api.select("comment_feed", [
                Q.item("select", "*"), Q.eq("video_id", videoID), Q.item("order", "created_at.asc")
            ])
            for row in rows where users[row.authorID] == nil {
                users[row.authorID] = row.authorStub
            }
            commentsByVideo[videoID] = rows
            commentCountDelta[videoID] = nil
            for row in rows {
                commentLikeOverride[row.id] = nil
            }
            if var video = videosByID[videoID] {
                video.commentCount = rows.count
                videosByID[videoID] = video
            }
        } catch let error as APIError {
            if error != .cancelled {
                toastKey = AuthService.errorKey(for: error)
            }
        } catch {
            if !(error is CancellationError) {
                toastKey = "error.generic"
            }
        }
    }

    func commentCount(_ video: Video) -> Int {
        video.commentCount + (commentCountDelta[video.id] ?? 0)
    }

    /// คอมเมนต์หลัก: ของฉันใหม่สุดก่อน แล้วเรียงตามยอดไลก์
    func topLevelComments(for videoID: String) -> [Comment] {
        let top: [Comment] = (commentsByVideo[videoID] ?? []).filter { $0.parentID == nil }
        let mine: [Comment] = top.filter { $0.authorID == myID }.sorted { $0.createdAt > $1.createdAt }
        let others: [Comment] = top.filter { $0.authorID != myID }.sorted { commentLikeCount($0) > commentLikeCount($1) }
        return mine + others
    }

    func replies(to commentID: String, videoID: String) -> [Comment] {
        let all: [Comment] = commentsByVideo[videoID] ?? []
        return all.filter { $0.parentID == commentID }.sorted { $0.createdAt < $1.createdAt }
    }

    func addComment(videoID: String, text: String, parentID: String?) async -> Bool {
        let trimmed: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var payload: [String: Any] = ["video_id": videoID, "text": String(trimmed.prefix(500))]
        if let parentID = parentID {
            payload["parent_id"] = parentID
        }
        do {
            try await api.insert("comments", body: JSONBody.make(payload))
            commentCountDelta[videoID] = (commentCountDelta[videoID] ?? 0) + 1
            await loadComments(videoID)
            return true
        } catch {
            toastKey = "error.actionFailed"
            return false
        }
    }

    func isCommentLiked(_ comment: Comment) -> Bool {
        commentLikeOverride[comment.id] ?? comment.likedByMe
    }

    func commentLikeCount(_ comment: Comment) -> Int {
        let server: Int = comment.likedByMe ? 1 : 0
        let local: Int = isCommentLiked(comment) ? 1 : 0
        return max(0, comment.likeCount - server + local)
    }

    func toggleCommentLike(_ comment: Comment) {
        let liked: Bool = !isCommentLiked(comment)
        commentLikeOverride[comment.id] = liked
        objectWillChange.send()
        let commentID: String = comment.id
        Task {
            do {
                if liked {
                    try await api.insert("comment_likes", body: JSONBody.make(["comment_id": commentID]))
                } else {
                    try await api.delete("comment_likes", [Q.eq("user_id", myID), Q.eq("comment_id", commentID)])
                }
            } catch {
                commentLikeOverride[commentID] = !liked
                toastKey = "error.actionFailed"
            }
        }
    }

    // MARK: - Posting (เฟส 3)

    enum PostStage: Equatable {
        case uploadingVideo
        case uploadingCover
        case publishing
    }

    /// อัปโหลดคลิป (ไฟล์ mp4 ที่บีบแล้ว) + รูปปก แล้วสร้างแถวใน videos
    func postVideo(fileURL: URL, cover: Data?, caption: String, sound: SoundChoice? = nil, onStage: (PostStage) -> Void) async throws {
        guard !myID.isEmpty else { throw APIError.notSignedIn }
        let folder: String = myID.lowercased()
        let name: String = UUID().uuidString.lowercased()
        let videoPath: String = "\(folder)/\(name).mp4"
        let coverPath: String = "\(folder)/\(name).jpg"

        onStage(.uploadingVideo)
        let videoData: Data = try Data(contentsOf: fileURL)
        try await api.upload(bucket: "videos", path: videoPath, data: videoData, contentType: "video/mp4")
        let videoURL: String = try await api.publicURL(bucket: "videos", path: videoPath)

        var coverURL: String? = nil
        if let cover = cover {
            onStage(.uploadingCover)
            try await api.upload(bucket: "videos", path: coverPath, data: cover, contentType: "image/jpeg")
            coverURL = try await api.publicURL(bucket: "videos", path: coverPath)
        }

        onStage(.publishing)
        var row: [String: Any] = [
            "author_id": myID,
            "video_url": videoURL,
            "caption": String(caption.prefix(2200)),
            "sound_title": sound?.title ?? "original sound",
            "sound_artist": sound?.artist ?? me.username,
            "sound_hue": sound?.hue ?? Double.random(in: 0.0..<1.0)
        ]
        if let coverURL = coverURL {
            row["thumbnail_url"] = coverURL
        }
        if let soundID = sound?.soundID {
            // เซิร์ฟเวอร์ใช้ชื่อเพลงของต้นฉบับให้เอง
            row["sound_id"] = soundID
        }
        do {
            try await api.insert("videos", body: JSONBody.make(row))
        } catch {
            // สร้างแถวไม่สำเร็จ: ลบไฟล์ที่อัปไปแล้วทิ้ง
            try? await api.removeObjects(bucket: "videos", paths: [videoPath, coverPath])
            throw error
        }
        await refreshFeeds()
        await loadProfile(myID)
    }

    func deleteVideo(_ video: Video) async -> Bool {
        do {
            try await api.delete("videos", [Q.eq("id", video.id), Q.eq("author_id", myID)])
            var paths: [String] = []
            if let path = SupabaseAPI.storagePath(fromPublicURL: video.videoURL, bucket: "videos") {
                paths.append(path)
            }
            if let thumb = video.thumbnailName, let path = SupabaseAPI.storagePath(fromPublicURL: thumb, bucket: "videos") {
                paths.append(path)
            }
            try? await api.removeObjects(bucket: "videos", paths: paths)
            removeVideoLocally(video.id)
            toastKey = "safety.deleted"
            return true
        } catch {
            toastKey = "error.actionFailed"
            return false
        }
    }

    // MARK: - Safety (เฟส 3)

    static let reportReasons: [String] = ["spam", "nudity", "violence", "harassment", "hate", "minor_safety", "self_harm", "other"]

    func report(videoID: String?, userID: String?, commentID: String?, reason: String, details: String) async -> Bool {
        var row: [String: Any] = ["reason": reason, "details": String(details.prefix(500))]
        if let videoID = videoID { row["video_id"] = videoID }
        if let userID = userID { row["reported_user_id"] = userID }
        if let commentID = commentID { row["comment_id"] = commentID }
        do {
            try await api.insert("reports", body: JSONBody.make(row))
            toastKey = "safety.reportThanks"
            return true
        } catch {
            toastKey = "error.actionFailed"
            return false
        }
    }

    func hideVideo(_ videoID: String) async {
        removeVideoLocally(videoID)
        do {
            try await api.insert("hidden_videos", body: JSONBody.make(["video_id": videoID]))
            toastKey = "safety.hidden"
        } catch {
            toastKey = "error.actionFailed"
        }
    }

    func isBlocked(_ userID: String) -> Bool {
        users[userID]?.blockedByMe ?? false
    }

    func setBlocked(_ userID: String, _ blocked: Bool) async -> Bool {
        guard userID != myID, !userID.isEmpty else { return false }
        do {
            if blocked {
                try await api.insert("blocks", body: JSONBody.make(["blocked_id": userID]))
                // เลิกติดตามกันอัตโนมัติ
                try? await api.delete("follows", [Q.eq("follower_id", myID), Q.eq("followee_id", userID)])
                toastKey = "safety.blocked"
            } else {
                try await api.delete("blocks", [Q.eq("blocker_id", myID), Q.eq("blocked_id", userID)])
                toastKey = "safety.unblocked"
            }
            followOverride[userID] = nil
            if var profile = users[userID] {
                profile.blockedByMe = blocked
                if blocked { profile.followedByMe = false }
                users[userID] = profile
            }
            if blocked {
                let theirVideos: [String] = videosByID.values.filter { $0.authorID == userID }.map { $0.id }
                for id in theirVideos {
                    removeVideoLocally(id)
                }
                profileVideoIDs[userID] = []
            }
            await refreshFeeds()
            return true
        } catch {
            toastKey = "error.actionFailed"
            return false
        }
    }

    private func removeVideoLocally(_ videoID: String) {
        forYouIDs.removeAll { $0 == videoID }
        followingFeedIDs.removeAll { $0 == videoID }
        popularIDs.removeAll { $0 == videoID }
        likedIDs.removeAll { $0 == videoID }
        savedIDs.removeAll { $0 == videoID }
        for (owner, ids) in profileVideoIDs where ids.contains(videoID) {
            profileVideoIDs[owner] = ids.filter { $0 != videoID }
        }
        videosByID[videoID] = nil
    }

    // MARK: - Discover

    func hashtagStats() -> [HashtagStat] {
        var counts: [String: Int] = [:]
        var views: [String: Int] = [:]
        for video in videosByID.values {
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

    /// คลิปทั้งหมดที่มี #แท็ก นี้ (กรองซ้ำในเครื่องให้ตรงทั้งคำ)
    func videos(withTag tag: String) async -> [Video] {
        let safe: String = Q.sanitize(tag.lowercased())
        guard !safe.isEmpty else { return [] }
        do {
            let found: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("caption", "ilike.*#\(safe)*"),
                Q.item("order", "view_count.desc"), Q.item("limit", "90")
            ])
            let exact: [Video] = found.filter { AppStore.hashtags(in: $0.caption).contains(safe) }
            ingest(exact)
            return exact
        } catch let error as APIError {
            if error != .cancelled {
                toastKey = AuthService.errorKey(for: error)
            }
            return []
        } catch {
            return []
        }
    }

    /// คลิปทั้งหมดที่ใช้เพลง/เสียงเดียวกัน
    func videos(withSoundID soundID: String) async -> [Video] {
        do {
            let found: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect,
                Q.eq("sound_id", soundID),
                Q.item("order", "view_count.desc"), Q.item("limit", "90")
            ])
            ingest(found)
            return found
        } catch let error as APIError {
            if error != .cancelled {
                toastKey = AuthService.errorKey(for: error)
            }
            return []
        } catch {
            return []
        }
    }

    struct SearchResults {
        var users: [UserProfile] = []
        var hashtags: [HashtagStat] = []
        var videos: [Video] = []

        var isEmpty: Bool { users.isEmpty && hashtags.isEmpty && videos.isEmpty }
    }

    func search(_ query: String) async -> SearchResults {
        var text: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while text.hasPrefix("#") || text.hasPrefix("@") {
            text.removeFirst()
        }
        let safe: String = Q.sanitize(text)
        guard !safe.isEmpty else { return SearchResults() }
        var results = SearchResults()
        do {
            let foundUsers: [UserProfile] = try await api.select("profile_stats", [
                Q.item("select", "*"),
                Q.item("or", "(username.ilike.*\(safe)*,display_name.ilike.*\(safe)*)"),
                Q.item("onboarded", "is.true"),
                Q.item("limit", "20")
            ])
            for profile in foundUsers {
                users[profile.id] = profile
            }
            results.users = foundUsers
            let foundVideos: [Video] = try await api.select("video_feed", [
                AppStore.feedSelect, Q.item("caption", "ilike.*\(safe)*"),
                Q.item("order", "view_count.desc"), Q.item("limit", "30")
            ])
            ingest(foundVideos)
            results.videos = foundVideos
        } catch let error as APIError {
            if error != .cancelled {
                toastKey = AuthService.errorKey(for: error)
            }
        } catch {
            // ยกเลิกเพราะพิมพ์ต่อ: ไม่ต้องแจ้ง
        }
        results.hashtags = hashtagStats().filter { $0.tag.contains(safe) }
        return results
    }
}
