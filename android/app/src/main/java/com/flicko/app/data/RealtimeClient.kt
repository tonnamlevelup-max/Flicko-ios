package com.flicko.app.data

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import kotlin.coroutines.resume

/**
 * ไคลเอนต์ Supabase Realtime แบบเบา (Phoenix channel ผ่าน WebSocket ของ OkHttp)
 * ฟังเฉพาะแถวใหม่ใน messages / notifications ที่ส่งถึงเรา แล้วแจ้งชื่อตารางกลับไป (บน main thread)
 * หลุดเมื่อไหร่จะต่อใหม่เอง (รอนานขึ้นเรื่อยๆ สูงสุด 30 วินาที)
 */
class RealtimeClient(private val scope: CoroutineScope) {
    private val http = OkHttpClient()
    private var loop: Job? = null
    private var socket: WebSocket? = null
    private var ref = 0

    fun start(api: SupabaseApi, userId: String, onChange: (String) -> Unit) {
        stop()
        loop = scope.launch {
            var attempt = 0
            while (isActive) {
                try {
                    runOnce(api, userId, onChange)
                    attempt = 0
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    attempt += 1
                }
                delay(minOf(30, 2 * maxOf(1, attempt)) * 1_000L)
            }
        }
    }

    fun stop() {
        loop?.cancel()
        loop = null
        socket?.close(1000, null)
        socket = null
    }

    private fun nextRef(): String {
        ref += 1
        return ref.toString()
    }

    /** ต่อ 1 รอบ จบเมื่อ socket ปิด/ผิดพลาด */
    private suspend fun runOnce(api: SupabaseApi, userId: String, onChange: (String) -> Unit) {
        val url = api.realtimeUrl()
        var token = api.accessToken()
        val topic = "realtime:flicko-inbox-$userId"
        val joinRef = nextRef()

        suspendCancellableCoroutine<Unit> { continuation ->
            val listener = object : WebSocketListener() {
                override fun onOpen(webSocket: WebSocket, response: Response) {
                    val changes = JSONArray()
                        .put(change("messages", userId))
                        .put(change("notifications", userId))
                        // อีกฝั่งกดอีโมจิให้ข้อความที่เราส่ง
                        .put(
                            JSONObject()
                                .put("event", "UPDATE")
                                .put("schema", "public")
                                .put("table", "messages")
                                .put("filter", "sender_id=eq.$userId"),
                        )
                        // แชตกลุ่ม: เซิร์ฟเวอร์กรองตามสิทธิ์ (RLS) ส่งมาเฉพาะกลุ่มที่เราอยู่
                        .put(
                            JSONObject()
                                .put("event", "INSERT")
                                .put("schema", "public")
                                .put("table", "group_messages"),
                        )
                    val join = JSONObject()
                        .put("topic", topic)
                        .put("event", "phx_join")
                        .put(
                            "payload",
                            JSONObject()
                                .put(
                                    "config",
                                    JSONObject()
                                        .put("broadcast", JSONObject().put("ack", false).put("self", false))
                                        .put("presence", JSONObject().put("key", ""))
                                        .put("postgres_changes", changes)
                                        .put("private", false),
                                )
                                .put("access_token", token),
                        )
                        .put("ref", joinRef)
                        .put("join_ref", joinRef)
                    webSocket.send(join.toString())
                }

                override fun onMessage(webSocket: WebSocket, text: String) {
                    val json = runCatching { JSONObject(text) }.getOrNull() ?: return
                    when (json.optString("event")) {
                        "postgres_changes" -> {
                            val table = json.optJSONObject("payload")?.optJSONObject("data")?.optString("table").orEmpty()
                            if (table.isNotEmpty()) scope.launch(Dispatchers.Main) { onChange(table) }
                        }
                        "phx_reply" -> {
                            val status = json.optJSONObject("payload")?.optString("status")
                            if (status == "error" && json.optString("ref") == joinRef) webSocket.close(1000, null)
                        }
                        "phx_error", "phx_close" -> webSocket.close(1000, null)
                    }
                }

                override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                    if (continuation.isActive) continuation.resume(Unit)
                }

                override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                    if (continuation.isActive) continuation.resume(Unit)
                }
            }
            val ws = http.newWebSocket(Request.Builder().url(url).build(), listener)
            socket = ws

            // heartbeat ทุก 25 วินาที + ส่ง token ใหม่เมื่อถูกต่ออายุ
            val heartbeat = scope.launch {
                while (isActive) {
                    delay(25_000)
                    ws.send(
                        JSONObject().put("topic", "phoenix").put("event", "heartbeat")
                            .put("payload", JSONObject()).put("ref", nextRef()).toString(),
                    )
                    val fresh = runCatching { withContext(Dispatchers.Main) { api.accessToken() } }.getOrNull()
                    if (fresh != null && fresh != token) {
                        token = fresh
                        ws.send(
                            JSONObject().put("topic", topic).put("event", "access_token")
                                .put("payload", JSONObject().put("access_token", fresh)).put("ref", nextRef()).toString(),
                        )
                    }
                }
            }
            continuation.invokeOnCancellation {
                heartbeat.cancel()
                ws.close(1000, null)
            }
        }
        socket = null
        throw IllegalStateException("realtime closed")
    }

    private fun change(table: String, userId: String): JSONObject = JSONObject()
        .put("event", "INSERT")
        .put("schema", "public")
        .put("table", table)
        .put("filter", "recipient_id=eq.$userId")
}
