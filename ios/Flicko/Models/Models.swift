import Foundation

// หมายเหตุ: ทุกโมเดลที่ Codable ใช้ decodeIfPresent กับฟิลด์ที่ไม่ใช่ id
// เพื่อให้เพิ่มฟิลด์ใหม่ในอนาคตได้โดยข้อมูลเก่าไม่พัง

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
        isVerified: Bool = false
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
    }

    enum CodingKeys: String, CodingKey {
        case id, username, displayName, bio, avatarHue, avatarURL
        case followerCount, followingCount, likeCount, isVerified
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? "user"
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "User"
        bio = try c.decodeIfPresent(String.self, forKey: .bio) ?? ""
        avatarHue = try c.decodeIfPresent(Double.self, forKey: .avatarHue) ?? 0.6
        avatarURL = try c.decodeIfPresent(String.self, forKey: .avatarURL)
        followerCount = try c.decodeIfPresent(Int.self, forKey: .followerCount) ?? 0
        followingCount = try c.decodeIfPresent(Int.self, forKey: .followingCount) ?? 0
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        isVerified = try c.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
    }
}

struct Sound: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var artist: String
    var coverHue: Double

    init(id: String, title: String, artist: String, coverHue: Double = 0.1) {
        self.id = id
        self.title = title
        self.artist = artist
        self.coverHue = coverHue
    }

    enum CodingKeys: String, CodingKey {
        case id, title, artist, coverHue
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        coverHue = try c.decodeIfPresent(Double.self, forKey: .coverHue) ?? 0.1
    }

    var displayTitle: String {
        artist.isEmpty ? title : "\(title) · \(artist)"
    }
}

struct Video: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var authorID: String
    /// "bundle://clip1.mp4" = ไฟล์ในแอป, หรือ https://... = ไฟล์จาก backend (เฟส 2)
    var videoURL: String
    /// ชื่อรูปใน Assets (เฟส 1) หรือ URL รูปปก (เฟส 2)
    var thumbnailName: String?
    var caption: String
    var soundID: String
    var likeCount: Int
    var saveCount: Int
    var shareCount: Int
    var viewCount: Int
    var createdAt: Date

    init(
        id: String,
        authorID: String,
        videoURL: String,
        thumbnailName: String?,
        caption: String,
        soundID: String,
        likeCount: Int,
        saveCount: Int,
        shareCount: Int,
        viewCount: Int,
        createdAt: Date
    ) {
        self.id = id
        self.authorID = authorID
        self.videoURL = videoURL
        self.thumbnailName = thumbnailName
        self.caption = caption
        self.soundID = soundID
        self.likeCount = likeCount
        self.saveCount = saveCount
        self.shareCount = shareCount
        self.viewCount = viewCount
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, authorID, videoURL, thumbnailName, caption, soundID
        case likeCount, saveCount, shareCount, viewCount, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        authorID = try c.decodeIfPresent(String.self, forKey: .authorID) ?? ""
        videoURL = try c.decodeIfPresent(String.self, forKey: .videoURL) ?? ""
        thumbnailName = try c.decodeIfPresent(String.self, forKey: .thumbnailName)
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? ""
        soundID = try c.decodeIfPresent(String.self, forKey: .soundID) ?? ""
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        saveCount = try c.decodeIfPresent(Int.self, forKey: .saveCount) ?? 0
        shareCount = try c.decodeIfPresent(Int.self, forKey: .shareCount) ?? 0
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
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
    var text: String
    var likeCount: Int
    var createdAt: Date
    /// nil = คอมเมนต์หลัก, มีค่า = ตอบกลับคอมเมนต์นั้น
    var parentID: String?

    init(id: String, videoID: String, authorID: String, text: String, likeCount: Int, createdAt: Date, parentID: String?) {
        self.id = id
        self.videoID = videoID
        self.authorID = authorID
        self.text = text
        self.likeCount = likeCount
        self.createdAt = createdAt
        self.parentID = parentID
    }

    enum CodingKeys: String, CodingKey {
        case id, videoID, authorID, text, likeCount, createdAt, parentID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        videoID = try c.decodeIfPresent(String.self, forKey: .videoID) ?? ""
        authorID = try c.decodeIfPresent(String.self, forKey: .authorID) ?? ""
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        parentID = try c.decodeIfPresent(String.self, forKey: .parentID)
    }
}

struct HashtagStat: Identifiable, Hashable {
    let tag: String
    let videoCount: Int
    let viewCount: Int
    var id: String { tag }
}

/// สถานะที่เก็บในเครื่อง (ไลก์ บันทึก ติดตาม โปรไฟล์ของฉัน คอมเมนต์ที่ฉันเขียน)
struct LocalState: Codable, Equatable {
    var me: UserProfile
    var likedVideoIDs: Set<String>
    var savedVideoIDs: Set<String>
    var followingIDs: Set<String>
    var likedCommentIDs: Set<String>
    var myComments: [Comment]

    init(
        me: UserProfile,
        likedVideoIDs: Set<String> = [],
        savedVideoIDs: Set<String> = [],
        followingIDs: Set<String> = [],
        likedCommentIDs: Set<String> = [],
        myComments: [Comment] = []
    ) {
        self.me = me
        self.likedVideoIDs = likedVideoIDs
        self.savedVideoIDs = savedVideoIDs
        self.followingIDs = followingIDs
        self.likedCommentIDs = likedCommentIDs
        self.myComments = myComments
    }

    enum CodingKeys: String, CodingKey {
        case me, likedVideoIDs, savedVideoIDs, followingIDs, likedCommentIDs, myComments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        me = try c.decodeIfPresent(UserProfile.self, forKey: .me) ?? MockData.defaultMe
        likedVideoIDs = try c.decodeIfPresent(Set<String>.self, forKey: .likedVideoIDs) ?? []
        savedVideoIDs = try c.decodeIfPresent(Set<String>.self, forKey: .savedVideoIDs) ?? []
        followingIDs = try c.decodeIfPresent(Set<String>.self, forKey: .followingIDs) ?? []
        likedCommentIDs = try c.decodeIfPresent(Set<String>.self, forKey: .likedCommentIDs) ?? []
        myComments = try c.decodeIfPresent([Comment].self, forKey: .myComments) ?? []
    }
}
