package com.flicko.app.feed

import android.content.Context
import android.net.Uri
import androidx.annotation.DrawableRes
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.flicko.app.R
import com.flicko.app.data.Video

/** แปลง URL ของคลิปเป็น Uri ที่ ExoPlayer เล่นได้ */
object VideoSources {
    private const val BUNDLE_PREFIX = "bundle://"

    fun uri(context: Context, videoUrl: String): Uri? {
        if (videoUrl.startsWith(BUNDLE_PREFIX)) {
            val name = videoUrl.removePrefix(BUNDLE_PREFIX).substringBeforeLast('.')
            val resId = rawResource(name) ?: return null
            return Uri.parse("android.resource://${context.packageName}/$resId")
        }
        return Uri.parse(videoUrl)
    }

    private fun rawResource(name: String): Int? = when (name) {
        "clip1" -> R.raw.clip1
        "clip2" -> R.raw.clip2
        "clip3" -> R.raw.clip3
        "clip4" -> R.raw.clip4
        "clip5" -> R.raw.clip5
        "clip6" -> R.raw.clip6
        else -> null
    }

    @DrawableRes
    fun thumbnail(name: String?): Int? = when (name) {
        "thumb_clip1" -> R.drawable.thumb_clip1
        "thumb_clip2" -> R.drawable.thumb_clip2
        "thumb_clip3" -> R.drawable.thumb_clip3
        "thumb_clip4" -> R.drawable.thumb_clip4
        "thumb_clip5" -> R.drawable.thumb_clip5
        "thumb_clip6" -> R.drawable.thumb_clip6
        else -> null
    }
}

/**
 * จัดการ ExoPlayer ของฟีด: สร้างไว้เฉพาะคลิปก่อนหน้า 1 + ปัจจุบัน + ถัดไป 2 (preload ผ่านแคช)
 * คลิปปัจจุบันเล่นวนซ้ำ คลิปอื่นหยุดไว้ที่เฟรมแรก
 */
class FeedPlayerPool(private val context: Context) {
    val players = mutableStateMapOf<String, ExoPlayer>()

    var isUserPaused by mutableStateOf(false)
        private set

    private var currentId: String? = null
    private var isActive: Boolean = false

    fun update(videos: List<Video>, currentIndex: Int, active: Boolean) {
        isActive = active
        if (currentIndex !in videos.indices) {
            pauseAll()
            return
        }
        val lower = maxOf(0, currentIndex - KEEP_BEHIND)
        val upper = minOf(videos.lastIndex, currentIndex + PRELOAD_AHEAD)
        val window = videos.subList(lower, upper + 1)
        val keepIds = window.map { it.id }.toSet()

        val staleIds = players.keys.filter { it !in keepIds }
        staleIds.forEach { removePlayer(it) }
        window.forEach { video ->
            if (!players.containsKey(video.id)) createPlayer(video)
        }

        val newId = videos[currentIndex].id
        if (newId != currentId) {
            isUserPaused = false
            players[newId]?.seekTo(0L)
            currentId = newId
        }
        applyPlayback()
    }

    fun togglePause() {
        isUserPaused = !isUserPaused
        applyPlayback()
    }

    fun pauseAll() {
        players.values.forEach { it.pause() }
    }

    fun releaseAll() {
        players.keys.toList().forEach { removePlayer(it) }
        currentId = null
    }

    private fun applyPlayback() {
        players.forEach { (id, player) ->
            val shouldPlay = id == currentId && isActive && !isUserPaused
            if (shouldPlay) player.play() else player.pause()
        }
    }

    @OptIn(UnstableApi::class)
    private fun createPlayer(video: Video) {
        val uri = VideoSources.uri(context, video.videoUrl) ?: return
        val player = ExoPlayer.Builder(context)
            .setMediaSourceFactory(VideoCache.mediaSourceFactory(context))
            .build().apply {
            setMediaItem(MediaItem.fromUri(uri))
            repeatMode = Player.REPEAT_MODE_ONE
            playWhenReady = false
            prepare() // เริ่มโหลดล่วงหน้า
        }
        players[video.id] = player
    }

    private fun removePlayer(id: String) {
        players.remove(id)?.release()
    }

    private companion object {
        const val KEEP_BEHIND = 1
        const val PRELOAD_AHEAD = 2
    }
}
