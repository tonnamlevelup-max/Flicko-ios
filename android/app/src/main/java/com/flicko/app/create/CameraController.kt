package com.flicko.app.create

import android.annotation.SuppressLint
import android.content.Context
import androidx.camera.core.CameraSelector
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.File
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

data class RecordedSegment(val file: File, val durationMs: Long)

/**
 * กล้องอัดวิดีโอแบบหลายช่วง (CameraX) แต่ละช่วงเป็นไฟล์แยก ต่อกันตอนกดถัดไป
 * ทุกเมธอดเรียกจาก main thread
 */
class CameraController(private val context: Context) {
    var segments: List<RecordedSegment> by mutableStateOf(emptyList())
        private set
    var isRecording: Boolean by mutableStateOf(false)
        private set
    var currentMs: Long by mutableStateOf(0L)
        private set
    var lensFacing: Int by mutableStateOf(CameraSelector.LENS_FACING_BACK)
        private set
    var isReady: Boolean by mutableStateOf(false)
        private set
    var isUnavailable: Boolean by mutableStateOf(false)
        private set

    var audioEnabled: Boolean = false

    private var provider: ProcessCameraProvider? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var recording: Recording? = null

    val recordedMs: Long get() = segments.sumOf { it.durationMs }
    val totalMs: Long get() = recordedMs + currentMs
    val canFlip: Boolean get() = !isRecording && segments.isEmpty()

    private suspend fun awaitProvider(): ProcessCameraProvider = suspendCancellableCoroutine { continuation ->
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener(
            {
                try {
                    continuation.resume(future.get())
                } catch (e: Exception) {
                    continuation.resumeWithException(e)
                }
            },
            ContextCompat.getMainExecutor(context),
        )
    }

    suspend fun bind(lifecycleOwner: LifecycleOwner, previewView: PreviewView) {
        try {
            val cameraProvider = provider ?: awaitProvider().also { provider = it }
            val selector = CameraSelector.Builder().requireLensFacing(lensFacing).build()
            if (!cameraProvider.hasCamera(selector)) {
                isUnavailable = true
                return
            }
            val preview = Preview.Builder().build()
            preview.setSurfaceProvider(previewView.surfaceProvider)
            val recorder = Recorder.Builder()
                .setQualitySelector(QualitySelector.from(Quality.HD, FallbackStrategy.lowerQualityOrHigherThan(Quality.SD)))
                .build()
            val capture = VideoCapture.withOutput(recorder)
            cameraProvider.unbindAll()
            cameraProvider.bindToLifecycle(lifecycleOwner, selector, preview, capture)
            videoCapture = capture
            isReady = true
        } catch (e: Exception) {
            isUnavailable = true
        }
    }

    fun unbind() {
        recording?.stop()
        recording = null
        provider?.unbindAll()
        isReady = false
    }

    /** สลับกล้องได้ก่อนเริ่มอัดเท่านั้น เพื่อให้ทุกช่วงต่อกันได้ (หน้าจอจะ bind ใหม่เมื่อ lensFacing เปลี่ยน) */
    fun flip() {
        if (!canFlip) return
        lensFacing = if (lensFacing == CameraSelector.LENS_FACING_BACK) {
            CameraSelector.LENS_FACING_FRONT
        } else {
            CameraSelector.LENS_FACING_BACK
        }
    }

    @SuppressLint("MissingPermission")
    fun start() {
        val capture = videoCapture ?: return
        if (isRecording || recordedMs >= MAX_MS) return
        val file = File(context.cacheDir, "flicko-seg-${UUID.randomUUID()}.mp4")
        var pending = capture.output.prepareRecording(context, FileOutputOptions.Builder(file).build())
        if (audioEnabled) pending = pending.withAudioEnabled()
        isRecording = true
        currentMs = 0
        recording = pending.start(ContextCompat.getMainExecutor(context)) { event ->
            when (event) {
                is VideoRecordEvent.Status -> {
                    currentMs = event.recordingStats.recordedDurationNanos / 1_000_000
                    if (totalMs >= MAX_MS) stop()
                }
                is VideoRecordEvent.Finalize -> {
                    val duration = event.recordingStats.recordedDurationNanos / 1_000_000
                    isRecording = false
                    currentMs = 0
                    recording = null
                    if (!event.hasError() && duration >= 200 && file.exists()) {
                        segments = segments + RecordedSegment(file, duration)
                    } else {
                        file.delete()
                    }
                }
                else -> Unit
            }
        }
    }

    fun stop() {
        recording?.stop()
    }

    fun deleteLast() {
        if (isRecording) return
        val last = segments.lastOrNull() ?: return
        last.file.delete()
        segments = segments.dropLast(1)
    }

    fun discardAll() {
        segments.forEach { it.file.delete() }
        segments = emptyList()
    }

    companion object {
        const val MAX_MS = 60_000L
        const val MIN_MS = 1_000L
    }
}
