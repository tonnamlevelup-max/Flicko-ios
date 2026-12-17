import Foundation

// หมายเหตุ: ทุกโมเดลที่ Codable ใช้ decodeIfPresent กับฟิลด์ที่ไม่ใช่ id
// เพื่อให้เพิ่มคอลัมน์ใหม่ในฐานข้อมูลได้โดยแอปเวอร์ชันเก่าไม่พัง

struct UserProfile: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var username: String
    var displayName: String
    var bio: String
    var avatarHue: Double
    var avatarURL: String?
    var followerCount: Int
    var followingCount: Int
    var likeCount: Int
    var isVerified: Bool
    var onboarded: Bool
    var followedByMe: Bool
    var blockedByMe: Bool
    /// ให้คนอื่นดูรายชื่อ กำลังติดตาม / ผู้ติดตาม ได้ไหม
    var showFollowing: Bool = true
    var showFollowers: Bool = true

    init(
        id: String,
        username: String,
        displayName: String,
        bio: String = "",
        avatarHue: Double = 0.6,
        avatarURL: String? = nil,
        followerCount: Int = 0,
        followingCount: Int = 0,
        likeCount: Int = 0,
        isVerified: Bool = false,
        onboarded: Bool = true,
        followedByMe: Bool = false,
        blockedByMe: Bool = false
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.bio = bio
        self.avatarHue = avatarHue
        self.avatarURL = avatarURL
        self.followerCount = followerCount
        self.followingCount = followingCount
        self.likeCount = likeCount
        self.isVerified = isVerified
        self.onboarded = onboarded
        self.followedByMe = followedByMe
        self.blockedByMe = blockedByMe
    }

    enum CodingKeys: String, CodingKey {
        case id, username, bio
        case displayName = "display_name"
        case avatarHue = "avatar_hue"
        case avatarURL = "avatar_url"
        case followerCount = "follower_count"
        case followingCount = "following_count"
        case likeCount = "like_count"
        case isVerified = "is_verified"
        case onboarded
        case followedByMe = "followed_by_me"
        case blockedByMe = "blocked_by_me"
        case showFollowing = "show_following"
        case showFollowers = "show_followers"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? "user"
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        bio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        avatarHue = try c.decodeIfPresent(Double.self, forKey: .avatarHue) ?? 0.6
        avatarURL = try c.decodeIfPresent(String.self, forKey: .avatarURL)
        followerCount = try c.decodeIfPresent(Int.self, forKey: .followerCount) ?? 0
        followingCount = try c.decodeIfPresent(Int.self, forKey: .followingCount) ?? 0
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        isVerified = try c.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? true
        followedByMe = try c.decodeIfPresent(Bool.self, forKey: .followedByMe) ?? false
        blockedByMe = try c.decodeIfPresent(Bool.self, forKey: .blockedByMe) ?? false
        showFollowing = try c.decodeIfPresent(Bool.self, forKey: .showFollowing) ?? true
        showFollowers = try c.decodeIfPresent(Bool.self, forKey: .showFollowers) ?? true
    }

    /// ชื่อที่แสดง ถ้าว่างใช้ username
    var shownName: String {
        displayName.isEmpty ? username : displayName
    }
}

struct Video: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var authorID: String
    /// "bundle://clip1.mp4" = ไฟล์ในแอป, หรือ https://... = ไฟล์จาก Storage (เฟส 3)
    var videoURL: String
    /// ชื่อรูปใน Assets หรือ URL รูปปก
    var thumbnailName: String?
    var caption: String
    var soundTitle: String
    var soundArtist: String
    var soundHue: Double
    var likeCount: Int
    var saveCount: Int
    var shareCount: Int
    var viewCount: Int
    var commentCount: Int
    var likedByMe: Bool
    var savedByMe: Bool
    var followingAuthor: Bool
    var createdAt: Date

    // ข้อมูลผู้โพสต์ที่มากับแถวของ video_feed
    var authorUsername: String
    var authorDisplayName: String
    var authorAvatarHue: Double
    var authorAvatarURL: String?
    var authorIsVerified: Bool
    /// กลุ่มเสียง: เสียงต้นฉบับ = id ของคลิปนั้น / ใช้เสียงคนอื่น = id ของคลิปต้นฉบับ
    var soundID: String? = nil
    /// ปักหมุดไว้บนโปรไฟล์ (สูงสุด 3 คลิป)
    var pinnedAt: Date? = nil

    enum CodingKeys: String, CodingKey {
        case id, caption
        case authorID = "author_id"
        case videoURL = "video_url"
        case thumbnailName = "thumbnail_url"
        case soundTitle = "sound_title"
        case soundArtist = "sound_artist"
        case soundHue = "sound_hue"
        case likeCount = "like_count"
        case saveCount = "save_count"
        case shareCount = "share_count"
        case viewCount = "view_count"
        case commentCount = "comment_count"
        case likedByMe = "liked_by_me"
        case savedByMe = "saved_by_me"
        case followingAuthor = "following_author"
        case createdAt = "created_at"
        case authorUsername = "author_username"
        case authorDisplayName = "author_display_name"
        case authorAvatarHue = "author_avatar_hue"
        case authorAvatarURL = "author_avatar_url"
        case authorIsVerified = "author_is_verified"
        case soundID = "sound_id"
        case pinnedAt = "pinned_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        authorID = try c.decodeIfPresent(String.self, forKey: .authorID) ?? ""
        videoURL = try c.decodeIfPresent(String.self, forKey: .videoURL) ?? ""
        thumbnailName = try c.decodeIfPresent(String.self, forKey: .thumbnailName)
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        soundTitle = try c.decodeIfPresent(String.self, forKey: .soundTitle) ?? "original sound"
        soundArtist = try c.decodeIfPresent(String.self, forKey: .soundArtist) ?? ""
        soundHue = try c.decodeIfPresent(Double.self, forKey: .soundHue) ?? 0.1
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        saveCount = try c.decodeIfPresent(Int.self, forKey: .saveCount) ?? 0
        shareCount = try c.decodeIfPresent(Int.self, forKey: .shareCount) ?? 0
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        commentCount = try c.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        likedByMe = try c.decodeIfPresent(Bool.self, forKey: .likedByMe) ?? false
        savedByMe = try c.decodeIfPresent(Bool.self, forKey: .savedByMe) ?? false
        followingAuthor = try c.decodeIfPresent(Bool.self, forKey: .followingAuthor) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        authorUsername = try c.decodeIfPresent(String.self, forKey: .authorUsername) ?? ""
        authorDisplayName = try c.decodeIfPresent(String.self, forKey: .authorDisplayName) ?? ""
        authorAvatarHue = try c.decodeIfPresent(Double.self, forKey: .authorAvatarHue) ?? 0.6
        authorAvatarURL = try c.decodeIfPresent(String.self, forKey: .authorAvatarURL)
        authorIsVerified = try c.decodeIfPresent(Bool.self, forKey: .authorIsVerified) ?? false
        soundID = try c.decodeIfPresent(String.self, forKey: .soundID)
        pinnedAt = try c.decodeIfPresent(Date.self, forKey: .pinnedAt)
    }

    /// รหัสกลุ่มเสียง (คลิปเก่าที่ยังไม่มี sound_id = เสียงของตัวเอง)
    var soundKey: String {
        soundID ?? id
    }

    var soundDisplayTitle: String {
        soundArtist.isEmpty ? soundTitle : "\(soundTitle) · \(soundArtist)"
    }

    /// โปรไฟล์ย่อของผู้โพสต์ (ใช้เติม cache ถ้ายังไม่เคยโหลดโปรไฟล์เต็ม)
    var authorStub: UserProfile {
        UserProfile(
            id: authorID,
            username: authorUsername,
            displayName: authorDisplayName,
            avatarHue: authorAvatarHue,
            avatarURL: authorAvatarURL,
            isVerified: authorIsVerified,
            followedByMe: followingAuthor
        )
    }

    var playableURL: URL? {
        let prefix = "bundle://"
        if videoURL.hasPrefix(prefix) {
            let fileName: String = String(videoURL.dropFirst(prefix.count))
            let base: String = (fileName as NSString).deletingPathExtension
            let ext: String = (fileName as NSString).pathExtension
            return Bundle.main.url(forResource: base, withExtension: ext.isEmpty ? "mp4" : ext)
        }
        return URL(string: videoURL)
    }
}

struct Comment: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var videoID: String
    var authorID: String
    var parentID: String?
    var text: String
    var likeCount: Int
    var likedByMe: Bool
    var createdAt: Date
    var authorUsername: String
    var authorDisplayName: String
    var authorAvatarHue: Double
    var authorAvatarURL: String?

    enum CodingKeys: String, CodingKey {
        case id, text
        case videoID = "video_id"
        case authorID = "author_id"
        case parentID = "parent_id"
        case likeCount = "like_count"
        case likedByMe = "liked_by_me"
        case createdAt = "created_at"
        case authorUsername = "author_username"
        case authorDisplayName = "author_display_name"
        case authorAvatarHue = "author_avatar_hue"
        case authorAvatarURL = "author_avatar_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID) ?? ""
        authorID = try c.decodeIfPresent(String.self, forKey: .authorID) ?? ""
        parentID = try c.decodeIfPresent(String.self, forKey: .parentID)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        likedByMe = try c.decodeIfPresent(Bool.self, forKey: .likedByMe) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        authorUsername = try c.decodeIfPresent(String.self, forKey: .authorUsername) ?? ""
        authorDisplayName = try c.decodeIfPresent(String.self, forKey: .authorDisplayName) ?? ""
        authorAvatarHue = try c.decodeIfPresent(Double.self, forKey: .authorAvatarHue) ?? 0.6
        authorAvatarURL = try c.decodeIfPresent(String.self, forKey: .authorAvatarURL)
    }

    var authorStub: UserProfile {
        UserProfile(id: authorID, username: authorUsername, displayName: authorDisplayName, avatarHue: authorAvatarHue, avatarURL: authorAvatarURL)
    }
}

struct HashtagStat: Identifiable, Hashable {
    let tag: String
    let videoCount: Int
    let viewCount: Int
    var id: String { tag }
}

// MARK: - Inbox (เฟส 4)

struct AppNotification: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var type: String
    var actorID: String
    var videoID: String?
    var commentID: String?
    var createdAt: Date
    var readAt: Date?
    var actorUsername: String
    var actorDisplayName: String
    var actorAvatarHue: Double
    var actorAvatarURL: String?
    var videoThumbnailURL: String?
    var commentText: String?
    var followingActor: Bool

    enum CodingKeys: String, CodingKey {
        case id, type
        case actorID = "actor_id"
        case videoID = "video_id"
        case commentID = "comment_id"
        case createdAt = "created_at"
        case readAt = "read_at"
        case actorUsername = "actor_username"
        case actorDisplayName = "actor_display_name"
        case actorAvatarHue = "actor_avatar_hue"
        case actorAvatarURL = "actor_avatar_url"
        case videoThumbnailURL = "video_thumbnail_url"
        case commentText = "comment_text"
        case followingActor = "following_actor"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "like"
        actorID = try c.decodeIfPresent(String.self, forKey: .actorID) ?? ""
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID)
        commentID = try c.decodeIfPresent(String.self, forKey: .commentID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        readAt = try c.decodeIfPresent(Date.self, forKey: .readAt)
        actorUsername = try c.decodeIfPresent(String.self, forKey: .actorUsername) ?? ""
        actorDisplayName = try c.decodeIfPresent(String.self, forKey: .actorDisplayName) ?? ""
        actorAvatarHue = try c.decodeIfPresent(Double.self, forKey: .actorAvatarHue) ?? 0.6
        actorAvatarURL = try c.decodeIfPresent(String.self, forKey: .actorAvatarURL)
        videoThumbnailURL = try c.decodeIfPresent(String.self, forKey: .videoThumbnailURL)
        commentText = try c.decodeIfPresent(String.self, forKey: .commentText)
        followingActor = try c.decodeIfPresent(Bool.self, forKey: .followingActor) ?? false
    }

    var actorStub: UserProfile {
        UserProfile(id: actorID, username: actorUsername, displayName: actorDisplayName, avatarHue: actorAvatarHue, avatarURL: actorAvatarURL, followedByMe: followingActor)
    }
}

struct Conversation: Identifiable, Codable, Equatable, Hashable {
    var otherID: String
    var lastBody: String
    var lastSenderID: String
    var lastAt: Date
    var otherUsername: String
    var otherDisplayName: String
    var otherAvatarHue: Double
    var otherAvatarURL: String?
    var unreadCount: Int

    var id: String { otherID }

    enum CodingKeys: String, CodingKey {
        case otherID = "other_id"
        case lastBody = "last_body"
        case lastSenderID = "last_sender_id"
        case lastAt = "last_at"
        case otherUsername = "other_username"
        case otherDisplayName = "other_display_name"
        case otherAvatarHue = "other_avatar_hue"
        case otherAvatarURL = "other_avatar_url"
        case unreadCount = "unread_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        otherID = try c.decode(String.self, forKey: .otherID)
        lastBody = try c.decodeIfPresent(String.self, forKey: .lastBody) ?? ""
        lastSenderID = try c.decodeIfPresent(String.self, forKey: .lastSenderID) ?? ""
        lastAt = try c.decodeIfPresent(Date.self, forKey: .lastAt) ?? Date()
        otherUsername = try c.decodeIfPresent(String.self, forKey: .otherUsername) ?? ""
        otherDisplayName = try c.decodeIfPresent(String.self, forKey: .otherDisplayName) ?? ""
        otherAvatarHue = try c.decodeIfPresent(Double.self, forKey: .otherAvatarHue) ?? 0.6
        otherAvatarURL = try c.decodeIfPresent(String.self, forKey: .otherAvatarURL)
        unreadCount = try c.decodeIfPresent(Int.self, forKey: .unreadCount) ?? 0
    }

    var otherStub: UserProfile {
        UserProfile(id: otherID, username: otherUsername, displayName: otherDisplayName, avatarHue: otherAvatarHue, avatarURL: otherAvatarURL)
    }
}

struct ChatMessage: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var senderID: String
    var recipientID: String
    var body: String
    var createdAt: Date
    var readAt: Date?
    /// ข้อความที่กำลังส่ง (ยังไม่ถึงเซิร์ฟเวอร์)
    var isPending: Bool
    /// อีโมจิที่ผู้รับกดให้ข้อความนี้
    var reaction: String? = nil
    /// คลิปที่แชร์มาในแชต
    var videoID: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, body, reaction
        case videoID = "video_id"
        case senderID = "sender_id"
        case recipientID = "recipient_id"
        case createdAt = "created_at"
        case readAt = "read_at"
    }

    init(id: String, senderID: String, recipientID: String, body: String, createdAt: Date, readAt: Date?, isPending: Bool) {
        self.id = id
        self.senderID = senderID
        self.recipientID = recipientID
        self.body = body
        self.createdAt = createdAt
        self.readAt = readAt
        self.isPending = isPending
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        senderID = try c.decodeIfPresent(String.self, forKey: .senderID) ?? ""
        recipientID = try c.decodeIfPresent(String.self, forKey: .recipientID) ?? ""
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        readAt = try c.decodeIfPresent(Date.self, forKey: .readAt)
        reaction = try c.decodeIfPresent(String.self, forKey: .reaction)
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID)
        isPending = false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(senderID, forKey: .senderID)
        try c.encode(recipientID, forKey: .recipientID)
        try c.encode(body, forKey: .body)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(readAt, forKey: .readAt)
        try c.encodeIfPresent(reaction, forKey: .reaction)
        try c.encodeIfPresent(videoID, forKey: .videoID)
    }
}

/// สติกเกอร์อีโมจิ: ข้อความที่มีแต่อีโมจิ 1–3 ตัว แสดงตัวใหญ่
enum EmojiSticker {
    static let commentPicks: [String] = ["❤️", "😂", "😍", "🔥", "👏", "😮", "😢", "🙏"]
    static let reactions: [String] = ["❤️", "😂", "😮", "😢", "🔥", "👍"]

    static func isSticker(_ text: String) -> Bool {
        let trimmed: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 3 else { return false }
        return trimmed.allSatisfy { character in
            guard let first = character.unicodeScalars.first else { return false }
            return first.properties.isEmojiPresentation
                || (first.properties.isEmoji && character.unicodeScalars.count > 1)
        }
    }
}

/// แถวจากตาราง user_nicknames
struct NicknameRow: Decodable {
    let targetID: String
    let nickname: String

    enum CodingKeys: String, CodingKey {
        case targetID = "target_id"
        case nickname
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetID = try c.decode(String.self, forKey: .targetID)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname) ?? ""
    }
}

/// ห้องแชตกลุ่มในรายการข้อความ
struct GroupConversation: Identifiable, Codable, Equatable, Hashable {
    var groupID: String
    var name: String
    var ownerID: String?
    var memberCount: Int
    var lastBody: String
    var lastSenderID: String
    var lastSenderUsername: String
    var lastAt: Date
    var unreadCount: Int

    var id: String { groupID }

    enum CodingKeys: String, CodingKey {
        case name
        case groupID = "group_id"
        case ownerID = "owner_id"
        case memberCount = "member_count"
        case lastBody = "last_body"
        case lastSenderID = "last_sender_id"
        case lastSenderUsername = "last_sender_username"
        case lastAt = "last_at"
        case unreadCount = "unread_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groupID = try c.decode(String.self, forKey: .groupID)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        ownerID = try c.decodeIfPresent(String.self, forKey: .ownerID)
        memberCount = try c.decodeIfPresent(Int.self, forKey: .memberCount) ?? 0
        lastBody = try c.decodeIfPresent(String.self, forKey: .lastBody) ?? ""
        lastSenderID = try c.decodeIfPresent(String.self, forKey: .lastSenderID) ?? ""
        lastSenderUsername = try c.decodeIfPresent(String.self, forKey: .lastSenderUsername) ?? ""
        lastAt = try c.decodeIfPresent(Date.self, forKey: .lastAt) ?? Date()
        unreadCount = try c.decodeIfPresent(Int.self, forKey: .unreadCount) ?? 0
    }
}

/// ข้อความในแชตกลุ่ม (มากับชื่อ/รูปคนส่ง)
struct GroupMessage: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var groupID: String
    var senderID: String
    var body: String
    var videoID: String?
    var createdAt: Date
    var senderUsername: String
    var senderDisplayName: String
    var senderAvatarHue: Double
    var senderAvatarURL: String?
    var isPending: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, body
        case groupID = "group_id"
        case senderID = "sender_id"
        case videoID = "video_id"
        case createdAt = "created_at"
        case senderUsername = "sender_username"
        case senderDisplayName = "sender_display_name"
        case senderAvatarHue = "sender_avatar_hue"
        case senderAvatarURL = "sender_avatar_url"
    }

    init(id: String, groupID: String, sender: UserProfile, body: String) {
        self.id = id
        self.groupID = groupID
        self.senderID = sender.id
        self.body = body
        self.videoID = nil
        self.createdAt = Date()
        self.senderUsername = sender.username
        self.senderDisplayName = sender.displayName
        self.senderAvatarHue = sender.avatarHue
        self.senderAvatarURL = sender.avatarURL
        self.isPending = true
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        groupID = try c.decodeIfPresent(String.self, forKey: .groupID) ?? ""
        senderID = try c.decodeIfPresent(String.self, forKey: .senderID) ?? ""
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        senderUsername = try c.decodeIfPresent(String.self, forKey: .senderUsername) ?? ""
        senderDisplayName = try c.decodeIfPresent(String.self, forKey: .senderDisplayName) ?? ""
        senderAvatarHue = try c.decodeIfPresent(Double.self, forKey: .senderAvatarHue) ?? 0.6
        senderAvatarURL = try c.decodeIfPresent(String.self, forKey: .senderAvatarURL)
        isPending = false
    }

    var senderStub: UserProfile {
        UserProfile(id: senderID, username: senderUsername, displayName: senderDisplayName, avatarHue: senderAvatarHue, avatarURL: senderAvatarURL)
    }

    /// ทำเป็น ChatMessage เพื่อใช้ ChatBubble ตัวเดิม
    var asChatMessage: ChatMessage {
        var message = ChatMessage(id: id, senderID: senderID, recipientID: groupID, body: body, createdAt: createdAt, readAt: nil, isPending: isPending)
        message.videoID = videoID
        return message
    }
}
