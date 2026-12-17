package com.flicko.app.data

import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.flicko.app.R
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter

val LocalAuth = staticCompositionLocalOf<AuthService> { error("AuthService not provided") }

sealed interface AuthPhase {
    data object Loading : AuthPhase
    data object NeedsServer : AuthPhase
    data object SignedOut : AuthPhase
    data class AwaitingEmailConfirmation(val email: String) : AuthPhase
    data object NeedsOnboarding : AuthPhase
    data object SignedIn : AuthPhase
}

/** สถานะการล็อกอินของทั้งแอป */
class AuthService(application: Application) : AndroidViewModel(application) {
    val secure = SecureStore(application)
    val api = SupabaseApi.shared(application)

    var phase: AuthPhase by mutableStateOf(AuthPhase.Loading)
        private set
    var me: UserProfile? by mutableStateOf(null)
        private set
    var email: String? by mutableStateOf(null)
        private set
    var isBusy: Boolean by mutableStateOf(false)
        private set
    @get:StringRes
    var errorRes: Int? by mutableStateOf(null)
    var errorRaw: String? by mutableStateOf(null)
    var serverHost: String by mutableStateOf("")
        private set

    private var bootstrapped = false

    fun bootstrap() {
        if (bootstrapped) return
        bootstrapped = true
        viewModelScope.launch {
            val config = BackendConfigStore.load(secure)
            if (config == null) {
                phase = AuthPhase.NeedsServer
                return@launch
            }
            serverHost = config.host
            api.configure(config)
            val session = api.currentSession()
            if (session == null) {
                phase = AuthPhase.SignedOut
                return@launch
            }
            email = session.email
            loadMe(session.userId)
        }
    }

    fun saveServer(url: String, key: String) {
        val config = BackendConfigStore.make(url, key)
        if (config == null) {
            errorRes = R.string.server_invalid
            return
        }
        BackendConfigStore.save(secure, config)
        serverHost = config.host
        api.configure(config)
        errorRes = null
        phase = AuthPhase.SignedOut
    }

    private suspend fun loadMe(userId: String) {
        var targetId = userId
        if (targetId.isEmpty()) {
            targetId = try {
                api.refreshSession().userId
            } catch (e: Exception) {
                phase = AuthPhase.SignedOut
                return
            }
        }
        try {
            val rows = api.select("profile_stats", listOf("select" to "*", Q.eq("id", targetId)))
            if (rows.length() == 0) {
                me = UserProfile(id = targetId, username = "", displayName = "", onboarded = false)
                phase = AuthPhase.NeedsOnboarding
                return
            }
            val profile = UserProfile.fromJson(rows.getJSONObject(0))
            me = profile
            phase = if (profile.onboarded) AuthPhase.SignedIn else AuthPhase.NeedsOnboarding
        } catch (e: ApiException.NotSignedIn) {
            phase = AuthPhase.SignedOut
        } catch (e: Exception) {
            errorRes = errorResFor(e)
            phase = if (me == null) AuthPhase.SignedOut else AuthPhase.SignedIn
        }
    }

    // ---------- Email ----------

    fun signIn(email: String, password: String) = launchWork {
        val session = api.signIn(email.trim(), password)
        this.email = session.email
        loadMe(session.userId)
    }

    fun signUp(email: String, password: String, username: String, displayName: String, birthDate: LocalDate) {
        if (!isOldEnough(birthDate)) {
            errorRes = R.string.auth_error_under13
            return
        }
        val trimmed = email.trim()
        val metadata = mapOf(
            "username" to username.lowercase(),
            "display_name" to displayName,
            "birth_date" to birthDate.format(DateTimeFormatter.ISO_LOCAL_DATE),
        )
        launchWork {
            val session = api.signUp(trimmed, password, metadata)
            if (session != null) {
                this.email = session.email
                loadMe(session.userId)
            } else {
                phase = AuthPhase.AwaitingEmailConfirmation(trimmed)
            }
        }
    }

    // ---------- Google (OAuth + PKCE ผ่านเบราว์เซอร์) ----------

    /** ตั้งค่า api ถ้ายังไม่ได้ตั้ง (เช่นแอปถูกเปิดจาก deep link ตอนยังไม่ bootstrap) */
    private fun ensureConfigured() {
        if (serverHost.isNotEmpty()) return
        BackendConfigStore.load(secure)?.let {
            api.configure(it)
            serverHost = it.host
        }
    }

    /** คืน Intent ที่เปิดหน้า Google ในเบราว์เซอร์ (ผลลัพธ์กลับมาทาง deep link flicko://auth-callback) */
    suspend fun googleSignInIntent(): Intent? {
        ensureConfigured()
        clearError()
        if (api.isProviderEnabled("google") == false) {
            errorRes = R.string.auth_error_googleDisabled
            return null
        }
        return try {
            val verifier = Pkce.verifier()
            secure.put(VERIFIER_KEY, verifier)
            val url = api.authorizeUrl("google", Pkce.challenge(verifier))
            Intent(Intent.ACTION_VIEW, Uri.parse(url))
        } catch (e: Exception) {
            errorRes = errorResFor(e)
            null
        }
    }

    /** deep link: ?code= (Google) หรือ #access_token= (ยืนยันอีเมล) */
    fun handleDeepLink(uri: Uri) {
        if (uri.scheme != "flicko") return
        ensureConfigured()
        val params = mutableMapOf<String, String>()
        uri.queryParameterNames.forEach { name -> uri.getQueryParameter(name)?.let { params[name] = it } }
        uri.encodedFragment?.let { fragment ->
            Uri.parse("flicko://x?$fragment").let { parsed ->
                parsed.queryParameterNames.forEach { name -> parsed.getQueryParameter(name)?.let { params[name] = it } }
            }
        }
        val errorText = params["error_description"] ?: params["error"]
        if (errorText != null) {
            errorRes = R.string.error_generic
            errorRaw = errorText
            return
        }
        val code = params["code"]
        if (code != null) {
            val verifier = secure.get(VERIFIER_KEY)
            if (verifier == null) {
                errorRes = R.string.error_generic
                return
            }
            launchWork {
                val session = api.exchangeCode(code, verifier)
                secure.put(VERIFIER_KEY, null)
                this.email = session.email
                loadMe(session.userId)
            }
            return
        }
        val access = params["access_token"] ?: return
        val refresh = params["refresh_token"] ?: return
        val expiresIn = params["expires_in"]?.toLongOrNull() ?: 3600L
        launchWork {
            val session = api.adoptSession(access, refresh, expiresIn)
            this.email = session.email
            loadMe(session.userId)
        }
    }

    // ---------- Onboarding (อายุ 13+) ----------

    fun completeOnboarding(username: String, displayName: String, birthDate: LocalDate) {
        if (!isOldEnough(birthDate)) {
            errorRes = R.string.auth_error_under13
            return
        }
        launchWork {
            api.rpc(
                "complete_onboarding",
                JSONObject().apply {
                    put("p_username", username.lowercase())
                    put("p_display_name", displayName)
                    put("p_birth_date", birthDate.format(DateTimeFormatter.ISO_LOCAL_DATE))
                },
            )
            me?.id?.let { loadMe(it) }
        }
    }

    fun signOut(onDone: () -> Unit = {}) {
        viewModelScope.launch {
            api.signOut()
            me = null
            email = null
            phase = AuthPhase.SignedOut
            onDone()
        }
    }

    fun backToSignIn() {
        phase = AuthPhase.SignedOut
    }

    fun clearError() {
        errorRes = null
        errorRaw = null
    }

    private fun launchWork(work: suspend () -> Unit) {
        viewModelScope.launch {
            isBusy = true
            clearError()
            try {
                work()
            } catch (e: Exception) {
                errorRes = errorResFor(e)
                if (errorRes == R.string.error_generic) {
                    errorRaw = (e as? ApiException.Server)?.serverMessage ?: e.message
                }
            } finally {
                isBusy = false
            }
        }
    }

    companion object {
        private const val VERIFIER_KEY = "auth.pkce.verifier"

        fun isOldEnough(birthDate: LocalDate): Boolean = !birthDate.isAfter(LocalDate.now().minusYears(13))

        @StringRes
        fun errorResFor(error: Throwable): Int {
            val message = when (error) {
                is ApiException.Server -> error.serverMessage
                else -> error.message ?: ""
            }.lowercase()
            return when {
                "flicko_under_13" in message || "database error saving new user" in message -> R.string.auth_error_under13
                "flicko_username_taken" in message || "duplicate key" in message -> R.string.auth_error_usernameTaken
                "flicko_username_invalid" in message || "profiles_username_check" in message -> R.string.auth_error_usernameInvalid
                "invalid login credentials" in message -> R.string.auth_error_invalidCredentials
                "email not confirmed" in message -> R.string.auth_error_emailNotConfirmed
                "already registered" in message || "already exists" in message -> R.string.auth_error_emailTaken
                "password" in message -> R.string.auth_error_weakPassword
                "provider is not enabled" in message || "unsupported provider" in message -> R.string.auth_error_googleDisabled
                "rate limit" in message -> R.string.auth_error_rateLimit
                error is ApiException.Network -> R.string.error_network
                error is ApiException.NotConfigured -> R.string.server_invalid
                else -> R.string.error_generic
            }
        }
    }
}
