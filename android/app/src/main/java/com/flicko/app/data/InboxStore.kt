package com.flicko.app.data

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

val LocalInbox = staticCompositionLocalOf<InboxStore> { error("InboxStore not provided") }

/**
 * กล่องข้อความ: แจ้งเตือนในแอป + ข้อความส่วนตัว + ตัวเลขยังไม่อ่าน
 * ข้อมูลใหม่มาทาง Realtime ทันทีถ้าเชื่อมต่อได้ และเช็กซ้ำทุก 30 วินาทีเผื่อหลุด
 */
class InboxStore(application: Application) : AndroidViewModel(application) {
    var notifications: List<AppNotification> by mutableStateOf(emptyList())
        private set
    var conversations: List<Conversation> by mutableStateOf(emptyList())
        private set
    val threads = mutableStateMapOf<String, List<ChatMessage>>()
    var unreadNotifications: Int by mutableStateOf(0)
        private set
    var unreadMessages: Int by mutableStateOf(0)
        private set
    var isLoadingNotifications: Boolean by mutableStateOf(false)
        private set
    var isLoadingConversations: Boolean by mutableStateOf(false)
        private set
    var groups: List<GroupConversation> by mutableStateOf(emptyList())
        private set
    val groupThreads = mutableStateMapOf<String, List<GroupMessage>>()

    /** แชตกลุ่มที่เปิดอยู่ */
    var openGroupId: String? = null

    /** เพิ่มขึ้นเมื่อผู้ใช้แตะแจ้งเตือน → หน้าแอปเปิดแท็บ Inbox */
    var openRequest: Int by mutableStateOf(0)
        private set

    fun requestOpen() {
        openRequest += 1
    }

    /** แชตที่เปิดอยู่ (ให้ Realtime โหลดข้อความใหม่ของห้องนี้ทันที) */
    var openThreadId: String? = null

    val badgeCount: Int get() = unreadNotifications + unreadMessages

    private var api: SupabaseApi? = null
    private var myId: String = ""
    private val realtime = RealtimeClient(viewModelScope)
    private var pollJob: Job? = null

    fun start(api: SupabaseApi, myId: String) {
        if (myId.isEmpty() || myId == this.myId) return
        stop()
        this.api = api
        this.myId = myId
        BackgroundCheck.schedule(getApplication())
        realtime.start(api, myId) { table -> viewModelScope.launch { handleChange(table) } }
        pollJob = viewModelScope.launch {
            while (isActive) {
                refreshCounts()
                openGroupId?.let { loadGroupThread(it) }
                delay(30_000)
            }
        }
    }

    fun stop() {
        realtime.stop()
        pollJob?.cancel()
        pollJob = null
        myId = ""
        notifications = emptyList()
        conversations = emptyList()
        threads.clear()
        groups = emptyList()
        groupThreads.clear()
        openGroupId = null
        unreadNotifications = 0
        unreadMessages = 0
        openThreadId = null
    }

    private suspend fun handleChange(table: String) {
        refreshCounts()
        if (table == "messages") {
            loadConversations()
            openThreadId?.let { loadThread(it) }
        } else if (table == "group_messages") {
            loadGroups()
            openGroupId?.let { loadGroupThread(it) }
        } else if (table == "notifications" && notifications.isNotEmpty()) {
            loadNotifications()
        }
    }

    private inline fun <T> quietly(block: () -> T): T? = try {
        block()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        null
    }

    suspend fun refreshCounts() {
        val client = api ?: return
        if (myId.isEmpty()) return
        val text = quietly { client.rpcText("inbox_counts") } ?: return
        val json = runCatching { JSONObject(text) }.getOrNull() ?: return
        unreadNotifications = json.optInt("notifications", 0)
        unreadMessages = json.optInt("messages", 0)
        BackgroundCheck.remember(getApplication(), unreadNotifications, unreadMessages)
    }

    suspend fun loadNotifications() {
        val client = api ?: return
        isLoadingNotifications = notifications.isEmpty()
        val array = quietly {
            client.select("notification_feed", listOf("select" to "*", "order" to "created_at.desc", "limit" to "100"))
        }
        if (array != null) notifications = parse(array) { AppNotification.fromJson(it) }
        isLoadingNotifications = false
    }

    suspend fun markNotificationsRead() {
        val client = api ?: return
        if (unreadNotifications == 0) return
        unreadNotifications = 0
        BackgroundCheck.remember(getApplication(), 0, unreadMessages)
        quietly { client.rpc("mark_notifications_read", JSONObject()) }
    }

    suspend fun loadConversations() {
        val client = api ?: return
        isLoadingConversations = conversations.isEmpty()
        val array = quietly { client.select("conversations", listOf("select" to "*")) }
        if (array != null) {
            conversations = parse(array) { Conversation.fromJson(it) }.sortedByDescending { it.lastAtMillis }
        }
        isLoadingConversations = false
    }

    fun conversation(otherId: String): Conversation? = conversations.firstOrNull { it.otherId == otherId }

    suspend fun loadThread(otherId: String) {
        val client = api ?: return
        val filter = "(and(sender_id.eq.$myId,recipient_id.eq.$otherId),and(sender_id.eq.$otherId,recipient_id.eq.$myId))"
        val array = quietly {
            client.select("messages", listOf("select" to "*", "or" to filter, "order" to "created_at.asc", "limit" to "300"))
        } ?: return
        val rows = parse(array) { ChatMessage.fromJson(it) }
        val pending = threads[otherId].orEmpty().filter { it.isPending }
        threads[otherId] = rows + pending
        if (rows.any { it.senderId == otherId && !it.isRead }) {
            quietly { client.rpc("mark_thread_read", JSONObject().put("p_other", otherId)) }
            refreshCounts()
            conversations = conversations.map { if (it.otherId == otherId) it.copy(unreadCount = 0) else it }
        }
    }

    /** ส่งข้อความ: โชว์ทันทีแบบรอส่ง แล้วโหลดห้องใหม่เมื่อส่งสำเร็จ */
    suspend fun send(otherId: String, body: String): Boolean {
        val client = api ?: return false
        val text = body.trim().take(1000)
        if (text.isEmpty()) return false
        val temp = ChatMessage(
            id = "pending-" + UUID.randomUUID(),
            senderId = myId,
            recipientId = otherId,
            body = text,
            createdAtMillis = System.currentTimeMillis(),
            isRead = false,
            isPending = true,
        )
        threads[otherId] = threads[otherId].orEmpty() + temp
        val ok = quietly {
            client.insert("messages", JSONObject().put("recipient_id", otherId).put("body", text))
            true
        } ?: false
        threads[otherId] = threads[otherId].orEmpty().filterNot { it.id == temp.id }
        if (ok) {
            loadThread(otherId)
            loadConversations()
        }
        return ok
    }

    /** กดอีโมจิให้ข้อความที่ได้รับ (null = เอาออก) เปลี่ยนบนจอทันที แล้วค่อยส่งไปเซิร์ฟเวอร์ */
    suspend fun react(message: ChatMessage, otherId: String, reaction: String?) {
        val client = api ?: return
        if (message.recipientId != myId) return
        val previous = message.reaction
        setReaction(otherId, message.id, reaction)
        val ok = quietly {
            client.rpc("react_message", JSONObject().put("p_message", message.id).put("p_reaction", reaction ?: JSONObject.NULL))
            true
        } ?: false
        if (!ok) setReaction(otherId, message.id, previous)
    }

    private fun setReaction(otherId: String, messageId: String, reaction: String?) {
        threads[otherId] = threads[otherId].orEmpty().map { if (it.id == messageId) it.copy(reaction = reaction) else it }
    }

    // ---- Group chat ----

    suspend fun loadGroups() {
        val client = api ?: return
        val array = quietly { client.select("group_conversations", listOf("select" to "*")) } ?: return
        groups = parse(array) { GroupConversation.fromJson(it) }.sortedByDescending { it.lastAtMillis }
    }

    fun group(groupId: String): GroupConversation? = groups.firstOrNull { it.groupId == groupId }

    suspend fun loadGroupThread(groupId: String) {
        val client = api ?: return
        val array = quietly {
            client.select(
                "group_message_feed",
                listOf("select" to "*", "group_id" to "eq.$groupId", "order" to "created_at.desc", "limit" to "300"),
            )
        } ?: return
        val rows = parse(array) { GroupMessage.fromJson(it) }.reversed()
        val pending = groupThreads[groupId].orEmpty().filter { it.isPending }
        groupThreads[groupId] = rows + pending
        val known = group(groupId)
        if (known == null || known.unreadCount > 0) {
            quietly { client.rpc("mark_group_read", JSONObject().put("p_group", groupId)) }
            groups = groups.map { if (it.groupId == groupId) it.copy(unreadCount = 0) else it }
            refreshCounts()
        }
    }

    suspend fun sendGroup(groupId: String, body: String, me: UserProfile): Boolean {
        val client = api ?: return false
        val text = body.trim().take(1000)
        if (text.isEmpty()) return false
        val temp = GroupMessage(
            id = "pending-" + UUID.randomUUID(),
            groupId = groupId,
            senderId = me.id,
            body = text,
            createdAtMillis = System.currentTimeMillis(),
            senderUsername = me.username,
            senderDisplayName = me.displayName,
            senderAvatarHue = me.avatarHue,
            senderAvatarUrl = me.avatarUrl,
            isPending = true,
        )
        groupThreads[groupId] = groupThreads[groupId].orEmpty() + temp
        val ok = quietly {
            client.insert("group_messages", JSONObject().put("group_id", groupId).put("body", text))
            true
        } ?: false
        groupThreads[groupId] = groupThreads[groupId].orEmpty().filterNot { it.id == temp.id }
        if (ok) {
            loadGroupThread(groupId)
            loadGroups()
        }
        return ok
    }

    /** สร้างกลุ่ม (ไม่รวมเรา สูงสุด 30 คน) คืน id กลุ่ม */
    suspend fun createGroup(name: String, members: List<String>): String? {
        val client = api ?: return null
        val cleaned = name.trim().take(50)
        if (cleaned.isEmpty() || members.isEmpty()) return null
        val body = JSONObject().put("p_name", cleaned).put("p_members", JSONArray(members.take(30)))
        val text = quietly { client.rpcText("create_group", body) } ?: return null
        val id = text.trim().trim('"')
        if (id.isEmpty()) return null
        loadGroups()
        return id
    }

    suspend fun addGroupMembers(groupId: String, members: List<String>): Boolean {
        val client = api ?: return false
        val ok = quietly {
            client.rpc("add_group_members", JSONObject().put("p_group", groupId).put("p_members", JSONArray(members)))
            true
        } ?: false
        if (ok) loadGroups()
        return ok
    }

    suspend fun leaveGroup(groupId: String): Boolean {
        val client = api ?: return false
        val ok = quietly {
            client.rpc("leave_group", JSONObject().put("p_group", groupId))
            true
        } ?: false
        if (ok) {
            groups = groups.filterNot { it.groupId == groupId }
            groupThreads.remove(groupId)
            refreshCounts()
        }
        return ok
    }

    suspend fun groupMembers(groupId: String): List<UserProfile> {
        val client = api ?: return emptyList()
        val text = quietly { client.rpcText("group_members", JSONObject().put("p_group", groupId)) } ?: return emptyList()
        val array = runCatching { JSONArray(text) }.getOrNull() ?: return emptyList()
        return parse(array) { UserProfile.fromJson(it) }
    }

    private fun <T> parse(array: JSONArray, mapper: (JSONObject) -> T): List<T> =
        (0 until array.length()).mapNotNull { index -> runCatching { mapper(array.getJSONObject(index)) }.getOrNull() }
}
