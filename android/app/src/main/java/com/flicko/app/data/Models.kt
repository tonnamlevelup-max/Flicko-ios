package com.flicko.app.data

import org.json.JSONObject
import java.time.OffsetDateTime

// อ่าน JSON แบบ opt* ทุกฟิลด์ (ถ้าไม่มีใช้ค่าเริ่มต้น) เทียบเท่า decodeIfPresent ฝั่ง iOS
// เพิ่มคอลัมน์ใหม่ในฐานข้อมูลได้โดยแอปเวอร์ชันเก่าไม่พัง

data class UserProfile(
    val id: String,
    val username: String,
    val displayName: String,
    val bio: String = "",
    val avatarHue: Float = 0.6f,
    val avatarUrl: String? = null,
    val followerCount: Int = 0,
    val followingCount: Int = 0,
    val likeCount: Int = 0,
    val isVerified: Boolean = false,
    val onboarded: Boolean = true,
    val followedByMe: Boolean = false,
    val blockedByMe: Boolean = false,
) {
    val shownName: String get() = displayName.ifEmpty { username }

    companion object {
        fun fromJson(json: JSONObject): UserProfile = UserProfile(
            id = json.getString("id"),
            username = json.optStringOrNull("username") ?: "user",
            displayName = json.optStringOrNull("display_name") ?: "",
            bio = json.optStringOrNull("bio") ?: "",
            avatarHue = json.optDouble("avatar_hue", 0.6).toFloat(),
            avatarUrl = json.optStringOrNull("avatar_url"),
            followerCount = json.optInt("follower_count", 0),
            followingCount = json.optInt("following_count", 0),
            likeCount = json.optInt("like_count", 0),
            isVerified = json.optBoolean("is_verified", false),
            onboarded = json.optBoolean("onboarded", true),
            followedByMe = json.optBoolean("followed_by_me", false),
            blockedByMe = json.optBoolean("blocked_by_me", false),
        )
    }
}

data class Video(
    val id: String,
    val authorId: String,
    /** "bundle://clip1.mp4" = ไฟล์ในแอป, หรือ https://... = ไฟล์จาก Storage (เฟส 3) */
    val videoUrl: String,
    val thumbnail: String?,
    val caption: String,
    val soundTitle: String,
    val soundArtist: String,
    val soundHue: Float,
    val likeCount: Int,
    val saveCount: Int,
    val shareCount: Int,
    val viewCount: Int,
    val commentCount: Int,
    val likedByMe: Boolean,
    val savedByMe: Boolean,
    val followingAuthor: Boolean,
    val createdAtMillis: Long,
    val authorUsername: String,
    val authorDisplayName: String,
    val authorAvatarHue: Float,
    val authorIsVerified: Boolean,
) {
    val soundDisplayTitle: String
        get() = if (soundArtist.isEmpty()) soundTitle else "$soundTitle · $soundArtist"

    val authorStub: UserProfile
        get() = UserProfile(
            id = authorId,
            username = authorUsername,
            displayName = authorDisplayName,
            avatarHue = authorAvatarHue,
            isVerified = authorIsVerified,
            followedByMe = followingAuthor,
        )

    companion object {
        fun fromJson(json: JSONObject): Video = Video(
            id = json.getString("id"),
            authorId = json.optStringOrNull("author_id") ?: "",
            videoUrl = json.optStringOrNull("video_url") ?: "",
            thumbnail = json.optStringOrNull("thumbnail_url"),
            caption = json.optStringOrNull("caption") ?: "",
            soundTitle = json.optStringOrNull("sound_title") ?: "original sound",
            soundArtist = json.optStringOrNull("sound_artist") ?: "",
            soundHue = json.optDouble("sound_hue", 0.1).toFloat(),
            likeCount = json.optInt("like_count", 0),
            saveCount = json.optInt("save_count", 0),
            shareCount = json.optInt("share_count", 0),
            viewCount = json.optInt("view_count", 0),
            commentCount = json.optInt("comment_count", 0),
            likedByMe = json.optBoolean("liked_by_me", false),
            savedByMe = json.optBoolean("saved_by_me", false),
            followingAuthor = json.optBoolean("following_author", false),
            createdAtMillis = parseTime(json.optStringOrNull("created_at")),
            authorUsername = json.optStringOrNull("author_username") ?: "",
            authorDisplayName = json.optStringOrNull("author_display_name") ?: "",
            authorAvatarHue = json.optDouble("author_avatar_hue", 0.6).toFloat(),
            authorIsVerified = json.optBoolean("author_is_verified", false),
        )
    }
}

data class Comment(
    val id: String,
    val videoId: String,
    val authorId: String,
    val text: String,
    val likeCount: Int,
    val likedByMe: Boolean,
    val createdAtMillis: Long,
    /** null = คอมเมนต์หลัก, มีค่า = ตอบกลับคอมเมนต์นั้น */
    val parentId: String?,
    val authorUsername: String,
    val authorDisplayName: String,
    val authorAvatarHue: Float,
) {
    val authorStub: UserProfile
        get() = UserProfile(id = authorId, username = authorUsername, displayName = authorDisplayName, avatarHue = authorAvatarHue)

    companion object {
        fun fromJson(json: JSONObject): Comment = Comment(
            id = json.getString("id"),
            videoId = json.optStringOrNull("video_id") ?: "",
            authorId = json.optStringOrNull("author_id") ?: "",
            text = json.optStringOrNull("text") ?: "",
            likeCount = json.optInt("like_count", 0),
            likedByMe = json.optBoolean("liked_by_me", false),
            createdAtMillis = parseTime(json.optStringOrNull("created_at")),
            parentId = json.optStringOrNull("parent_id"),
            authorUsername = json.optStringOrNull("author_username") ?: "",
            authorDisplayName = json.optStringOrNull("author_display_name") ?: "",
            authorAvatarHue = json.optDouble("author_avatar_hue", 0.6).toFloat(),
        )
    }
}

data class HashtagStat(
    val tag: String,
    val videoCount: Int,
    val viewCount: Int,
)

data class SearchResults(
    val users: List<UserProfile> = emptyList(),
    val hashtags: List<HashtagStat> = emptyList(),
    val videos: List<Video> = emptyList(),
) {
    val isEmpty: Boolean get() = users.isEmpty() && hashtags.isEmpty() && videos.isEmpty()
}

/** คืน null ถ้าไม่มีคีย์หรือเป็น JSON null */
fun JSONObject.optStringOrNull(key: String): String? =
    if (!has(key) || isNull(key)) null else optString(key)

/** Postgres: 2026-12-17T08:12:03.344123+00:00 */
fun parseTime(text: String?): Long {
    if (text.isNullOrEmpty()) return System.currentTimeMillis()
    return try {
        OffsetDateTime.parse(text).toInstant().toEpochMilli()
    } catch (e: Exception) {
        System.currentTimeMillis()
    }
}
