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
        unreadNotifications = 0
        unreadMessages = 0
        openThreadId = null
    }

    private suspend fun handleChange(table: String) {
        refreshCounts()
        if (table == "messages") {
            loadConversations()
            openThreadId?.let { loadThread(it) }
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

    private fun <T> parse(array: JSONArray, mapper: (JSONObject) -> T): List<T> =
        (0 until array.length()).mapNotNull { index -> runCatching { mapper(array.getJSONObject(index)) }.getOrNull() }
}
