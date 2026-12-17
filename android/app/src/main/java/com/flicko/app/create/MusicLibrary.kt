package com.flicko.app.create

import android.content.Context
import androidx.annotation.RawRes
import com.flicko.app.R
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** เพลงบรรเลงของ Flicko Studio (แต่งเองทั้งหมด ฝังมากับแอป) id ต้องตรงกับตาราง music_tracks */
data class MusicTrack(
    val id: String,
    val title: String,
    val hue: Float,
    @RawRes val resId: Int,
    val durationSeconds: Int = 30,
) {
    /** ที่อยู่ภายในแอป ใช้แทนลิงก์คลิปต้นฉบับใน SoundChoice */
    val link: String get() = MusicLibrary.SCHEME + id

    val soundChoice: SoundChoice
        get() = SoundChoice(title = title, artist = MusicLibrary.ARTIST, hue = hue, sourceUrl = link, soundId = id)
}

object MusicLibrary {
    const val ARTIST = "Flicko Studio"
    const val SCHEME = "flicko-music://"

    val tracks: List<MusicTrack> = listOf(
        MusicTrack("cde3f9c7-b8ee-4ce8-87e6-d1868180f4bc", "Neon Drift", 0.78f, R.raw.music_neon_drift),
        MusicTrack("905fa01c-20c5-4360-8d13-20a1b81a5d0b", "Sunny Steps", 0.12f, R.raw.music_sunny_steps),
        MusicTrack("a108395f-b743-49a2-980c-2521748557bc", "Lo-fi Nap", 0.58f, R.raw.music_lofi_nap),
        MusicTrack("61fd8575-ff9f-4377-801d-41c36de7f180", "Hype Train", 0.98f, R.raw.music_hype_train),
        MusicTrack("3224d035-91a7-41c9-947c-6d08543e8c7e", "Chill Wave", 0.50f, R.raw.music_chill_wave),
        MusicTrack("451e5844-ecfb-4b38-a893-a89e745387b9", "Bounce Pop", 0.88f, R.raw.music_bounce_pop),
    )

    fun track(id: String?): MusicTrack? {
        val key = id?.lowercase() ?: return null
        return tracks.firstOrNull { it.id == key }
    }

    fun trackForLink(link: String): MusicTrack? =
        if (link.startsWith(SCHEME)) track(link.removePrefix(SCHEME)) else null

    /** คัดลอกเพลงจากในแอปออกมาเป็นไฟล์ (Transformer / ExoPlayer ใช้ไฟล์ได้ง่ายกว่า) */
    suspend fun file(context: Context, track: MusicTrack): File? = withContext(Dispatchers.IO) {
        val dir = File(context.cacheDir, "flicko-music").apply { mkdirs() }
        val target = File(dir, "${track.id}.m4a")
        if (target.length() > 0) return@withContext target
        runCatching {
            val temp = File(dir, "${track.id}.part")
            context.resources.openRawResource(track.resId).use { input -> temp.outputStream().use { input.copyTo(it) } }
            if (!temp.renameTo(target)) {
                temp.delete()
                return@runCatching null
            }
            target
        }.getOrNull()
    }
}

/** เลือกเพลงจากคลัง: แตะปุ่มเล่นเพื่อฟังตัวอย่าง แล้วกด "ใช้" */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@androidx.compose.runtime.Composable
fun MusicPickerSheet(currentId: String?, onDismiss: () -> Unit, onPick: (MusicTrack) -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var playingId by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf<String?>(null) }
    val player = androidx.compose.runtime.remember {
        androidx.media3.exoplayer.ExoPlayer.Builder(context).build()
    }
    androidx.compose.runtime.DisposableEffect(player) {
        onDispose { player.release() }
    }
    fun toggle(track: MusicTrack) {
        if (playingId == track.id) {
            player.pause()
            playingId = null
            return
        }
        val uri = android.net.Uri.parse("android.resource://${context.packageName}/${track.resId}")
        player.setMediaItem(androidx.media3.common.MediaItem.fromUri(uri))
        player.prepare()
        player.play()
        playingId = track.id
    }

    androidx.compose.material3.ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = com.flicko.app.ui.FlickoColors.Surface,
    ) {
        androidx.compose.foundation.layout.Column(
            modifier = androidx.compose.ui.Modifier.padding(start = 16.dp, end = 16.dp, bottom = 24.dp),
        ) {
            androidx.compose.material3.Text(
                androidx.compose.ui.res.stringResource(R.string.music_title),
                color = androidx.compose.ui.graphics.Color.White,
                fontSize = 17.sp,
                fontWeight = androidx.compose.ui.text.font.FontWeight.Bold,
                modifier = androidx.compose.ui.Modifier.padding(bottom = 8.dp),
            )
            MusicLibrary.tracks.forEach { track ->
                MusicRow(
                    track = track,
                    isPlaying = playingId == track.id,
                    isCurrent = currentId == track.id,
                    onToggle = { toggle(track) },
                    onUse = {
                        player.pause()
                        onPick(track)
                    },
                )
            }
            androidx.compose.material3.Text(
                androidx.compose.ui.res.stringResource(R.string.music_footer),
                color = com.flicko.app.ui.FlickoColors.TextTertiary,
                fontSize = 12.sp,
                modifier = androidx.compose.ui.Modifier.padding(top = 10.dp),
            )
        }
    }
}

@androidx.compose.runtime.Composable
private fun MusicRow(track: MusicTrack, isPlaying: Boolean, isCurrent: Boolean, onToggle: () -> Unit, onUse: () -> Unit) {
    val color = androidx.compose.ui.graphics.Color.hsv(track.hue * 360f, 0.55f, 0.85f)
    androidx.compose.foundation.layout.Row(
        verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
        modifier = androidx.compose.ui.Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp),
    ) {
        androidx.compose.foundation.layout.Box(
            contentAlignment = androidx.compose.ui.Alignment.Center,
            modifier = androidx.compose.ui.Modifier
                .size(48.dp)
                .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
                .background(color)
                .clickable(onClick = onToggle),
        ) {
            androidx.compose.material3.Icon(
                imageVector = if (isPlaying) androidx.compose.material.icons.Icons.Filled.Pause else androidx.compose.material.icons.Icons.Filled.PlayArrow,
                contentDescription = androidx.compose.ui.res.stringResource(if (isPlaying) R.string.music_pause else R.string.music_preview),
                tint = androidx.compose.ui.graphics.Color.White,
            )
        }
        androidx.compose.foundation.layout.Column(
            modifier = androidx.compose.ui.Modifier
                .weight(1f)
                .padding(horizontal = 12.dp),
        ) {
            androidx.compose.material3.Text(
                track.title + if (isCurrent) "  ✓" else "",
                color = androidx.compose.ui.graphics.Color.White,
                fontSize = 15.sp,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
            )
            androidx.compose.material3.Text(
                MusicLibrary.ARTIST + " · 0:" + track.durationSeconds,
                color = com.flicko.app.ui.FlickoColors.TextSecondary,
                fontSize = 12.sp,
            )
        }
        androidx.compose.foundation.layout.Box(
            contentAlignment = androidx.compose.ui.Alignment.Center,
            modifier = androidx.compose.ui.Modifier
                .height(30.dp)
                .clip(androidx.compose.foundation.shape.RoundedCornerShape(50))
                .background(com.flicko.app.ui.FlickoColors.Brand)
                .clickable(onClick = onUse)
                .padding(horizontal = 14.dp),
        ) {
            androidx.compose.material3.Text(
                androidx.compose.ui.res.stringResource(R.string.music_use),
                color = androidx.compose.ui.graphics.Color.White,
                fontSize = 13.sp,
                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
            )
        }
    }
}
