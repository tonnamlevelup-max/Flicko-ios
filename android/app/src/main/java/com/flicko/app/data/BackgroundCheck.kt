package com.flicko.app.data

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.flicko.app.MainActivity
import com.flicko.app.R
import kotlinx.coroutines.CancellationException
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/**
 * แจ้งเตือนตอนปิดแอป แบบไม่ต้องใช้ Firebase:
 * WorkManager เช็กจำนวนที่ยังไม่อ่านประมาณทุก 15 นาที (ขั้นต่ำของ Android)
 * ถ้ามีมากกว่าที่เห็นครั้งล่าสุด → ขึ้นแจ้งเตือนในเครื่อง
 * ไม่ใช่แบบทันที (ระบบอาจเลื่อนออกไปตอนประหยัดแบต) แต่ฟรีและไม่ต้องตั้งค่าอะไรเพิ่ม
 */
object BackgroundCheck {
    private const val WORK_NAME = "flicko-inbox-check"
    private const val PREFS = "flicko_background"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_NOTIFICATIONS = "last_notifications"
    private const val KEY_MESSAGES = "last_messages"
    private const val CHANNEL_ID = "activity"
    private const val NOTIFICATION_ID = 1001

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean = prefs(context).getBoolean(KEY_ENABLED, true)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
        if (enabled) schedule(context) else cancel(context)
    }

    fun schedule(context: Context) {
        val manager = WorkManager.getInstance(context.applicationContext)
        if (!isEnabled(context)) {
            manager.cancelUniqueWork(WORK_NAME)
            return
        }
        val request = PeriodicWorkRequestBuilder<InboxCheckWorker>(15, TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        manager.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /** ตอนออกจากระบบ: หยุดเช็กและลืมตัวเลขเดิม */
    fun cancel(context: Context) {
        WorkManager.getInstance(context.applicationContext).cancelUniqueWork(WORK_NAME)
        NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    fun forget(context: Context) {
        prefs(context).edit().remove(KEY_NOTIFICATIONS).remove(KEY_MESSAGES).apply()
    }

    /** แอปเปิดอยู่เห็นตัวเลขแล้ว → จำไว้ จะได้ไม่แจ้งซ้ำ */
    fun remember(context: Context, notifications: Int, messages: Int) {
        prefs(context).edit().putInt(KEY_NOTIFICATIONS, notifications).putInt(KEY_MESSAGES, messages).apply()
        if (notifications == 0 && messages == 0) NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
    }

    fun needsPermission(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED

    /** เช็ก 1 รอบ คืน true ถ้าสำเร็จ */
    suspend fun check(context: Context): Boolean {
        if (!isEnabled(context)) return true
        val secure = SecureStore(context.applicationContext)
        val config = BackendConfigStore.load(secure) ?: return true
        val api = SupabaseApi.shared(context)
        api.configure(config)
        if (api.currentSession() == null) return true
        val text = try {
            api.rpcText("inbox_counts")
        } catch (e: CancellationException) {
            throw e
        } catch (e: ApiException.NotSignedIn) {
            return true
        } catch (e: Exception) {
            return false
        }
        val json = runCatching { JSONObject(text) }.getOrNull() ?: return false
        val notifications = json.optInt("notifications", 0)
        val messages = json.optInt("messages", 0)
        val prefs = prefs(context)
        val newNotifications = notifications - prefs.getInt(KEY_NOTIFICATIONS, 0)
        val newMessages = messages - prefs.getInt(KEY_MESSAGES, 0)
        remember(context, notifications, messages)
        if (newNotifications > 0 || newMessages > 0) {
            post(context, maxOf(0, newNotifications), maxOf(0, newMessages))
        }
        return true
    }

    private fun post(context: Context, notifications: Int, messages: Int) {
        if (needsPermission(context)) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, context.getString(R.string.notify_channel), NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val parts = buildList {
            if (messages > 0) add(context.getString(R.string.notify_messages, messages.toString()))
            if (notifications > 0) add(context.getString(R.string.notify_activity, notifications.toString()))
        }
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(MainActivity.EXTRA_OPEN_INBOX, true)
        val pending = PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(context.getString(R.string.app_name))
            .setContentText(parts.joinToString(" · "))
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (e: SecurityException) {
            // ผู้ใช้ปิดสิทธิ์แจ้งเตือนไว้
        }
    }
}

class InboxCheckWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result =
        if (BackgroundCheck.check(applicationContext)) Result.success() else Result.retry()
}
