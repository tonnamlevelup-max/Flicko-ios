package com.flicko.app.data

import android.app.Application
import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.flicko.app.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

val LocalAppStore = staticCompositionLocalOf<AppStore> { error("AppStore not provided") }

/**
 * แหล่งข้อมูลกลางของแอป (เฟส 2: ดึง/บันทึกผ่าน Supabase)
 * ปุ่มต่างๆ อัปเดตหน้าจอทันที (optimistic) แล้วค่อยส่งไปเซิร์ฟเวอร์ ถ้าพังจะย้อนกลับ
 */
class AppStore(application: Application) : AndroidViewModel(application) {
    private var api: SupabaseApi? = null

    var myId: String by mutableStateOf("")
        private set
    private val users = mutableStateMapOf<String, UserProfile>()
    private val videosById = mutableStateMapOf<String, Video>()
    private var forYouIds: List<String> by mutableStateOf(emptyList())
    private var followingFeedIds: List<String> by mutableStateOf(emptyList())
    private var popularIds: List<String> by mutableStateOf(emptyList())
    private var suggestedIds: List<String> by mutableStateOf(emptyList())
    private val profileVideoIds = mutableStateMapOf<String, List<String>>()
    private var likedIds: List<String> by mutableStateOf(emptyList())
    private var savedIds: List<String> by mutableStateOf(emptyList())
    private val commentsByVideo = mutableStateMapOf<String, List<Comment>>()

    var isLoadingFeed: Boolean by mutableStateOf(false)
        private set
    @get:StringRes
    var feedErrorRes: Int? by mutableStateOf(null)
        private set
    @get:StringRes
    var toastRes: Int? by mutableStateOf(null)

    private val likeOverride = mutableStateMapOf<String, Boolean>()
    private val saveOverride = mutableStateMapOf<String, Boolean>()
    private val followOverride = mutableStateMapOf<String, Boolean>()
    private val commentLikeOverride = mutableStateMapOf<String, Boolean>()

    /** ชื่อเล่นที่เราตั้งให้คนอื่น (เห็นแค่เรา) key = user id */
    val nicknames = mutableStateMapOf<String, String>()

    // ---------- Session ----------

    fun start(api: SupabaseApi, me: UserProfile) {
        if (myId == me.id) {
            users[me.id] = me
            return
        }
        reset()
        this.api = api
        myId = me.id
        users[me.id] = me
        viewModelScope.launch {
            refreshAll()
            refreshAdmin()
            loadNicknames()
        }
    }

    fun reset() {
        isAdmin = false
        nicknames.clear()
        viewedThisSession.clear()
        myId = ""
        users.clear()
        videosById.clear()
        forYouIds = emptyList()
        followingFeedIds = emptyList()
        popularIds = emptyList()
        suggestedIds = emptyList()
        profileVideoIds.clear()
        likedIds = emptyList()
        savedIds = emptyList()
        commentsByVideo.clear()
        likeOverride.clear()
        saveOverride.clear()
        followOverride.clear()
        commentLikeOverride.clear()
    }

    val me: UserProfile get() = users[myId] ?: UserProfile(id = myId, username = "", displayName = "")

    suspend fun refreshAll() {
        refreshFeeds()
        loadSuggested()
    }

    // ---------- Loading ----------

    private fun requireApi(): SupabaseApi = api ?: throw ApiException.NotConfigured()

    private fun videos(array: JSONArray): List<Video> =
        (0 until array.length()).mapNotNull { index -> runCatching { Video.fromJson(array.getJSONObject(index)) }.getOrNull() }

    private fun profiles(array: JSONArray): List<UserProfile> =
        (0 until array.length()).mapNotNull { index -> runCatching { UserProfile.fromJson(array.getJSONObject(index)) }.getOrNull() }

    private fun comments(array: JSONArray): List<Comment> =
        (0 until array.length()).mapNotNull { index -> runCatching { Comment.fromJson(array.getJSONObject(index)) }.getOrNull() }

    suspend fun refreshFeeds() {
        isLoadingFeed = true
        feedErrorRes = null
        try {
            val client = requireApi()
            val latest = videos(client.select("video_feed", listOf("select" to "*", "order" to "created_at.desc", "limit" to "50")))
            val following = videos(
                client.select(
                    "video_feed",
                    listOf("select" to "*", "following_author" to "is.true", "order" to "created_at.desc", "limit" to "50"),
                ),
            )
            val popular = videos(client.select("video_feed", listOf("select" to "*", "order" to "view_count.desc", "limit" to "9")))
            ingest(latest + following + popular)
            forYouIds = latest.map { it.id }
            followingFeedIds = following.map { it.id }
            popularIds = popular.map { it.id }
            likeOverride.clear()
            saveOverride.clear()
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            feedErrorRes = AuthService.errorResFor(e)
        } finally {
            isLoadingFeed = false
        }
    }

    suspend fun loadSuggested() {
        try {
            val rows = profiles(
                requireApi().select(
                    "profile_stats",
                    listOf(
                        "select" to "*", "id" to "neq.$myId", "onboarded" to "is.true",
                        "order" to "follower_count.desc", "limit" to "20",
                    ),
                ),
            )
            rows.forEach { users[it.id] = it }
            suggestedIds = rows.map { it.id }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            // ไม่สำคัญ หน้าค้นหาจะว่างไปก่อน
        }
    }

    suspend fun loadProfile(userId: String) {
        try {
            val client = requireApi()
            profiles(client.select("profile_stats", listOf("select" to "*", Q.eq("id", userId)))).firstOrNull()?.let {
                users[userId] = it
                followOverride.remove(userId)
            }
            val list = videos(
                client.select("video_feed", listOf("select" to "*", Q.eq("author_id", userId), "order" to "pinned_at.desc.nullslast,created_at.desc")),
            )
            ingest(list)
            profileVideoIds[userId] = list.map { it.id }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = AuthService.errorResFor(e)
        }
    }

    suspend fun loadLikedAndSaved() {
        try {
            val client = requireApi()
            val liked = videos(client.select("video_feed", listOf("select" to "*", "liked_by_me" to "is.true", "order" to "created_at.desc")))
            val saved = videos(client.select("video_feed", listOf("select" to "*", "saved_by_me" to "is.true", "order" to "created_at.desc")))
            ingest(liked + saved)
            likedIds = liked.map { it.id }
            savedIds = saved.map { it.id }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            // แสดงเท่าที่มี
        }
    }

    private fun ingest(list: List<Video>) {
        list.forEach { video ->
            videosById[video.id] = video
            if (!users.containsKey(video.authorId)) users[video.authorId] = video.authorStub
        }
    }

    // ---------- Users ----------

    fun user(id: String): UserProfile? = users[id]

    /** เก็บข้อมูลผู้ใช้ย่อ (จากแจ้งเตือน/แชต) ไว้ ถ้ายังไม่มีข้อมูลเต็ม */
    fun rememberUser(user: UserProfile) {
        if (user.id.isEmpty() || users.containsKey(user.id)) return
        users[user.id] = user
    }

    /** โหลดคลิปเดียว (เช่น เปิดจากแจ้งเตือน) คืน null ถ้าถูกลบ/ซ่อนไปแล้ว */
    suspend fun fetchVideo(id: String): Video? {
        videosById[id]?.let { return it }
        val client = api ?: return null
        val array = try {
            client.select("video_feed", listOf("select" to "*", Q.eq("id", id), "limit" to "1"))
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            return null
        }
        val video = videos(array).firstOrNull() ?: return null
        ingest(listOf(video))
        return video
    }

    val suggestedCreators: List<UserProfile> get() = suggestedIds.mapNotNull { users[it] }

    fun isFollowing(userId: String): Boolean = followOverride[userId] ?: users[userId]?.followedByMe ?: false

    fun followerCount(userId: String): Int {
        val profile = users[userId] ?: return 0
        val server = if (profile.followedByMe) 1 else 0
        val local = if (isFollowing(userId)) 1 else 0
        return maxOf(0, profile.followerCount - server + local)
    }

    fun followingCount(userId: String): Int {
        val profile = users[userId] ?: return 0
        if (userId != myId) return profile.followingCount
        var delta = 0
        followOverride.forEach { (id, value) ->
            val server = users[id]?.followedByMe ?: false
            if (value != server) delta += if (value) 1 else -1
        }
        return maxOf(0, profile.followingCount + delta)
    }

    fun totalLikes(userId: String): Int = users[userId]?.likeCount ?: 0

    fun toggleFollow(userId: String) {
        if (userId == myId || userId.isEmpty()) return
        val newValue = !isFollowing(userId)
        followOverride[userId] = newValue
        viewModelScope.launch {
            try {
                val client = requireApi()
                if (newValue) {
                    client.insert("follows", JSONObject().put("followee_id", userId))
                } else {
                    client.delete("follows", listOf(Q.eq("follower_id", myId), Q.eq("followee_id", userId)))
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                followOverride[userId] = !newValue
                toastRes = R.string.error_actionFailed
            }
        }
    }

    /** คืน null ถ้าสำเร็จ ไม่งั้นคืนข้อความผิดพลาด */
    @StringRes
    suspend fun updateProfile(displayName: String, username: String, bio: String, avatarHue: Float): Int? {
        return try {
            requireApi().rpc(
                "update_my_profile",
                JSONObject().apply {
                    put("p_display_name", displayName)
                    put("p_username", username.lowercase())
                    put("p_bio", bio)
                    put("p_avatar_hue", avatarHue.toDouble())
                },
            )
            users[myId] = me.copy(displayName = displayName, username = username.lowercase(), bio = bio, avatarHue = avatarHue)
            null
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            AuthService.errorResFor(e)
        }
    }

    /** อัปโหลดรูปโปรไฟล์ (JPEG) หรือ null = ลบรูป คืน null ถ้าสำเร็จ */
    @StringRes
    suspend fun setAvatar(jpeg: ByteArray?): Int? {
        val client = api ?: return R.string.error_generic
        val oldUrl = me.avatarUrl
        return try {
            var newUrl: String? = null
            if (jpeg != null) {
                val path = "${myId.lowercase()}/avatar-${System.currentTimeMillis() / 1000}.jpg"
                client.upload("avatars", path, jpeg, "image/jpeg")
                newUrl = client.publicUrl("avatars", path)
            }
            client.rpc("set_my_avatar", JSONObject().put("p_url", newUrl ?: JSONObject.NULL))
            users[myId] = me.copy(avatarUrl = newUrl)
            if (oldUrl != null) {
                SupabaseApi.storagePath(oldUrl, "avatars")?.let { client.removeObjects("avatars", listOf(it)) }
            }
            null
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            AuthService.errorResFor(e)
        }
    }

    // ---------- Views ----------

    /** คลิปที่ส่งยอดวิวไปแล้วในรอบนี้ (เซิร์ฟเวอร์กันซ้ำ 1 ชั่วโมงอยู่แล้ว ตรงนี้แค่ลดการเรียกซ้ำ) */
    private val viewedThisSession = mutableMapOf<String, Long>()

    suspend fun recordView(videoId: String) {
        val client = api ?: return
        val now = System.currentTimeMillis()
        val last = viewedThisSession[videoId]
        if (last != null && now - last < 3_600_000L) return
        viewedThisSession[videoId] = now
        val counted = try {
            client.rpcText("record_view", JSONObject().put("p_video", videoId)).trim() == "true"
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            viewedThisSession.remove(videoId)
            false
        }
        if (counted) {
            videosById[videoId]?.let { videosById[videoId] = it.copy(viewCount = it.viewCount + 1) }
        }
    }

    // ---------- Share to chat ----------

    /** คนที่จะแชร์ให้: คนที่เพิ่งคุยด้วยก่อน แล้วตามด้วยคนที่เราติดตาม */
    suspend fun shareCandidates(): List<UserProfile> {
        val client = api ?: return emptyList()
        val recent = try {
            val array = client.select("conversations", listOf("select" to "*", "order" to "last_at.desc", "limit" to "30"))
            (0 until array.length()).mapNotNull { runCatching { Conversation.fromJson(array.getJSONObject(it)).otherStub }.getOrNull() }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            emptyList()
        }
        val following = (followList(myId, "following") as? FollowListState.Loaded)?.users.orEmpty()
        return (recent + following.filter { person -> recent.none { it.id == person.id } })
            .filter { it.id != myId && !isBlocked(it.id) }
    }

    /** ส่งคลิปเข้าแชตของเพื่อน (สูงสุด 20 คน) ยอดแชร์ +1 */
    suspend fun shareVideo(videoId: String, recipients: List<String>, note: String): Boolean {
        val client = api ?: return false
        if (recipients.isEmpty()) return false
        return try {
            client.rpc(
                "share_video",
                JSONObject()
                    .put("p_video", videoId)
                    .put("p_recipients", org.json.JSONArray(recipients))
                    .put("p_note", note.take(1000)),
            )
            videosById[videoId]?.let { videosById[videoId] = it.copy(shareCount = it.shareCount + 1) }
            toastRes = R.string.share_sent
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = AuthService.errorResFor(e)
            false
        }
    }

    // ---------- Pins ----------

    /** ปักหมุด / เลิกปักหมุดคลิปของตัวเอง (สูงสุด 3) */
    suspend fun setPinned(videoId: String, pinned: Boolean) {
        val client = api ?: return
        try {
            client.rpc("set_pinned", JSONObject().put("p_video", videoId).put("p_pinned", pinned))
            videosById[videoId]?.let {
                videosById[videoId] = it.copy(pinnedAtMillis = if (pinned) System.currentTimeMillis() else 0L)
            }
            resortProfile(myId)
            toastRes = if (pinned) R.string.pin_done else R.string.pin_removed
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = if (e.message.orEmpty().contains("FLICKO_PIN_LIMIT", ignoreCase = true)) R.string.pin_limit else AuthService.errorResFor(e)
        }
    }

    /** เรียงคลิปในโปรไฟล์: ที่ปักหมุด (ล่าสุดก่อน) แล้วตามด้วยคลิปใหม่สุด */
    private fun resortProfile(userId: String) {
        val list = profileVideoIds[userId].orEmpty().mapNotNull { videosById[it] }
        profileVideoIds[userId] = list
            .sortedWith(compareByDescending<Video> { it.pinnedAtMillis }.thenByDescending { it.createdAtMillis })
            .map { it.id }
    }

    // ---------- Follow lists ----------

    /** รายชื่อ kind = "followers" | "following" (Hidden = เจ้าของปิดไว้) */
    suspend fun followList(userId: String, kind: String): FollowListState {
        val client = api ?: return FollowListState.Failed
        return try {
            val array = org.json.JSONArray(
                client.rpcText("follow_list", JSONObject().put("p_user", userId).put("p_kind", kind)),
            )
            val list = (0 until array.length()).mapNotNull { runCatching { UserProfile.fromJson(array.getJSONObject(it)) }.getOrNull() }
            list.forEach { user ->
                val cached = users[user.id]
                // อัปเดตสถานะติดตามจากเซิร์ฟเวอร์ แต่เก็บตัวเลขที่โหลดไว้แล้ว
                users[user.id] = cached?.copy(followedByMe = user.followedByMe) ?: user
            }
            FollowListState.Loaded(list)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            if (e.message.orEmpty().contains("FLICKO_LIST_HIDDEN", ignoreCase = true)) FollowListState.Hidden else FollowListState.Failed
        }
    }

    // ---------- Nicknames (เห็นคนเดียว) ----------

    suspend fun loadNicknames() {
        val client = api ?: return
        val array = try {
            client.select("user_nicknames", listOf("select" to "target_id,nickname"))
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            return
        }
        val map = HashMap<String, String>()
        for (index in 0 until array.length()) {
            val row = array.optJSONObject(index) ?: continue
            val target = row.optString("target_id")
            val name = row.optString("nickname")
            if (target.isNotEmpty() && name.isNotEmpty()) map[target] = name
        }
        nicknames.clear()
        nicknames.putAll(map)
    }

    fun nickname(userId: String): String? = nicknames[userId]

    /** ชื่อที่แสดง: ชื่อเล่นที่เราตั้ง > ชื่อที่เขาตั้ง > username */
    fun displayName(user: UserProfile): String =
        if (user.id != myId) nicknames[user.id] ?: user.shownName else user.shownName

    /** ตั้ง/ลบชื่อเล่น (ว่าง = ลบ) */
    suspend fun setNickname(userId: String, name: String): Boolean {
        val client = api ?: return false
        val cleaned = name.trim().take(30)
        return try {
            client.rpc("set_nickname", JSONObject().put("p_target", userId).put("p_nickname", cleaned))
            if (cleaned.isEmpty()) nicknames.remove(userId) else nicknames[userId] = cleaned
            toastRes = if (cleaned.isEmpty()) R.string.nickname_cleared else R.string.nickname_saved
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_generic
            false
        }
    }

    /** เอาผู้ติดตามออก (เขาจะไม่ได้ติดตามเราแล้ว แต่เรายังติดตามเขาได้ตามเดิม) */
    suspend fun removeFollower(userId: String): Boolean {
        val client = api ?: return false
        return try {
            client.rpc("remove_follower", JSONObject().put("p_user", userId))
            loadProfile(myId)
            toastRes = R.string.follow_removed
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_generic
            false
        }
    }

    /** ตั้งค่าให้คนอื่นดูรายชื่อของเราได้ไหม */
    suspend fun setFollowPrivacy(showFollowing: Boolean, showFollowers: Boolean): Boolean {
        val client = api ?: return false
        return try {
            client.rpc(
                "set_follow_privacy",
                JSONObject().put("p_show_following", showFollowing).put("p_show_followers", showFollowers),
            )
            users[myId] = me.copy(showFollowing = showFollowing, showFollowers = showFollowers)
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_generic
            false
        }
    }

    // ---------- Creator stats ----------

    /** คืน null ถ้าโหลดไม่ได้ */
    suspend fun creatorStats(): CreatorStats? {
        val client = api ?: return null
        return try {
            CreatorStats.fromJson(JSONObject(client.rpcText("creator_stats")))
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            null
        }
    }

    // ---------- Moderation (ผู้ดูแล) ----------

    var isAdmin: Boolean by mutableStateOf(false)
        private set

    suspend fun refreshAdmin() {
        val client = api ?: return
        val text = try {
            client.rpcText("is_admin")
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            return
        }
        isAdmin = text.trim() == "true"
    }

    /** คืน null ถ้าโหลดไม่ได้ */
    suspend fun moderationQueue(): List<ModerationItem>? {
        val client = api ?: return null
        return try {
            val array = org.json.JSONArray(client.rpcText("admin_report_queue"))
            (0 until array.length()).mapNotNull { runCatching { ModerationItem.fromJson(array.getJSONObject(it)) }.getOrNull() }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            null
        }
    }

    suspend fun resolveReport(reportId: String, action: String): Boolean {
        val client = api ?: return false
        return try {
            client.rpc("admin_resolve_report", JSONObject().put("p_report", reportId).put("p_action", action))
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = AuthService.errorResFor(e)
            false
        }
    }

    // ---------- Videos ----------

    val forYouVideos: List<Video> get() = forYouIds.mapNotNull { videosById[it] }

    val followingVideos: List<Video>
        get() = followingFeedIds.mapNotNull { videosById[it] }.filter { isFollowing(it.authorId) }

    val popularVideos: List<Video> get() = popularIds.mapNotNull { videosById[it] }

    val likedVideos: List<Video> get() = likedIds.mapNotNull { videosById[it] }

    val savedVideos: List<Video> get() = savedIds.mapNotNull { videosById[it] }

    fun video(id: String): Video? = videosById[id]

    fun videosOf(userId: String): List<Video> = profileVideoIds[userId].orEmpty().mapNotNull { videosById[it] }

    fun isLiked(videoId: String): Boolean = likeOverride[videoId] ?: videosById[videoId]?.likedByMe ?: false

    fun likeCount(video: Video): Int {
        val server = if (video.likedByMe) 1 else 0
        val local = if (isLiked(video.id)) 1 else 0
        return maxOf(0, video.likeCount - server + local)
    }

    fun toggleLike(videoId: String) = setLiked(videoId, !isLiked(videoId))

    fun setLiked(videoId: String, liked: Boolean) {
        if (isLiked(videoId) == liked) return
        likeOverride[videoId] = liked
        viewModelScope.launch {
            try {
                val client = requireApi()
                if (liked) {
                    client.insert("likes", JSONObject().put("video_id", videoId))
                } else {
                    client.delete("likes", listOf(Q.eq("user_id", myId), Q.eq("video_id", videoId)))
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                likeOverride[videoId] = !liked
                toastRes = R.string.error_actionFailed
            }
        }
    }

    fun isSaved(videoId: String): Boolean = saveOverride[videoId] ?: videosById[videoId]?.savedByMe ?: false

    fun saveCount(video: Video): Int {
        val server = if (video.savedByMe) 1 else 0
        val local = if (isSaved(video.id)) 1 else 0
        return maxOf(0, video.saveCount - server + local)
    }

    fun toggleSave(videoId: String) {
        val saved = !isSaved(videoId)
        saveOverride[videoId] = saved
        viewModelScope.launch {
            try {
                val client = requireApi()
                if (saved) {
                    client.insert("saves", JSONObject().put("video_id", videoId))
                } else {
                    client.delete("saves", listOf(Q.eq("user_id", myId), Q.eq("video_id", videoId)))
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                saveOverride[videoId] = !saved
                toastRes = R.string.error_actionFailed
            }
        }
    }

    // ---------- Comments ----------

    suspend fun loadComments(videoId: String) {
        try {
            val rows = comments(
                requireApi().select("comment_feed", listOf("select" to "*", Q.eq("video_id", videoId), "order" to "created_at.asc")),
            )
            rows.forEach { row ->
                if (!users.containsKey(row.authorId)) users[row.authorId] = row.authorStub
                commentLikeOverride.remove(row.id)
            }
            commentsByVideo[videoId] = rows
            videosById[videoId]?.let { videosById[videoId] = it.copy(commentCount = rows.size) }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = AuthService.errorResFor(e)
        }
    }

    fun commentCount(videoId: String): Int =
        commentsByVideo[videoId]?.size ?: videosById[videoId]?.commentCount ?: 0

    /** คอมเมนต์หลัก: ของฉัน (ใหม่สุดก่อน) แล้วตามด้วยยอดไลก์ */
    fun topLevelComments(videoId: String): List<Comment> {
        val top = commentsByVideo[videoId].orEmpty().filter { it.parentId == null }
        val mine = top.filter { it.authorId == myId }.sortedByDescending { it.createdAtMillis }
        val others = top.filter { it.authorId != myId }.sortedByDescending { commentLikeCount(it) }
        return mine + others
    }

    fun replies(commentId: String, videoId: String): List<Comment> =
        commentsByVideo[videoId].orEmpty().filter { it.parentId == commentId }.sortedBy { it.createdAtMillis }

    suspend fun addComment(videoId: String, text: String, parentId: String?): Boolean {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return false
        return try {
            val body = JSONObject().apply {
                put("video_id", videoId)
                put("text", trimmed.take(500))
                parentId?.let { put("parent_id", it) }
            }
            requireApi().insert("comments", body)
            loadComments(videoId)
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_actionFailed
            false
        }
    }

    private fun findComment(commentId: String): Comment? =
        commentsByVideo.values.asSequence().flatten().firstOrNull { it.id == commentId }

    fun isCommentLiked(commentId: String): Boolean =
        commentLikeOverride[commentId] ?: findComment(commentId)?.likedByMe ?: false

    fun commentLikeCount(comment: Comment): Int {
        val server = if (comment.likedByMe) 1 else 0
        val local = if (isCommentLiked(comment.id)) 1 else 0
        return maxOf(0, comment.likeCount - server + local)
    }

    fun toggleCommentLike(commentId: String) {
        val liked = !isCommentLiked(commentId)
        commentLikeOverride[commentId] = liked
        viewModelScope.launch {
            try {
                val client = requireApi()
                if (liked) {
                    client.insert("comment_likes", JSONObject().put("comment_id", commentId))
                } else {
                    client.delete("comment_likes", listOf(Q.eq("user_id", myId), Q.eq("comment_id", commentId)))
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                commentLikeOverride[commentId] = !liked
                toastRes = R.string.error_actionFailed
            }
        }
    }

    // ---------- Posting (เฟส 3) ----------

    enum class PostStage { UploadingVideo, UploadingCover, Publishing }

    /** อัปโหลดคลิป (mp4 ที่บีบแล้ว) + รูปปก แล้วสร้างแถวใน videos */
    suspend fun postVideo(
        file: java.io.File,
        cover: ByteArray?,
        caption: String,
        sound: com.flicko.app.create.SoundChoice? = null,
        onStage: (PostStage) -> Unit,
    ) {
        val client = requireApi()
        if (myId.isEmpty()) throw ApiException.NotSignedIn()
        val folder = myId.lowercase()
        val name = java.util.UUID.randomUUID().toString().lowercase()
        val videoPath = "$folder/$name.mp4"
        val coverPath = "$folder/$name.jpg"

        onStage(PostStage.UploadingVideo)
        client.upload("videos", videoPath, file, "video/mp4")
        val videoUrl = client.publicUrl("videos", videoPath)

        var coverUrl: String? = null
        if (cover != null) {
            onStage(PostStage.UploadingCover)
            client.upload("videos", coverPath, cover, "image/jpeg")
            coverUrl = client.publicUrl("videos", coverPath)
        }

        onStage(PostStage.Publishing)
        val row = JSONObject().apply {
            put("author_id", myId)
            put("video_url", videoUrl)
            put("caption", caption.take(2200))
            put("sound_title", sound?.title ?: "original sound")
            put("sound_artist", sound?.artist ?: me.username)
            put("sound_hue", sound?.hue?.toDouble() ?: Math.random())
            coverUrl?.let { put("thumbnail_url", it) }
            // เซิร์ฟเวอร์ใช้ชื่อเพลงของต้นฉบับให้เอง
            sound?.soundId?.let { put("sound_id", it) }
        }
        try {
            client.insert("videos", row)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            client.removeObjects("videos", listOf(videoPath, coverPath))
            throw e
        }
        refreshFeeds()
        loadProfile(myId)
    }

    suspend fun deleteVideo(video: Video): Boolean = try {
        val client = requireApi()
        client.delete("videos", listOf(Q.eq("id", video.id), Q.eq("author_id", myId)))
        val paths = listOfNotNull(
            SupabaseApi.storagePath(video.videoUrl, "videos"),
            video.thumbnail?.let { SupabaseApi.storagePath(it, "videos") },
        )
        client.removeObjects("videos", paths)
        removeVideoLocally(video.id)
        toastRes = R.string.safety_deleted
        true
    } catch (e: Exception) {
        if (e is CancellationException) throw e
        toastRes = R.string.error_actionFailed
        false
    }

    // ---------- Safety (เฟส 3) ----------

    suspend fun report(videoId: String?, userId: String?, commentId: String?, reason: String, details: String): Boolean = try {
        val row = JSONObject().apply {
            put("reason", reason)
            put("details", details.take(500))
            videoId?.let { put("video_id", it) }
            userId?.let { put("reported_user_id", it) }
            commentId?.let { put("comment_id", it) }
        }
        requireApi().insert("reports", row)
        toastRes = R.string.safety_reportThanks
        true
    } catch (e: Exception) {
        if (e is CancellationException) throw e
        toastRes = R.string.error_actionFailed
        false
    }

    suspend fun hideVideo(videoId: String) {
        removeVideoLocally(videoId)
        try {
            requireApi().insert("hidden_videos", JSONObject().put("video_id", videoId))
            toastRes = R.string.safety_hidden
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_actionFailed
        }
    }

    fun isBlocked(userId: String): Boolean = users[userId]?.blockedByMe ?: false

    suspend fun setBlocked(userId: String, blocked: Boolean): Boolean {
        if (userId == myId || userId.isEmpty()) return false
        return try {
            val client = requireApi()
            if (blocked) {
                client.insert("blocks", JSONObject().put("blocked_id", userId))
                runCatching { client.delete("follows", listOf(Q.eq("follower_id", myId), Q.eq("followee_id", userId))) }
                toastRes = R.string.safety_blocked
            } else {
                client.delete("blocks", listOf(Q.eq("blocker_id", myId), Q.eq("blocked_id", userId)))
                toastRes = R.string.safety_unblocked
            }
            followOverride.remove(userId)
            users[userId]?.let { users[userId] = it.copy(blockedByMe = blocked, followedByMe = if (blocked) false else it.followedByMe) }
            if (blocked) {
                videosById.values.filter { it.authorId == userId }.map { it.id }.forEach { removeVideoLocally(it) }
                profileVideoIds[userId] = emptyList()
            }
            refreshFeeds()
            true
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_actionFailed
            false
        }
    }

    private fun removeVideoLocally(videoId: String) {
        forYouIds = forYouIds - videoId
        followingFeedIds = followingFeedIds - videoId
        popularIds = popularIds - videoId
        likedIds = likedIds - videoId
        savedIds = savedIds - videoId
        profileVideoIds.keys.toList().forEach { owner ->
            val ids = profileVideoIds[owner].orEmpty()
            if (videoId in ids) profileVideoIds[owner] = ids - videoId
        }
        videosById.remove(videoId)
    }

    // ---------- Discover ----------

    fun hashtagStats(): List<HashtagStat> {
        val counts = mutableMapOf<String, Int>()
        val views = mutableMapOf<String, Int>()
        for (video in videosById.values) {
            for (tag in hashtags(video.caption)) {
                counts[tag] = (counts[tag] ?: 0) + 1
                views[tag] = (views[tag] ?: 0) + video.viewCount
            }
        }
        return counts.map { (tag, count) -> HashtagStat(tag, count, views[tag] ?: 0) }
            .sortedWith(compareByDescending<HashtagStat> { it.viewCount }.thenBy { it.tag })
    }

    suspend fun search(query: String): SearchResults {
        val safe = Q.sanitize(query.trim().lowercase().trimStart('#', '@'))
        if (safe.isEmpty()) return SearchResults()
        var foundUsers: List<UserProfile> = emptyList()
        var foundVideos: List<Video> = emptyList()
        try {
            val client = requireApi()
            foundUsers = profiles(
                client.select(
                    "profile_stats",
                    listOf(
                        "select" to "*",
                        "or" to "(username.ilike.*$safe*,display_name.ilike.*$safe*)",
                        "onboarded" to "is.true",
                        "limit" to "20",
                    ),
                ),
            )
            foundUsers.forEach { users[it.id] = it }
            foundVideos = videos(
                client.select(
                    "video_feed",
                    listOf("select" to "*", "caption" to "ilike.*$safe*", "order" to "view_count.desc", "limit" to "30"),
                ),
            )
            ingest(foundVideos)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_network
        }
        return SearchResults(foundUsers, hashtagStats().filter { it.tag.contains(safe) }, foundVideos)
    }

    /** คลิปทั้งหมดที่มี #แท็ก นี้ (กรองซ้ำในเครื่องให้ตรงทั้งคำ) */
    suspend fun videosWithTag(tag: String): List<Video> {
        val safe = Q.sanitize(tag.lowercase())
        val client = api ?: return emptyList()
        if (safe.isEmpty()) return emptyList()
        return try {
            val found = videos(
                client.select(
                    "video_feed",
                    listOf("select" to "*", "caption" to "ilike.*#$safe*", "order" to "view_count.desc", "limit" to "90"),
                ),
            ).filter { hashtags(it.caption).contains(safe) }
            ingest(found)
            found
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_network
            emptyList()
        }
    }

    /** คลิปทั้งหมดที่ใช้เพลง/เสียงเดียวกัน */
    suspend fun videosWithSound(soundId: String): List<Video> {
        val client = api ?: return emptyList()
        return try {
            val found = videos(
                client.select(
                    "video_feed",
                    listOf(
                        "select" to "*",
                        Q.eq("sound_id", soundId),
                        "order" to "view_count.desc",
                        "limit" to "90",
                    ),
                ),
            )
            ingest(found)
            found
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            toastRes = R.string.error_network
            emptyList()
        }
    }

    companion object {
        val reportReasons = listOf("spam", "nudity", "violence", "harassment", "hate", "minor_safety", "self_harm", "other")

        fun hashtags(caption: String): List<String> =
            caption.split(' ', '\n')
                .filter { it.startsWith("#") }
                .map { word -> word.drop(1).filter { it.isLetterOrDigit() || it == '_' }.lowercase() }
                .filter { it.isNotEmpty() }
    }
}
