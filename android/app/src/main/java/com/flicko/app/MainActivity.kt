package com.flicko.app

import android.content.Intent
import android.content.pm.ActivityInfo
import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.appcompat.app.AppCompatActivity
import com.flicko.app.data.AppStore
import com.flicko.app.data.AuthService
import com.flicko.app.data.InboxStore
import com.flicko.app.profile.LanguageManager
import com.flicko.app.ui.FlickoTheme

class MainActivity : AppCompatActivity() {
    private val auth: AuthService by viewModels()
    private val store: AppStore by viewModels()
    private val inbox: InboxStore by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.BLACK),
        )
        super.onCreate(savedInstanceState)
        // ค่าเริ่มต้นเป็นภาษาอังกฤษ (ผู้ใช้เปลี่ยนเป็นไทยได้ในหน้าตั้งค่า)
        LanguageManager.ensureDefault()
        // มือถือล็อกแนวตั้ง แท็บเล็ต (จอกว้าง 600dp ขึ้นไป) หมุนได้ตามผู้ใช้
        if (resources.configuration.smallestScreenWidthDp >= 600) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        }
        if (savedInstanceState == null) {
            handleLink(intent)
            handleOpenInbox(intent)
        }
        setContent {
            FlickoTheme {
                FlickoRoot(auth = auth, store = store, inbox = inbox)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleLink(intent)
        handleOpenInbox(intent)
    }

    private fun handleOpenInbox(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_OPEN_INBOX, false) == true) {
            intent.removeExtra(EXTRA_OPEN_INBOX)
            inbox.requestOpen()
        }
    }

    companion object {
        const val EXTRA_OPEN_INBOX = "open_inbox"
    }

    /** flicko://auth-callback?code=... (Google) หรือ #access_token=... (ยืนยันอีเมล) */
    private fun handleLink(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.scheme == "flicko") {
            auth.handleDeepLink(data)
            intent.data = null
        }
    }
}
