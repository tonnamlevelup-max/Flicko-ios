package com.flicko.app.create

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.OverlaySettings
import androidx.media3.common.VideoCompositorSettings
import androidx.media3.common.util.Size
import androidx.media3.effect.StaticOverlaySettings
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

class VideoTooLargeException : Exception("Video is too large")

/**
 * ต่อช่วงที่อัด / ตัดช่วง / บีบเป็น mp4 ด้วย Media3 Transformer
 * ต้องเรียกจาก main thread (Transformer ใช้ Looper ของเธรดที่สร้าง)
 */
@androidx.annotation.OptIn(UnstableApi::class)
object VideoProcessing {
    /** ไฟล์ที่อัปโหลดได้ไม่เกิน 50 MB (ข้อจำกัด Supabase ฟรี) เผื่อไว้ที่ 45 MB */
    private const val MAX_UPLOAD_BYTES = 45L * 1024 * 1024

    fun tempFile(context: Context, prefix: String, ext: String): File =
        File(context.cacheDir, "$prefix-${UUID.randomUUID()}.$ext")

    /** ต่อหลายช่วงจากกล้องเป็นไฟล์เดียว (บีบไปพร้อมกัน) */
    suspend fun merge(context: Context, files: List<File>): File {
        val items = files.map { file -> edited(Uri.fromFile(file), null, null) }
        val output = tempFile(context, "flicko-merged", "mp4")
        export(context, Composition.Builder(EditedMediaItemSequence(items)).build(), output, 3_000_000)
        return output
    }

    /**
     * ตัดช่วง + ฟิลเตอร์/ข้อความ + บีบเป็น mp4 ความสูง 960 px ถ้ายังใหญ่เกินจะลดบิตเรตอีกรอบ
     * ถ้าเลือก "ใช้เสียงนี้" จะตัดเสียงไมค์ทิ้งแล้วใช้เสียงจากคลิปต้นฉบับ (วนซ้ำถ้าสั้นกว่า)
     */
    suspend fun exportForUpload(
        context: Context,
        source: Uri,
        startMs: Long,
        endMs: Long,
        style: EditStyle = EditStyle(),
        outputWidth: Int = 540,
        soundFile: File? = null,
    ): File {
        for (bitrate in listOf(2_500_000, 1_200_000)) {
            val output = tempFile(context, "flicko-upload", "mp4")
            val video = editedStyled(source, startMs, endMs, style, outputWidth, removeAudio = soundFile != null)
            val sequences = mutableListOf(EditedMediaItemSequence(listOf(video)))
            if (soundFile != null) {
                val audio = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(soundFile)))
                    .setRemoveVideo(true)
                    .build()
                sequences.add(EditedMediaItemSequence(listOf(audio), /* isLooping= */ true))
            }
            val composition = Composition.Builder(sequences).build()
            export(context, composition, output, bitrate)
            if (output.length() in 1..MAX_UPLOAD_BYTES) return output
            output.delete()
        }
        throw VideoTooLargeException()
    }

    private fun editedStyled(
        uri: Uri,
        startMs: Long,
        endMs: Long,
        style: EditStyle,
        outputWidth: Int,
        removeAudio: Boolean,
    ): EditedMediaItem {
        val item = MediaItem.Builder()
            .setUri(uri)
            .setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionMs(startMs)
                    .setEndPositionMs(endMs)
                    .build(),
            )
            .build()
        return EditedMediaItem.Builder(item)
            .setRemoveAudio(removeAudio)
            .setEffects(Effects(listOf(), VideoEffects.effects(style, outputWidth)))
            .build()
    }

    private fun edited(uri: Uri, startMs: Long?, endMs: Long?): EditedMediaItem {
        val builder = MediaItem.Builder().setUri(uri)
        if (startMs != null && endMs != null) {
            builder.setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionMs(startMs)
                    .setEndPositionMs(endMs)
                    .build(),
            )
        }
        return EditedMediaItem.Builder(builder.build())
            .setEffects(Effects(listOf(), listOf(Presentation.createForHeight(960))))
            .build()
    }

    // ---------- Duet / Stitch ----------

    private const val REMIX_WIDTH = 540
    private const val REMIX_HEIGHT = 960

    /**
     * Duet: คลิปเราซ้าย ต้นฉบับขวา (ยาวเท่าคลิปเรา เสียงสองฝั่งผสมกัน)
     * Stitch: ช่วงแรกของต้นฉบับ (ไม่เกิน 5 วินาที) แล้วต่อด้วยคลิปของเรา
     */
    suspend fun exportRemix(context: Context, own: Uri, original: File, remix: RemixChoice): File {
        val ownMs = durationMs(context, own)
        val originalUri = Uri.fromFile(original)
        val originalMs = durationMs(context, originalUri)
        for (bitrate in listOf(2_500_000, 1_200_000)) {
            val output = tempFile(context, "flicko-upload", "mp4")
            val composition = when (remix.kind) {
                RemixChoice.Kind.Duet -> {
                    val length = minOf(ownMs, originalMs).coerceAtLeast(1_000L)
                    Composition.Builder(
                        listOf(
                            EditedMediaItemSequence(listOf(duetHalf(own, length))),
                            EditedMediaItemSequence(listOf(duetHalf(originalUri, length))),
                        ),
                    )
                        .setVideoCompositorSettings(SideBySide)
                        .build()
                }
                RemixChoice.Kind.Stitch -> {
                    val head = minOf(RemixChoice.STITCH_MS, originalMs).coerceAtLeast(500L)
                    Composition.Builder(
                        listOf(EditedMediaItemSequence(listOf(fullFrame(originalUri, 0L, head), fullFrame(own, null, null)))),
                    ).build()
                }
            }
            export(context, composition, output, bitrate)
            if (output.length() in 1..MAX_UPLOAD_BYTES) return output
            output.delete()
        }
        throw IllegalStateException("too large")
    }

    /** ครึ่งจอ: ครอปเป็น 270x960 แล้วยืดเป็น 540x960 (ตัว compositor ย่อกลับเหลือครึ่งจอ) */
    private fun duetHalf(uri: Uri, lengthMs: Long): EditedMediaItem {
        val item = MediaItem.Builder()
            .setUri(uri)
            .setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setStartPositionMs(0).setEndPositionMs(lengthMs).build(),
            )
            .build()
        return EditedMediaItem.Builder(item)
            .setEffects(
                Effects(
                    listOf(),
                    listOf(
                        Presentation.createForWidthAndHeight(REMIX_WIDTH / 2, REMIX_HEIGHT, Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP),
                        Presentation.createForWidthAndHeight(REMIX_WIDTH, REMIX_HEIGHT, Presentation.LAYOUT_STRETCH_TO_FIT),
                    ),
                ),
            )
            .build()
    }

    private fun fullFrame(uri: Uri, startMs: Long?, endMs: Long?): EditedMediaItem {
        val builder = MediaItem.Builder().setUri(uri)
        if (startMs != null && endMs != null) {
            builder.setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setStartPositionMs(startMs).setEndPositionMs(endMs).build(),
            )
        }
        return EditedMediaItem.Builder(builder.build())
            .setEffects(
                Effects(
                    listOf(),
                    listOf(Presentation.createForWidthAndHeight(REMIX_WIDTH, REMIX_HEIGHT, Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP)),
                ),
            )
            .build()
    }

    /** วางลำดับที่ 0 (คลิปเรา) ครึ่งซ้าย ลำดับที่ 1 (ต้นฉบับ) ครึ่งขวา */
    private object SideBySide : VideoCompositorSettings {
        override fun getOutputSize(inputSizes: List<Size>): Size = Size(REMIX_WIDTH, REMIX_HEIGHT)

        override fun getOverlaySettings(inputId: Int, presentationTimeUs: Long): OverlaySettings =
            StaticOverlaySettings.Builder()
                .setScale(0.5f, 1f)
                .setOverlayFrameAnchor(0f, 0f)
                .setBackgroundFrameAnchor(if (inputId == 0) -0.5f else 0.5f, 0f)
                .build()
    }

    private suspend fun export(context: Context, composition: Composition, output: File, bitrate: Int): Unit =
        suspendCancellableCoroutine<Unit> { continuation ->
            val transformer = Transformer.Builder(context)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setAudioMimeType(MimeTypes.AUDIO_AAC)
                .setEncoderFactory(
                    DefaultEncoderFactory.Builder(context.applicationContext)
                        .setRequestedVideoEncoderSettings(
                            VideoEncoderSettings.Builder().setBitrate(bitrate).build(),
                        )
                        .build(),
                )
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                        if (continuation.isActive) continuation.resume(Unit)
                    }

                    override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                        if (continuation.isActive) continuation.resumeWithException(exportException)
                    }
                })
                .build()
            continuation.invokeOnCancellation { transformer.cancel() }
            transformer.start(composition, output.absolutePath)
        }

    /** ความยาวคลิป (มิลลิวินาที) */
    suspend fun durationMs(context: Context, uri: Uri): Long = withContext(Dispatchers.IO) {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (e: Exception) {
            0L
        } finally {
            retriever.release()
        }
    }

    /** รูปปก JPEG จากไฟล์ที่บีบแล้ว */
    suspend fun coverJpeg(file: File, atMs: Long = 300): ByteArray? = withContext(Dispatchers.IO) {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(file.absolutePath)
            val frame = retriever.getFrameAtTime(atMs * 1000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: return@withContext null
            val scale = 540f / maxOf(frame.width, 1)
            val scaled = if (scale < 1f) {
                Bitmap.createScaledBitmap(frame, 540, (frame.height * scale).toInt().coerceAtLeast(1), true)
            } else {
                frame
            }
            ByteArrayOutputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 75, out)
                out.toByteArray()
            }
        } catch (e: Exception) {
            null
        } finally {
            retriever.release()
        }
    }
}
