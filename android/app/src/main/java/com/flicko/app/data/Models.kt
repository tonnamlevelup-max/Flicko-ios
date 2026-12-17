package com.flicko.app.data

import org.json.JSONArray
import org.json.JSONObject

// ทุกโมเดลอ่าน JSON แบบ opt* (ถ้าไม่มีฟิลด์ใช้ค่าเริ่มต้น) เทียบเท่า decodeIfPresent ฝั่ง iOS
// เพิ่มฟิลด์ใหม่ได้โดยข้อมูลเก่าไม่พัง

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
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("username", username)
        put("displayName", displayName)
        put("bio", bio)
        put("avatarHue", avatarHue.toDouble())
        avatarUrl?.let { put("avatarUrl", it) }
        put("followerCount", followerCount)
        put("followingCount", followingCount)
        put("likeCount", likeCount)
        put("isVerified", isVerified)
    }

    companion object {
        fun fromJson(json: JSONObject): UserProfile = UserProfile(
            id = json.getString("id"),
            username = json.optString("username", "user"),
            displayName = json.optString("displayName", "User"),
            bio = json.optString("bio", ""),
            avatarHue = json.optDouble("avatarHue", 0.6).toFloat(),
            avatarUrl = if (json.has("avatarUrl")) json.optString("avatarUrl") else null,
            followerCount = json.optInt("followerCount", 0),
            followingCount = json.optInt("followingCount", 0),
            likeCount = json.optInt("likeCount", 0),
            isVerified = json.optBoolean("isVerified", false),
        )
    }
}

data class Sound(
    val id: String,
    val title: String,
    val artist: String,
    val coverHue: Float = 0.1f,
) {
    val displayTitle: String
        get() = if (artist.isEmpty()) title else "$title · $artist"
}

data class Video(
    val id: String,
    val authorId: String,
    /** "bundle://clip1.mp4" = ไฟล์ในแอป, หรือ https://... = ไฟล์จาก backend (เฟส 2) */
    val videoUrl: String,
    val thumbnail: String?,
    val caption: String,
    val soundId: String,
    val likeCount: Int,
    val saveCount: Int,
    val shareCount: Int,
    val viewCount: Int,
    val createdAtMillis: Long,
)

data class Comment(
    val id: String,
    val videoId: String,
    val authorId: String,
    val text: String,
    val likeCount: Int,
    val createdAtMillis: Long,
    /** null = คอมเมนต์หลัก, มีค่า = ตอบกลับคอมเมนต์นั้น */
    val parentId: String?,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("videoId", videoId)
        put("authorId", authorId)
        put("text", text)
        put("likeCount", likeCount)
        put("createdAtMillis", createdAtMillis)
        parentId?.let { put("parentId", it) }
    }

    companion object {
        fun fromJson(json: JSONObject): Comment = Comment(
            id = json.getString("id"),
            videoId = json.optString("videoId", ""),
            authorId = json.optString("authorId", ""),
            text = json.optString("text", ""),
            likeCount = json.optInt("likeCount", 0),
            createdAtMillis = json.optLong("createdAtMillis", System.currentTimeMillis()),
            parentId = if (json.has("parentId")) json.optString("parentId") else null,
        )
    }
}

data class HashtagStat(
    val tag: String,
    val videoCount: Int,
    val viewCount: Int,
)

/** สถานะที่เก็บในเครื่อง (ไลก์ บันทึก ติดตาม โปรไฟล์ของฉัน คอมเมนต์ที่ฉันเขียน) */
data class LocalState(
    val me: UserProfile,
    val likedVideoIds: Set<String> = emptySet(),
    val savedVideoIds: Set<String> = emptySet(),
    val followingIds: Set<String> = emptySet(),
    val likedCommentIds: Set<String> = emptySet(),
    val myComments: List<Comment> = emptyList(),
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("me", me.toJson())
        put("likedVideoIds", JSONArray(likedVideoIds.toList()))
        put("savedVideoIds", JSONArray(savedVideoIds.toList()))
        put("followingIds", JSONArray(followingIds.toList()))
        put("likedCommentIds", JSONArray(likedCommentIds.toList()))
        put("myComments", JSONArray().apply { myComments.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): LocalState {
            val me = json.optJSONObject("me")?.let { UserProfile.fromJson(it) } ?: MockData.defaultMe
            val comments = mutableListOf<Comment>()
            json.optJSONArray("myComments")?.let { array ->
                for (i in 0 until array.length()) {
                    array.optJSONObject(i)?.let { comments.add(Comment.fromJson(it)) }
                }
            }
            return LocalState(
                me = me,
                likedVideoIds = json.optStringSet("likedVideoIds"),
                savedVideoIds = json.optStringSet("savedVideoIds"),
                followingIds = json.optStringSet("followingIds"),
                likedCommentIds = json.optStringSet("likedCommentIds"),
                myComments = comments,
            )
        }

        private fun JSONObject.optStringSet(key: String): Set<String> {
            val array = optJSONArray(key) ?: return emptySet()
            val result = mutableSetOf<String>()
            for (i in 0 until array.length()) {
                val value = array.optString(i, "")
                if (value.isNotEmpty()) result.add(value)
            }
            return result
        }
    }
}
