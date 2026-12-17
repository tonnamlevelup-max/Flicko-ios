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
    /** ให้คนอื่นดูรายชื่อ กำลังติดตาม / ผู้ติดตาม ได้ไหม */
    val showFollowing: Boolean = true,
    val showFollowers: Boolean = true,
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
            showFollowing = json.optBoolean("show_following", true),
            showFollowers = json.optBoolean("show_followers", true),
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
    val authorAvatarUrl: String? = null,
    val authorIsVerified: Boolean,
    /** กลุ่มเสียง: เสียงต้นฉบับ = id ของคลิปนั้น / ใช้เสียงคนอื่น = id ของคลิปต้นฉบับ */
    val soundId: String? = null,
    /** ปักหมุดไว้บนโปรไฟล์ (0 = ไม่ได้ปัก) */
    val pinnedAtMillis: Long = 0L,
) {
    val soundDisplayTitle: String
        get() = if (soundArtist.isEmpty()) soundTitle else "$soundTitle · $soundArtist"

    val authorStub: UserProfile
        get() = UserProfile(
            id = authorId,
            username = authorUsername,
            displayName = authorDisplayName,
            avatarHue = authorAvatarHue,
            avatarUrl = authorAvatarUrl,
            isVerified = authorIsVerified,
            followedByMe = followingAuthor,
        )

    /** รหัสกลุ่มเสียง (คลิปเก่าที่ยังไม่มี sound_id = เสียงของตัวเอง) */
    val soundKey: String get() = soundId ?: id
    val isPinned: Boolean get() = pinnedAtMillis > 0L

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
            authorAvatarUrl = json.optStringOrNull("author_avatar_url"),
            authorIsVerified = json.optBoolean("author_is_verified", false),
            soundId = json.optStringOrNull("sound_id"),
            pinnedAtMillis = json.optStringOrNull("pinned_at")?.let { parseTime(it) } ?: 0L,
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
    val authorAvatarUrl: String? = null,
) {
    val authorStub: UserProfile
        get() = UserProfile(id = authorId, username = authorUsername, displayName = authorDisplayName, avatarHue = authorAvatarHue, avatarUrl = authorAvatarUrl)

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
            authorAvatarUrl = json.optStringOrNull("author_avatar_url"),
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

// ---------- Inbox (เฟส 4) ----------

data class AppNotification(
    val id: String,
    val type: String,
    val actorId: String,
    val videoId: String?,
    val commentId: String?,
    val createdAtMillis: Long,
    val isRead: Boolean,
    val actorUsername: String,
    val actorDisplayName: String,
    val actorAvatarHue: Float,
    val actorAvatarUrl: String? = null,
    val videoThumbnailUrl: String?,
    val commentText: String?,
    val followingActor: Boolean,
) {
    val actorStub: UserProfile
        get() = UserProfile(
            id = actorId,
            username = actorUsername,
            displayName = actorDisplayName,
            avatarHue = actorAvatarHue,
            avatarUrl = actorAvatarUrl,
            followedByMe = followingActor,
        )

    companion object {
        fun fromJson(json: JSONObject): AppNotification = AppNotification(
            id = json.getString("id"),
            type = json.optStringOrNull("type") ?: "like",
            actorId = json.optStringOrNull("actor_id") ?: "",
            videoId = json.optStringOrNull("video_id"),
            commentId = json.optStringOrNull("comment_id"),
            createdAtMillis = parseTime(json.optStringOrNull("created_at")),
            isRead = json.optStringOrNull("read_at") != null,
            actorUsername = json.optStringOrNull("actor_username") ?: "",
            actorDisplayName = json.optStringOrNull("actor_display_name") ?: "",
            actorAvatarHue = json.optDouble("actor_avatar_hue", 0.6).toFloat(),
            actorAvatarUrl = json.optStringOrNull("actor_avatar_url"),
            videoThumbnailUrl = json.optStringOrNull("video_thumbnail_url"),
            commentText = json.optStringOrNull("comment_text"),
            followingActor = json.optBoolean("following_actor", false),
        )
    }
}

data class Conversation(
    val otherId: String,
    val lastBody: String,
    val lastSenderId: String,
    val lastAtMillis: Long,
    val otherUsername: String,
    val otherDisplayName: String,
    val otherAvatarHue: Float,
    val otherAvatarUrl: String? = null,
    val unreadCount: Int,
) {
    val otherStub: UserProfile
        get() = UserProfile(id = otherId, username = otherUsername, displayName = otherDisplayName, avatarHue = otherAvatarHue, avatarUrl = otherAvatarUrl)

    companion object {
        fun fromJson(json: JSONObject): Conversation = Conversation(
            otherId = json.getString("other_id"),
            lastBody = json.optStringOrNull("last_body") ?: "",
            lastSenderId = json.optStringOrNull("last_sender_id") ?: "",
            lastAtMillis = parseTime(json.optStringOrNull("last_at")),
            otherUsername = json.optStringOrNull("other_username") ?: "",
            otherDisplayName = json.optStringOrNull("other_display_name") ?: "",
            otherAvatarHue = json.optDouble("other_avatar_hue", 0.6).toFloat(),
            otherAvatarUrl = json.optStringOrNull("other_avatar_url"),
            unreadCount = json.optInt("unread_count", 0),
        )
    }
}

data class ChatMessage(
    val id: String,
    val senderId: String,
    val recipientId: String,
    val body: String,
    val createdAtMillis: Long,
    val isRead: Boolean,
    /** ข้อความที่กำลังส่ง (ยังไม่ถึงเซิร์ฟเวอร์) */
    val isPending: Boolean = false,
    /** อีโมจิที่ผู้รับกดให้ข้อความนี้ */
    val reaction: String? = null,
    /** คลิปที่แชร์มาในแชต */
    val videoId: String? = null,
) {
    companion object {
        fun fromJson(json: JSONObject): ChatMessage = ChatMessage(
            id = json.getString("id"),
            senderId = json.optStringOrNull("sender_id") ?: "",
            recipientId = json.optStringOrNull("recipient_id") ?: "",
            body = json.optStringOrNull("body") ?: "",
            createdAtMillis = parseTime(json.optStringOrNull("created_at")),
            isRead = json.optStringOrNull("read_at") != null,
            reaction = json.optStringOrNull("reaction"),
            videoId = json.optStringOrNull("video_id"),
        )
    }
}

/** รายงาน 1 รายการในคิวผู้ดูแล (RPC admin_report_queue) */
data class ModerationItem(
    val reportId: String,
    val reason: String,
    val details: String,
    val reporterUsername: String,
    val videoId: String?,
    val videoUrl: String?,
    val videoThumbnailUrl: String?,
    val videoCaption: String?,
    val videoIsHidden: Boolean,
    val videoReportCount: Int,
    val targetUserId: String?,
    val targetUsername: String?,
    val targetIsBanned: Boolean,
    val commentId: String?,
    val commentText: String?,
) {
    companion object {
        fun fromJson(json: JSONObject): ModerationItem = ModerationItem(
            reportId = json.getString("report_id"),
            reason = json.optStringOrNull("reason") ?: "other",
            details = json.optStringOrNull("details") ?: "",
            reporterUsername = json.optStringOrNull("reporter_username") ?: "",
            videoId = json.optStringOrNull("video_id"),
            videoUrl = json.optStringOrNull("video_url"),
            videoThumbnailUrl = json.optStringOrNull("video_thumbnail_url"),
            videoCaption = json.optStringOrNull("video_caption"),
            videoIsHidden = json.optBoolean("video_is_hidden", false),
            videoReportCount = json.optInt("video_report_count", 0),
            targetUserId = json.optStringOrNull("target_user_id"),
            targetUsername = json.optStringOrNull("target_username"),
            targetIsBanned = json.optBoolean("target_is_banned", false),
            commentId = json.optStringOrNull("comment_id"),
            commentText = json.optStringOrNull("comment_text"),
        )
    }
}

/** สติกเกอร์อีโมจิ: ข้อความที่มีแต่อีโมจิ 1–3 ตัว แสดงตัวใหญ่ */
object EmojiSticker {
    val commentPicks = listOf("❤️", "😂", "😍", "🔥", "👏", "😮", "😢", "🙏")
    val reactions = listOf("❤️", "😂", "😮", "😢", "🔥", "👍")

    fun isSticker(text: String): Boolean {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return false
        var count = 0
        val iterator = java.text.BreakIterator.getCharacterInstance()
        iterator.setText(trimmed)
        var start = iterator.first()
        var end = iterator.next()
        while (end != java.text.BreakIterator.DONE) {
            val cluster = trimmed.substring(start, end)
            if (!isEmojiCluster(cluster)) return false
            count += 1
            if (count > 3) return false
            start = end
            end = iterator.next()
        }
        return count in 1..3
    }

    private fun isEmojiCluster(cluster: String): Boolean {
        val first = cluster.codePointAt(0)
        val type = Character.getType(first)
        return type == Character.OTHER_SYMBOL.toInt() || type == Character.SURROGATE.toInt() || first >= 0x1F000
    }
}

/** สถิติครีเอเตอร์ (RPC creator_stats) */
data class CreatorStats(
    val totalViews: Int,
    val totalLikes: Int,
    val totalComments: Int,
    val followers: Int,
    val videoCount: Int,
    val days: List<Day>,
    val top: List<TopVideo>,
) {
    data class Day(val day: String, val views: Int, val followers: Int) {
        /** "2026-12-18" → "18/12" */
        val shortLabel: String
            get() {
                val parts = day.split("-")
                return if (parts.size == 3) "${parts[2].toIntOrNull() ?: 0}/${parts[1].toIntOrNull() ?: 0}" else day
            }
    }

    data class TopVideo(val id: String, val thumbnailUrl: String?, val caption: String, val viewCount: Int, val likeCount: Int)

    val viewsLast7: Int get() = days.takeLast(7).sumOf { it.views }
    val newFollowersLast7: Int get() = days.takeLast(7).sumOf { it.followers }

    companion object {
        fun fromJson(json: JSONObject): CreatorStats {
            val daysArray = json.optJSONArray("days")
            val topArray = json.optJSONArray("top")
            return CreatorStats(
                totalViews = json.optInt("total_views", 0),
                totalLikes = json.optInt("total_likes", 0),
                totalComments = json.optInt("total_comments", 0),
                followers = json.optInt("followers", 0),
                videoCount = json.optInt("video_count", 0),
                days = (0 until (daysArray?.length() ?: 0)).mapNotNull { index ->
                    daysArray?.optJSONObject(index)?.let {
                        Day(it.optString("day"), it.optInt("views", 0), it.optInt("followers", 0))
                    }
                },
                top = (0 until (topArray?.length() ?: 0)).mapNotNull { index ->
                    topArray?.optJSONObject(index)?.let {
                        TopVideo(
                            id = it.optString("id"),
                            thumbnailUrl = it.optStringOrNull("thumbnail_url"),
                            caption = it.optStringOrNull("caption") ?: "",
                            viewCount = it.optInt("view_count", 0),
                            likeCount = it.optInt("like_count", 0),
                        )
                    }
                },
            )
        }
    }
}

/** ผลการโหลดรายชื่อผู้ติดตาม / กำลังติดตาม */
sealed interface FollowListState {
    data object Loading : FollowListState
    data class Loaded(val users: List<UserProfile>) : FollowListState
    data object Hidden : FollowListState
    data object Failed : FollowListState
}

/** ห้องแชตกลุ่มในรายการข้อความ (view group_conversations) */
data class GroupConversation(
    val groupId: String,
    val name: String,
    val memberCount: Int,
    val lastBody: String,
    val lastSenderId: String,
    val lastSenderUsername: String,
    val lastAtMillis: Long,
    val unreadCount: Int,
) {
    companion object {
        fun fromJson(json: JSONObject): GroupConversation = GroupConversation(
            groupId = json.getString("group_id"),
            name = json.optStringOrNull("name") ?: "",
            memberCount = json.optInt("member_count", 0),
            lastBody = json.optStringOrNull("last_body") ?: "",
            lastSenderId = json.optStringOrNull("last_sender_id") ?: "",
            lastSenderUsername = json.optStringOrNull("last_sender_username") ?: "",
            lastAtMillis = parseTime(json.optStringOrNull("last_at")),
            unreadCount = json.optInt("unread_count", 0),
        )
    }
}

/** ข้อความในแชตกลุ่ม (view group_message_feed) */
data class GroupMessage(
    val id: String,
    val groupId: String,
    val senderId: String,
    val body: String,
    val videoId: String? = null,
    val createdAtMillis: Long,
    val senderUsername: String,
    val senderDisplayName: String,
    val senderAvatarHue: Float,
    val senderAvatarUrl: String? = null,
    val isPending: Boolean = false,
) {
    val senderStub: UserProfile
        get() = UserProfile(id = senderId, username = senderUsername, displayName = senderDisplayName, avatarHue = senderAvatarHue, avatarUrl = senderAvatarUrl)

    /** ทำเป็น ChatMessage เพื่อใช้ ChatBubble ตัวเดิม */
    fun asChatMessage(): ChatMessage = ChatMessage(
        id = id,
        senderId = senderId,
        recipientId = groupId,
        body = body,
        createdAtMillis = createdAtMillis,
        isRead = true,
        isPending = isPending,
        videoId = videoId,
    )

    companion object {
        fun fromJson(json: JSONObject): GroupMessage = GroupMessage(
            id = json.getString("id"),
            groupId = json.optStringOrNull("group_id") ?: "",
            senderId = json.optStringOrNull("sender_id") ?: "",
            body = json.optStringOrNull("body") ?: "",
            videoId = json.optStringOrNull("video_id"),
            createdAtMillis = parseTime(json.optStringOrNull("created_at")),
            senderUsername = json.optStringOrNull("sender_username") ?: "",
            senderDisplayName = json.optStringOrNull("sender_display_name") ?: "",
            senderAvatarHue = json.optDouble("sender_avatar_hue", 0.6).toFloat(),
            senderAvatarUrl = json.optStringOrNull("sender_avatar_url"),
        )
    }
}
