package com.flicko.app

import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import com.flicko.app.profile.LanguageManager
import com.flicko.app.ui.FlickoTheme

class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.BLACK),
        )
        super.onCreate(savedInstanceState)
        // ค่าเริ่มต้นเป็นภาษาอังกฤษ (ผู้ใช้เปลี่ยนเป็นไทยได้ในหน้าตั้งค่า)
        LanguageManager.ensureDefault()
        setContent {
            FlickoTheme {
                FlickoApp()
            }
        }
    }
}
