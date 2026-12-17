package com.flicko.app.create

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.annotation.StringRes
import androidx.media3.common.Effect
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Brightness
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbAdjustment
import androidx.media3.effect.RgbFilter
import androidx.media3.effect.TextureOverlay
import com.flicko.app.R
import com.google.common.collect.ImmutableList
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** ฟิลเตอร์สีของคลิป */
enum class VideoFilter(@StringRes val titleRes: Int) {
    None(R.string.filter_none),
    Vivid(R.string.filter_vivid),
    Warm(R.string.filter_warm),
    Cool(R.string.filter_cool),
    Fade(R.string.filter_fade),
    Chrome(R.string.filter_chrome),
    Mono(R.string.filter_mono),
    Noir(R.string.filter_noir),
}

/** ตำแหน่งข้อความบนคลิป */
enum class TextPosition(@StringRes val titleRes: Int) {
    Top(R.string.editor_textPos_top),
    Center(R.string.editor_textPos_center),
    Bottom(R.string.editor_textPos_bottom),
}

/** การแต่งคลิปที่ผู้ใช้เลือก */
data class EditStyle(
    val filter: VideoFilter = VideoFilter.None,
    val text: String = "",
    val textPosition: TextPosition = TextPosition.Center,
) {
    val trimmedText: String get() = text.trim()

    companion object {
        const val TEXT_LIMIT = 60
    }
}

/** เสียงที่เลือกจากหน้าเพลง ("ใช้เสียงนี้") */
data class SoundChoice(
    val title: String,
    val artist: String,
    val hue: Float,
    val sourceUrl: String,
    /** กลุ่มเสียงของต้นฉบับ (คลิปใหม่จะไปอยู่หน้าเพลงเดียวกัน) */
    val soundId: String? = null,
) {
    val displayTitle: String get() = if (artist.isEmpty()) title else "$title · $artist"
}

@androidx.annotation.OptIn(UnstableApi::class)
object VideoEffects {
    const val OUTPUT_HEIGHT = 960

    /**
     * เอฟเฟกต์ทั้งหมดของคลิป: ย่อเป็นความสูง 960 → ฟิลเตอร์ → ข้อความ
     * ใช้ทั้งพรีวิว (ExoPlayer.setVideoEffects) และตอนบีบไฟล์ (Transformer) ให้ได้ภาพเหมือนกัน
     */
    fun effects(style: EditStyle, outputWidth: Int): List<Effect> {
        val list = mutableListOf<Effect>(Presentation.createForHeight(OUTPUT_HEIGHT))
        list.addAll(filterEffects(style.filter))
        val text = style.trimmedText
        if (text.isNotEmpty() && outputWidth > 0) {
            val bitmap = textBitmap(text, style.textPosition, outputWidth, OUTPUT_HEIGHT)
            list.add(OverlayEffect(ImmutableList.of<TextureOverlay>(BitmapOverlay.createStaticBitmapOverlay(bitmap))))
        }
        return list
    }

    private fun filterEffects(filter: VideoFilter): List<Effect> = when (filter) {
        VideoFilter.None -> emptyList()
        VideoFilter.Vivid -> listOf(HslAdjustment.Builder().adjustSaturation(35f).build(), Contrast(0.08f))
        VideoFilter.Warm -> listOf(RgbAdjustment.Builder().setRedScale(1.12f).setGreenScale(1.02f).setBlueScale(0.86f).build())
        VideoFilter.Cool -> listOf(RgbAdjustment.Builder().setRedScale(0.88f).setGreenScale(1.0f).setBlueScale(1.14f).build())
        VideoFilter.Fade -> listOf(HslAdjustment.Builder().adjustSaturation(-25f).build(), Contrast(-0.18f), Brightness(0.06f))
        VideoFilter.Chrome -> listOf(HslAdjustment.Builder().adjustSaturation(18f).build(), Contrast(0.18f))
        VideoFilter.Mono -> listOf(RgbFilter.createGrayscaleFilter())
        VideoFilter.Noir -> listOf(RgbFilter.createGrayscaleFilter(), Contrast(0.35f))
    }

    /** ความกว้างหลังย่อเป็นความสูง 960 (คิดจากขนาดที่แสดงจริง รวมการหมุน) */
    suspend fun outputWidth(context: Context, uri: Uri): Int = withContext(Dispatchers.IO) {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            val (shownWidth, shownHeight) = if (rotation == 90 || rotation == 270) height to width else width to height
            if (shownWidth <= 0 || shownHeight <= 0) {
                540
            } else {
                // ตัวเข้ารหัสต้องการขนาดเลขคู่
                ((OUTPUT_HEIGHT.toFloat() * shownWidth / shownHeight).toInt() / 2) * 2
            }
        } catch (e: Exception) {
            540
        } finally {
            retriever.release()
        }
    }

    /** วาดข้อความ (ตัวหนาสีขาว พื้นดำโปร่ง) เป็นภาพขนาดเท่าเฟรม */
    private fun textBitmap(text: String, position: TextPosition, width: Int, height: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val fontSize = width * 0.07f
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = fontSize
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val maxWidth = (width * 0.84f).toInt()
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, maxWidth)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .build()
        val textHeight = layout.height.toFloat()
        val top = when (position) {
            TextPosition.Top -> height * 0.14f
            TextPosition.Center -> (height - textHeight) / 2f
            TextPosition.Bottom -> height * 0.72f - textHeight
        }
        var lineWidth = 0f
        for (line in 0 until layout.lineCount) lineWidth = maxOf(lineWidth, layout.getLineWidth(line))
        val padding = fontSize * 0.45f
        val box = RectF(
            (width - lineWidth) / 2f - padding,
            top - padding * 0.6f,
            (width + lineWidth) / 2f + padding,
            top + textHeight + padding * 0.6f,
        )
        val background = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(115, 0, 0, 0) }
        canvas.drawRoundRect(box, padding, padding, background)
        canvas.save()
        canvas.translate((width - maxWidth) / 2f, top)
        layout.draw(canvas)
        canvas.restore()
        return bitmap
    }

    /** ดาวน์โหลดคลิปต้นฉบับมาเก็บไว้ (ใช้ดึงเสียง) */
    suspend fun downloadSound(context: Context, url: String): File? = withContext(Dispatchers.IO) {
        // เพลงจากคลังของ Flicko: ใช้ไฟล์ในแอป ไม่ต้องโหลด
        MusicLibrary.trackForLink(url)?.let { return@withContext MusicLibrary.file(context, it) }
        // ร่างที่เก็บเสียงจากไฟล์ในเครื่อง
        if (url.startsWith("file:")) return@withContext File(android.net.Uri.parse(url).path ?: "").takeIf { it.length() > 0 }
        val digest = MessageDigest.getInstance("SHA-256").digest(url.toByteArray())
        val name = digest.joinToString("") { "%02x".format(it) }
        val dir = File(context.cacheDir, "flicko-sounds").apply { mkdirs() }
        val target = File(dir, "$name.mp4")
        if (target.length() > 0) return@withContext target
        runCatching {
            val connection = URL(url).openConnection() as HttpURLConnection
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            try {
                if (connection.responseCode !in 200..299) return@runCatching null
                val temp = File(dir, "$name.part")
                connection.inputStream.use { input -> temp.outputStream().use { input.copyTo(it) } }
                if (!temp.renameTo(target)) {
                    temp.delete()
                    return@runCatching null
                }
                target
            } finally {
                connection.disconnect()
            }
        }.getOrNull()
    }
}

/** Duet (อัดคู่ข้างกัน) / Stitch (ต่อท้ายช่วงแรกของคลิปอื่น) */
data class RemixChoice(
    val kind: Kind,
    val sourceUrl: String,
    val username: String,
    val soundTitle: String,
    val soundArtist: String,
    val soundHue: Float,
    val soundId: String? = null,
) {
    enum class Kind { Duet, Stitch }

    val defaultCaption: String get() = "#" + kind.name.lowercase() + " @" + username + " "

    /** Duet ใช้เสียงต้นฉบับ (คลิปไปอยู่ในหน้าเพลงเดียวกัน) */
    val sound: SoundChoice? get() = if (kind == Kind.Duet) SoundChoice(soundTitle, soundArtist, soundHue, sourceUrl, soundId) else null

    companion object {
        /** ช่วงแรกของต้นฉบับที่ใช้ใน Stitch */
        const val STITCH_MS = 5_000L
    }
}
