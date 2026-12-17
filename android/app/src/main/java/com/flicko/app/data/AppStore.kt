package com.flicko.app.data

import android.app.Application
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.AndroidViewModel
import org.json.JSONObject
import java.util.UUID

val LocalAppStore = staticCompositionLocalOf<AppStore> { error("AppStore not provided") }

/**
 * แหล่งข้อมูลกลางของแอป เฟส 1 ใช้ MockData + เก็บสถานะใน SharedPreferences
 * เฟส 2 จะเปลี่ยนให้โหลด/บันทึกผ่าน Supabase โดยหน้าจอไม่ต้องแก้มาก
 */
class AppStore(application: Application) : AndroidViewModel(application) {
    private val prefs = application.getSharedPreferences("flicko", Context.MODE_PRIVATE)

    val videos: List<Video> = MockData.videos
    private val usersById: Map<String, UserProfile> = MockData.users.associateBy { it.id }
    private val soundsById: Map<String, Sound> = MockData.sounds.associateBy { it.id }
    private val seedComments: List<Comment> = MockData.comments

    var state: LocalState by mutableStateOf(loadState() ?: MockData.initialState)
        private set

    // ---------- Users ----------

    val me: UserProfile get() = state.me

    val allCreators: List<UserProfile> get() = MockData.users

    fun user(id: String): UserProfile? = if (id == ME_ID) state.me else usersById[id]

    fun isFollowing(userId: String): Boolean = userId in state.followingIds

    fun toggleFollow(userId: String) {
        if (userId == ME_ID) return
        update {
            val next = if (userId in it.followingIds) it.followingIds - userId else it.followingIds + userId
            it.copy(followingIds = next)
        }
    }

    fun followerCount(userId: String): Int {
        val profile = user(userId) ?: return 0
        return profile.followerCount + if (isFollowing(userId)) 1 else 0
    }

    fun followingCount(userId: String): Int =
        if (userId == ME_ID) state.followingIds.size else user(userId)?.followingCount ?: 0

    fun totalLikes(userId: String): Int =
        if (userId == ME_ID) videosOf(userId).sumOf { likeCount(it) } else user(userId)?.likeCount ?: 0

    fun updateProfile(displayName: String, username: String, bio: String, avatarHue: Float) {
        update {
            it.copy(me = it.me.copy(displayName = displayName, username = username, bio = bio, avatarHue = avatarHue))
        }
    }

    // ---------- Videos ----------

    val forYouVideos: List<Video> get() = videos

    val followingVideos: List<Video> get() = videos.filter { it.authorId in state.followingIds }

    fun videosOf(userId: String): List<Video> = videos.filter { it.authorId == userId }

    val likedVideos: List<Video> get() = videos.filter { it.id in state.likedVideoIds }

    val savedVideos: List<Video> get() = videos.filter { it.id in state.savedVideoIds }

    val popularVideos: List<Video> get() = videos.sortedByDescending { it.viewCount }.take(9)

    fun sound(id: String): Sound? = soundsById[id]

    fun isLiked(videoId: String): Boolean = videoId in state.likedVideoIds

    fun likeCount(video: Video): Int = video.likeCount + if (isLiked(video.id)) 1 else 0

    fun toggleLike(videoId: String) = setLiked(videoId, !isLiked(videoId))

    fun setLiked(videoId: String, liked: Boolean) {
        update {
            it.copy(likedVideoIds = if (liked) it.likedVideoIds + videoId else it.likedVideoIds - videoId)
        }
    }

    fun isSaved(videoId: String): Boolean = videoId in state.savedVideoIds

    fun saveCount(video: Video): Int = video.saveCount + if (isSaved(video.id)) 1 else 0

    fun toggleSave(videoId: String) {
        update {
            val next = if (videoId in it.savedVideoIds) it.savedVideoIds - videoId else it.savedVideoIds + videoId
            it.copy(savedVideoIds = next)
        }
    }

    // ---------- Comments ----------

    private fun allComments(videoId: String): List<Comment> =
        seedComments.filter { it.videoId == videoId } + state.myComments.filter { it.videoId == videoId }

    fun commentCount(videoId: String): Int = allComments(videoId).size

    /** คอมเมนต์หลัก: ของฉัน (ใหม่สุดก่อน) แล้วตามด้วยยอดไลก์ */
    fun topLevelComments(videoId: String): List<Comment> {
        val top = allComments(videoId).filter { it.parentId == null }
        val mine = top.filter { it.authorId == ME_ID }.sortedByDescending { it.createdAtMillis }
        val others = top.filter { it.authorId != ME_ID }.sortedByDescending { commentLikeCount(it) }
        return mine + others
    }

    fun replies(commentId: String, videoId: String): List<Comment> =
        allComments(videoId).filter { it.parentId == commentId }.sortedBy { it.createdAtMillis }

    fun addComment(videoId: String, text: String, parentId: String?) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val comment = Comment(
            id = "my_" + UUID.randomUUID().toString(),
            videoId = videoId,
            authorId = ME_ID,
            text = trimmed,
            likeCount = 0,
            createdAtMillis = System.currentTimeMillis(),
            parentId = parentId,
        )
        update { it.copy(myComments = it.myComments + comment) }
    }

    fun isCommentLiked(commentId: String): Boolean = commentId in state.likedCommentIds

    fun commentLikeCount(comment: Comment): Int = comment.likeCount + if (isCommentLiked(comment.id)) 1 else 0

    fun toggleCommentLike(commentId: String) {
        update {
            val next = if (commentId in it.likedCommentIds) it.likedCommentIds - commentId else it.likedCommentIds + commentId
            it.copy(likedCommentIds = next)
        }
    }

    // ---------- Discover ----------

    fun hashtagStats(): List<HashtagStat> {
        val counts = mutableMapOf<String, Int>()
        val views = mutableMapOf<String, Int>()
        for (video in videos) {
            for (tag in hashtags(video.caption)) {
                counts[tag] = (counts[tag] ?: 0) + 1
                views[tag] = (views[tag] ?: 0) + video.viewCount
            }
        }
        return counts.map { (tag, count) -> HashtagStat(tag, count, views[tag] ?: 0) }
            .sortedWith(compareByDescending<HashtagStat> { it.viewCount }.thenBy { it.tag })
    }

    fun searchUsers(query: String): List<UserProfile> {
        val q = normalized(query)
        if (q.isEmpty()) return emptyList()
        return allCreators.filter { it.username.lowercase().contains(q) || it.displayName.lowercase().contains(q) }
    }

    fun searchHashtags(query: String): List<HashtagStat> {
        val q = normalized(query)
        if (q.isEmpty()) return emptyList()
        return hashtagStats().filter { it.tag.contains(q) }
    }

    fun searchVideos(query: String): List<Video> {
        val q = normalized(query)
        if (q.isEmpty()) return emptyList()
        return videos.filter { it.caption.lowercase().contains(q) }
    }

    // ---------- Persistence ----------

    private fun update(transform: (LocalState) -> LocalState) {
        state = transform(state)
        prefs.edit().putString(STATE_KEY, state.toJson().toString()).apply()
    }

    private fun loadState(): LocalState? {
        val raw = prefs.getString(STATE_KEY, null) ?: return null
        return try {
            LocalState.fromJson(JSONObject(raw))
        } catch (e: Exception) {
            null
        }
    }

    companion object {
        const val ME_ID = MockData.ME_ID
        private const val STATE_KEY = "localState.v1"

        fun hashtags(caption: String): List<String> =
            caption.split(' ', '\n')
                .filter { it.startsWith("#") }
                .map { word -> word.drop(1).filter { it.isLetterOrDigit() || it == '_' }.lowercase() }
                .filter { it.isNotEmpty() }

        private fun normalized(query: String): String = query.trim().lowercase().trimStart('#', '@')
    }
}
