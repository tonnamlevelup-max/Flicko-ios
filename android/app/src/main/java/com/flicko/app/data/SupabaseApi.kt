package com.flicko.app.data

import android.content.Context
import android.net.Uri
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom

data class AuthSession(
    val accessToken: String,
    val refreshToken: String,
    val expiresAtMillis: Long,
    val userId: String,
    val email: String?,
) {
    fun toJson(): String = JSONObject().apply {
        put("access_token", accessToken)
        put("refresh_token", refreshToken)
        put("expires_at_millis", expiresAtMillis)
        put("user_id", userId)
        email?.let { put("email", it) }
    }.toString()

    companion object {
        fun fromJson(text: String): AuthSession? = try {
            val json = JSONObject(text)
            AuthSession(
                accessToken = json.getString("access_token"),
                refreshToken = json.getString("refresh_token"),
                expiresAtMillis = json.optLong("expires_at_millis", 0L),
                userId = json.optStringOrNull("user_id") ?: "",
                email = json.optStringOrNull("email"),
            )
        } catch (e: Exception) {
            null
        }
    }
}

sealed class ApiException(message: String) : Exception(message) {
    class NotConfigured : ApiException("Server is not configured")
    class NotSignedIn : ApiException("Not signed in")
    class Network(message: String) : ApiException(message)
    class Server(val status: Int, val serverMessage: String) : ApiException("$status: $serverMessage")
}

object Pkce {
    fun verifier(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        return base64Url(bytes)
    }

    fun challenge(verifier: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(Charsets.US_ASCII))
        return base64Url(digest)
    }

    private fun base64Url(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
}

/** ตัวช่วยสร้าง query ของ PostgREST */
object Q {
    fun eq(column: String, value: String) = column to "eq.$value"

    /** ตัดอักขระที่มีความหมายพิเศษใน filter ของ PostgREST ออก */
    fun sanitize(text: String): String = text.filterNot { it in ",()*%\"'\\:" }
}

/**
 * ไคลเอนต์ Supabase แบบเบา (Auth + PostgREST) ด้วย HttpURLConnection
 * token เก็บใน SecureStore (เข้ารหัสด้วย Keystore)
 */
class SupabaseApi(private val secure: SecureStore) {
    private var config: BackendConfig? = null
    private var session: AuthSession? = null
    private val refreshLock = Mutex()

    fun configure(newConfig: BackendConfig) {
        config = newConfig
        if (session == null) {
            session = secure.get(SESSION_KEY)?.let { AuthSession.fromJson(it) }
        }
    }

    fun currentSession(): AuthSession? = session

    private fun store(newSession: AuthSession?) {
        session = newSession
        secure.put(SESSION_KEY, newSession?.toJson())
    }

    // ---------- Auth ----------

    /** คืน null ถ้าต้องยืนยันอีเมลก่อน */
    suspend fun signUp(email: String, password: String, metadata: Map<String, String>): AuthSession? {
        val body = JSONObject().apply {
            put("email", email)
            put("password", password)
            put("data", JSONObject(metadata))
        }
        val text = send("POST", "auth/v1/signup", listOf("redirect_to" to REDIRECT_URL), body.toString(), authorized = false)
        val parsed = parseSession(text) ?: return null
        store(parsed)
        return parsed
    }

    suspend fun signIn(email: String, password: String): AuthSession {
        val body = JSONObject().apply {
            put("email", email)
            put("password", password)
        }
        val text = send("POST", "auth/v1/token", listOf("grant_type" to "password"), body.toString(), authorized = false)
        val parsed = parseSession(text) ?: throw ApiException.Server(500, "No session in response")
        store(parsed)
        return parsed
    }

    suspend fun exchangeCode(code: String, verifier: String): AuthSession {
        val body = JSONObject().apply {
            put("auth_code", code)
            put("code_verifier", verifier)
        }
        val text = send("POST", "auth/v1/token", listOf("grant_type" to "pkce"), body.toString(), authorized = false)
        val parsed = parseSession(text) ?: throw ApiException.Server(500, "No session in response")
        store(parsed)
        return parsed
    }

    /** ลิงก์ยืนยันอีเมลแบบ implicit: flicko://auth-callback#access_token=...&refresh_token=... */
    suspend fun adoptSession(accessToken: String, refreshToken: String, expiresInSeconds: Long): AuthSession {
        val expiresAt = System.currentTimeMillis() + expiresInSeconds * 1000
        store(AuthSession(accessToken, refreshToken, expiresAt, "", null))
        val user = JSONObject(send("GET", "auth/v1/user"))
        val final = AuthSession(accessToken, refreshToken, expiresAt, user.optStringOrNull("id") ?: "", user.optStringOrNull("email"))
        store(final)
        return final
    }

    fun authorizeUrl(provider: String, codeChallenge: String): String {
        val current = config ?: throw ApiException.NotConfigured()
        return Uri.parse(current.url + "/auth/v1/authorize").buildUpon()
            .appendQueryParameter("provider", provider)
            .appendQueryParameter("redirect_to", REDIRECT_URL)
            .appendQueryParameter("code_challenge", codeChallenge)
            .appendQueryParameter("code_challenge_method", "s256")
            .build()
            .toString()
    }

    suspend fun signOut() {
        if (session != null) {
            runCatching { send("POST", "auth/v1/logout", body = "{}") }
        }
        store(null)
    }

    private fun parseSession(text: String): AuthSession? {
        val json = try {
            JSONObject(text)
        } catch (e: Exception) {
            return null
        }
        val access = json.optStringOrNull("access_token") ?: return null
        val refresh = json.optStringOrNull("refresh_token") ?: return null
        val expiresIn = json.optLong("expires_in", 3600L)
        val user = json.optJSONObject("user")
        return AuthSession(
            accessToken = access,
            refreshToken = refresh,
            expiresAtMillis = System.currentTimeMillis() + expiresIn * 1000,
            userId = user?.optStringOrNull("id") ?: "",
            email = user?.optStringOrNull("email"),
        )
    }

    private suspend fun validSession(): AuthSession {
        val current = session ?: throw ApiException.NotSignedIn()
        if (current.expiresAtMillis - System.currentTimeMillis() > 60_000) return current
        return refreshSession()
    }

    suspend fun refreshSession(): AuthSession = refreshLock.withLock {
        val current = session ?: throw ApiException.NotSignedIn()
        // มีคนอื่น refresh ไปแล้วระหว่างรอ lock
        if (current.expiresAtMillis - System.currentTimeMillis() > 60_000 && current.userId.isNotEmpty()) {
            return@withLock current
        }
        val body = JSONObject().put("refresh_token", current.refreshToken).toString()
        try {
            val text = send("POST", "auth/v1/token", listOf("grant_type" to "refresh_token"), body, authorized = false)
            val renewed = parseSession(text) ?: throw ApiException.Server(500, "No session in refresh response")
            store(renewed)
            renewed
        } catch (e: ApiException.Server) {
            if (e.status == 400 || e.status == 401) {
                store(null)
                throw ApiException.NotSignedIn()
            }
            throw e
        }
    }

    // ---------- REST ----------

    suspend fun select(resource: String, query: List<Pair<String, String>>): JSONArray =
        JSONArray(send("GET", "rest/v1/$resource", query))

    suspend fun insert(table: String, body: JSONObject) {
        send("POST", "rest/v1/$table", body = body.toString(), prefer = "return=minimal")
    }

    suspend fun delete(table: String, query: List<Pair<String, String>>) {
        send("DELETE", "rest/v1/$table", query, prefer = "return=minimal")
    }

    suspend fun rpc(function: String, body: JSONObject) {
        send("POST", "rest/v1/rpc/$function", body = body.toString())
    }

    /** เรียก RPC แล้วคืนผลลัพธ์ดิบ (JSON) */
    suspend fun rpcText(function: String, body: JSONObject = JSONObject()): String =
        send("POST", "rest/v1/rpc/$function", body = body.toString())

    // ---------- Realtime ----------

    /** token ที่ยังไม่หมดอายุ (ต่ออายุให้ถ้าใกล้หมด) */
    suspend fun accessToken(): String = validSession().accessToken

    /** wss://<project>.supabase.co/realtime/v1/websocket?apikey=...&vsn=1.0.0 */
    fun realtimeUrl(): String {
        val current = config ?: throw ApiException.NotConfigured()
        return Uri.parse(current.url.replaceFirst("https://", "wss://") + "/realtime/v1/websocket").buildUpon()
            .appendQueryParameter("apikey", current.key)
            .appendQueryParameter("vsn", "1.0.0")
            .build()
            .toString()
    }

    // ---------- Storage ----------

    /** อัปโหลดไฟล์ไปที่ bucket (โฟลเดอร์แรกต้องเป็น user id ตาม policy) */
    suspend fun upload(bucket: String, path: String, file: java.io.File, contentType: String) {
        upload(bucket, path, file.length(), contentType) { output -> file.inputStream().use { it.copyTo(output) } }
    }

    suspend fun upload(bucket: String, path: String, bytes: ByteArray, contentType: String) {
        upload(bucket, path, bytes.size.toLong(), contentType) { output -> output.write(bytes) }
    }

    private suspend fun upload(
        bucket: String,
        path: String,
        length: Long,
        contentType: String,
        isRetry: Boolean = false,
        writer: (java.io.OutputStream) -> Unit,
    ) {
        val current = config ?: throw ApiException.NotConfigured()
        val token = validSession().accessToken
        val url = current.url + "/storage/v1/object/$bucket/$path"
        val (status, text) = withContext(Dispatchers.IO) {
            val connection = try {
                (URL(url).openConnection() as HttpURLConnection)
            } catch (e: IOException) {
                throw ApiException.Network(e.message ?: "network error")
            }
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = 20_000
                connection.readTimeout = 300_000
                connection.doOutput = true
                connection.setFixedLengthStreamingMode(length)
                connection.setRequestProperty("apikey", current.key)
                connection.setRequestProperty("Authorization", "Bearer $token")
                connection.setRequestProperty("Content-Type", contentType)
                connection.setRequestProperty("x-upsert", "false")
                connection.setRequestProperty("cache-control", "max-age=31536000")
                connection.outputStream.use { writer(it) }
                val code = connection.responseCode
                val stream = if (code in 200..299) connection.inputStream else connection.errorStream
                code to (stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: "")
            } catch (e: IOException) {
                throw ApiException.Network(e.message ?: "network error")
            } finally {
                connection.disconnect()
            }
        }
        if (status == 401 && !isRetry) {
            refreshSession()
            upload(bucket, path, length, contentType, isRetry = true, writer = writer)
            return
        }
        if (status !in 200..299) throw ApiException.Server(status, errorMessage(text))
    }

    /** ลบทีละไฟล์ (DELETE แบบไม่มี body เพราะ HttpURLConnection ไม่รองรับ DELETE ที่มี body) */
    suspend fun removeObjects(bucket: String, paths: List<String>) {
        paths.forEach { path -> runCatching { send("DELETE", "storage/v1/object/$bucket/$path") } }
    }

    fun publicUrl(bucket: String, path: String): String {
        val current = config ?: throw ApiException.NotConfigured()
        return current.url + "/storage/v1/object/public/$bucket/$path"
    }

    /** เซิร์ฟเวอร์เปิดการล็อกอินด้วย provider นี้หรือยัง (null = เช็กไม่ได้) */
    suspend fun isProviderEnabled(provider: String): Boolean? = try {
        val json = JSONObject(send("GET", "auth/v1/settings", authorized = false))
        json.optJSONObject("external")?.takeIf { it.has(provider) }?.optBoolean(provider)
    } catch (e: Exception) {
        null
    }

    // ---------- HTTP ----------

    private suspend fun send(
        method: String,
        path: String,
        query: List<Pair<String, String>> = emptyList(),
        body: String? = null,
        authorized: Boolean = true,
        prefer: String? = null,
        isRetry: Boolean = false,
    ): String {
        val current = config ?: throw ApiException.NotConfigured()
        val token = if (authorized) validSession().accessToken else null
        val builder = Uri.parse(current.url + "/" + path).buildUpon()
        query.forEach { (name, value) -> builder.appendQueryParameter(name, value) }
        val url = builder.build().toString()

        val (status, text) = withContext(Dispatchers.IO) {
            val connection = try {
                (URL(url).openConnection() as HttpURLConnection)
            } catch (e: IOException) {
                throw ApiException.Network(e.message ?: "network error")
            }
            try {
                connection.requestMethod = method
                connection.connectTimeout = 20_000
                connection.readTimeout = 30_000
                connection.setRequestProperty("apikey", current.key)
                connection.setRequestProperty("Content-Type", "application/json")
                connection.setRequestProperty("Accept", "application/json")
                prefer?.let { connection.setRequestProperty("Prefer", it) }
                token?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
                if (body != null) {
                    connection.doOutput = true
                    connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                }
                val code = connection.responseCode
                val stream = if (code in 200..299) connection.inputStream else connection.errorStream
                val responseText = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
                code to responseText
            } catch (e: IOException) {
                throw ApiException.Network(e.message ?: "network error")
            } finally {
                connection.disconnect()
            }
        }

        if (status == 401 && authorized && !isRetry) {
            refreshSession()
            return send(method, path, query, body, authorized, prefer, isRetry = true)
        }
        if (status !in 200..299) {
            throw ApiException.Server(status, errorMessage(text))
        }
        return text
    }

    private fun errorMessage(text: String): String {
        return try {
            val json = JSONObject(text)
            listOf("message", "msg", "error_description", "error")
                .firstNotNullOfOrNull { key -> json.optStringOrNull(key)?.takeIf { it.isNotEmpty() } }
                ?: text
        } catch (e: Exception) {
            text
        }
    }

    companion object {
        const val REDIRECT_URL = "flicko://auth-callback"

        /** ตำแหน่งไฟล์ใน bucket จาก public URL (ใช้ตอนลบคลิป) */
        fun storagePath(publicUrl: String, bucket: String): String? {
            val marker = "/storage/v1/object/public/$bucket/"
            val index = publicUrl.indexOf(marker)
            if (index < 0) return null
            return publicUrl.substring(index + marker.length).ifEmpty { null }
        }
        private const val SESSION_KEY = "auth.session"

        @Volatile
        private var instance: SupabaseApi? = null

        /**
         * ตัวเดียวทั้งโปรเซส (แอป + งานเช็กเบื้องหลัง) กัน refresh token ซ้อนกัน
         * ซึ่งจะทำให้ Supabase ตัด session และผู้ใช้ถูกล็อกเอาต์
         */
        fun shared(context: Context): SupabaseApi =
            instance ?: synchronized(this) {
                instance ?: SupabaseApi(SecureStore(context.applicationContext)).also { instance = it }
            }
    }
}
