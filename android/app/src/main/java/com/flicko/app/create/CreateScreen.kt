package com.flicko.app.create

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.foundation.horizontalScroll
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.view.PreviewView
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Backspace
import androidx.compose.material.icons.filled.Cameraswitch
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.VideocamOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.flicko.app.R
import com.flicko.app.data.AppStore
import com.flicko.app.data.ApiException
import com.flicko.app.data.LocalAppStore
import com.flicko.app.feed.PlayerSurface
import com.flicko.app.ui.FlickoColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import java.util.Locale

/** วิดีโอที่พร้อมตัดต่อ */
data class EditorInput(
    val uri: Uri,
    val durationMs: Long,
    val tempFile: File?,
    /** Duet / Stitch: ต้นฉบับที่โหลดมาแล้ว */
    val remix: RemixChoice? = null,
    val remixFile: File? = null,
)

/** หน้าสร้างคลิป: อัดด้วยกล้อง (กดค้าง = อัดระหว่างกด, แตะ = เริ่ม/หยุด) หรือเลือกจากคลังรูป */
@Composable
fun CreateScreen(onClose: () -> Unit, sound: SoundChoice? = null, remix: RemixChoice? = null) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val controller = remember { CameraController(context) }
    var editor by remember { mutableStateOf<EditorInput?>(null) }
    var preparing by remember { mutableStateOf(false) }
    var errorRes by remember { mutableStateOf<Int?>(null) }

    fun granted(permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    var cameraGranted by remember { mutableStateOf(granted(Manifest.permission.CAMERA)) }
    var asked by remember { mutableStateOf(false) }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        cameraGranted = result[Manifest.permission.CAMERA] == true || granted(Manifest.permission.CAMERA)
        controller.audioEnabled = granted(Manifest.permission.RECORD_AUDIO)
        asked = true
    }
    LaunchedEffect(Unit) {
        controller.audioEnabled = granted(Manifest.permission.RECORD_AUDIO)
        if (!cameraGranted || !controller.audioEnabled) {
            permissionLauncher.launch(arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO))
        } else {
            asked = true
        }
    }

    // Duet / Stitch: ไฟล์ต้นฉบับที่โหลดมาแล้ว
    var remixFile by remember { mutableStateOf<java.io.File?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            preparing = true
            errorRes = null
            scope.launch {
                val duration = VideoProcessing.durationMs(context, uri)
                preparing = false
                if (duration > 0) {
                    editor = EditorInput(uri, duration, null, remix, remixFile)
                } else {
                    errorRes = R.string.create_prepareFailed
                }
            }
        }
    }

    DisposableEffect(Unit) {
        onDispose { controller.unbind() }
    }

    // Duet / Stitch: โหลดต้นฉบับ แล้ว Duet จะเล่นต้นฉบับครึ่งขวาตามระหว่างอัด
    LaunchedEffect(remix) {
        if (remix != null) remixFile = VideoEffects.downloadSound(context, remix.sourceUrl)
    }
    val remixPlayer = remember(remixFile) {
        val file = remixFile
        if (file != null && remix?.kind == RemixChoice.Kind.Duet) {
            ExoPlayer.Builder(context).build().apply {
                setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
                prepare()
            }
        } else {
            null
        }
    }
    DisposableEffect(remixPlayer) {
        onDispose { remixPlayer?.release() }
    }
    LaunchedEffect(controller.isRecording, remixPlayer) {
        val player = remixPlayer ?: return@LaunchedEffect
        if (controller.isRecording) {
            player.seekTo(controller.recordedMs)
            player.play()
        } else {
            player.pause()
        }
    }
    // Duet ยาวได้ไม่เกินต้นฉบับ / Stitch ต้องเหลือที่ให้ช่วงแรกของต้นฉบับ
    val remixLimitMs: Long? = when (remix?.kind) {
        RemixChoice.Kind.Duet -> remixPlayer?.duration?.takeIf { it > 0 }?.coerceAtMost(CameraController.MAX_MS.toLong())
        RemixChoice.Kind.Stitch -> CameraController.MAX_MS.toLong() - RemixChoice.STITCH_MS
        null -> null
    }
    LaunchedEffect(controller.totalMs, remixLimitMs) {
        val limit = remixLimitMs ?: return@LaunchedEffect
        if (controller.isRecording && controller.totalMs >= limit) controller.stop()
    }

    // ใช้เสียงนี้: โหลดคลิปต้นฉบับ แล้วเล่นเสียงตามระหว่างอัด (ต่อจากความยาวที่อัดไปแล้ว)
    var soundFile by remember { mutableStateOf<java.io.File?>(null) }
    LaunchedEffect(sound) {
        if (sound != null) soundFile = VideoEffects.downloadSound(context, sound.sourceUrl)
    }
    val soundPlayer = remember(soundFile) {
        soundFile?.let { file ->
            ExoPlayer.Builder(context).build().apply {
                setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
                repeatMode = Player.REPEAT_MODE_ALL
                prepare()
            }
        }
    }
    DisposableEffect(soundPlayer) {
        onDispose { soundPlayer?.release() }
    }
    LaunchedEffect(controller.isRecording, soundPlayer) {
        val audio = soundPlayer ?: return@LaunchedEffect
        if (controller.isRecording) {
            val length = audio.duration.takeIf { it > 0 } ?: Long.MAX_VALUE
            audio.seekTo(controller.recordedMs % length)
            audio.play()
        } else {
            audio.pause()
        }
    }

    val currentEditor = editor
    if (currentEditor != null) {
        EditorScreen(
            input = currentEditor,
            sound = sound,
            soundFile = soundFile,
            onBack = {
                currentEditor.tempFile?.delete()
                editor = null
            },
            onPosted = {
                currentEditor.tempFile?.delete()
                controller.discardAll()
                onClose()
            },
        )
        return
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black),
    ) {
        if (cameraGranted && !controller.isUnavailable) {
            if (remix?.kind == RemixChoice.Kind.Duet) {
                // Duet: กล้องเราซ้าย ต้นฉบับขวา
                Row(modifier = Modifier.fillMaxSize()) {
                    Box(modifier = Modifier.weight(1f).fillMaxHeight().clipToBounds()) {
                        CameraLayer(controller)
                    }
                    Box(modifier = Modifier.weight(1f).fillMaxHeight().clipToBounds().background(Color.Black)) {
                        remixPlayer?.let { PlayerSurface(it, modifier = Modifier.fillMaxSize()) }
                    }
                }
            } else {
                CameraLayer(controller)
            }
        } else if (asked) {
            CameraMessage(
                messageRes = if (!cameraGranted) R.string.create_cameraDenied else R.string.create_cameraUnavailable,
                showSettings = !cameraGranted,
            )
        }
        if (remix != null) {
            Text(
                text = stringResource(
                    if (remix.kind == RemixChoice.Kind.Duet) R.string.remix_duetWith else R.string.remix_stitchHint,
                    remix.username,
                ),
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .statusBarsPadding()
                    .padding(top = 56.dp, start = 60.dp, end = 60.dp)
                    .clip(RoundedCornerShape(50))
                    .background(Color.Black.copy(alpha = 0.55f))
                    .padding(horizontal = 14.dp, vertical = 8.dp),
            )
        } else if (sound != null) {
            Text(
                text = "♪ " + sound.displayTitle,
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .statusBarsPadding()
                    .padding(top = 56.dp, start = 60.dp, end = 60.dp)
                    .clip(RoundedCornerShape(50))
                    .background(Color.Black.copy(alpha = 0.55f))
                    .padding(horizontal = 14.dp, vertical = 8.dp),
            )
        }
        CameraOverlay(
            controller = controller,
            errorRes = errorRes,
            onClose = {
                controller.discardAll()
                onClose()
            },
            onPick = {
                picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.VideoOnly))
            },
            onNext = {
                preparing = true
                errorRes = null
                scope.launch {
                    try {
                        val merged = VideoProcessing.merge(context, controller.segments.map { it.file })
                        val duration = VideoProcessing.durationMs(context, Uri.fromFile(merged))
                        if (remix != null && remixFile == null) throw IllegalStateException("original not ready")
                        editor = EditorInput(Uri.fromFile(merged), duration.coerceAtLeast(controller.recordedMs), merged, remix, remixFile)
                    } catch (e: Exception) {
                        errorRes = R.string.create_prepareFailed
                    } finally {
                        preparing = false
                    }
                }
            },
        )
        if (preparing) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.6f)),
            ) {
                CircularProgressIndicator(color = Color.White)
            }
        }
    }
}

@Composable
private fun CameraLayer(controller: CameraController) {
    val lifecycleOwner = LocalLifecycleOwner.current
    val context = LocalContext.current
    val previewView = remember {
        PreviewView(context).apply {
            scaleType = PreviewView.ScaleType.FILL_CENTER
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        }
    }
    LaunchedEffect(controller.lensFacing) {
        controller.bind(lifecycleOwner, previewView)
    }
    AndroidView(factory = { previewView }, modifier = Modifier.fillMaxSize())
}

@Composable
private fun CameraMessage(messageRes: Int, showSettings: Boolean) {
    val context = LocalContext.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .padding(40.dp),
    ) {
        Icon(Icons.Filled.VideocamOff, contentDescription = null, tint = FlickoColors.TextTertiary, modifier = Modifier.size(48.dp))
        Spacer(modifier = Modifier.height(14.dp))
        Text(stringResource(messageRes), color = FlickoColors.TextSecondary, fontSize = 15.sp, textAlign = TextAlign.Center)
        if (showSettings) {
            TextButton(onClick = {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                context.startActivity(intent)
            }) {
                Text(stringResource(R.string.create_openSettings), color = FlickoColors.Brand, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun CameraOverlay(
    controller: CameraController,
    errorRes: Int?,
    onClose: () -> Unit,
    onPick: () -> Unit,
    onNext: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var timerSeconds by remember { mutableStateOf(0) }
    var countdown by remember { mutableStateOf<Int?>(null) }

    fun beginRecording() {
        if (!controller.isReady || controller.recordedMs >= CameraController.MAX_MS) return
        if (timerSeconds == 0) {
            controller.start()
            return
        }
        scope.launch {
            for (value in timerSeconds downTo 1) {
                countdown = value
                delay(1_000)
            }
            countdown = null
            controller.start()
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 12.dp, vertical = 6.dp),
        ) {
            SegmentProgress(
                segments = controller.segments.map { it.durationMs },
                currentMs = controller.currentMs,
                maxMs = CameraController.MAX_MS,
            )
            Spacer(modifier = Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth()) {
                IconButton(
                    onClick = onClose,
                    modifier = Modifier
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.35f)),
                ) {
                    Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close), tint = Color.White)
                }
                Spacer(modifier = Modifier.weight(1f))
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    SideButton(Icons.Filled.Cameraswitch, stringResource(R.string.create_flip), controller.canFlip && controller.isReady) {
                        controller.flip()
                    }
                    SideButton(
                        Icons.Filled.Timer,
                        if (timerSeconds == 0) stringResource(R.string.create_timerOff) else "${timerSeconds}s",
                        !controller.isRecording,
                    ) {
                        timerSeconds = when (timerSeconds) {
                            0 -> 3
                            3 -> 10
                            else -> 0
                        }
                    }
                }
            }
        }

        countdown?.let { value ->
            Text(
                text = value.toString(),
                color = Color.White,
                fontSize = 120.sp,
                fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.align(Alignment.Center),
            )
        }

        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(bottom = 24.dp),
        ) {
            errorRes?.let {
                Text(
                    stringResource(it),
                    color = Color.White,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .padding(bottom = 12.dp)
                        .clip(RoundedCornerShape(50))
                        .background(Color.Black.copy(alpha = 0.6f))
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                )
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp),
            ) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.width(80.dp)) {
                    if (controller.segments.isEmpty() && !controller.isRecording) {
                        SideButton(Icons.Filled.PhotoLibrary, stringResource(R.string.create_upload), true, onPick)
                    } else if (!controller.isRecording) {
                        SideButton(Icons.AutoMirrored.Filled.Backspace, stringResource(R.string.create_undo), true) {
                            controller.deleteLast()
                        }
                    }
                }
                Spacer(modifier = Modifier.weight(1f))
                RecordButton(
                    isRecording = controller.isRecording,
                    modifier = Modifier.pointerInput(Unit) {
                        detectTapGestures(onPress = {
                            val pressedAt = System.currentTimeMillis()
                            var startedHere = false
                            if (controller.isRecording) {
                                controller.stop()
                            } else if (countdown == null) {
                                startedHere = true
                                beginRecording()
                            }
                            tryAwaitRelease()
                            val held = System.currentTimeMillis() - pressedAt
                            if (startedHere && timerSeconds == 0 && held >= 350 && controller.isRecording) {
                                controller.stop()
                            }
                        })
                    },
                )
                Spacer(modifier = Modifier.weight(1f))
                Box(contentAlignment = Alignment.Center, modifier = Modifier.width(80.dp)) {
                    if (!controller.isRecording && controller.recordedMs >= CameraController.MIN_MS) {
                        IconButton(
                            onClick = onNext,
                            modifier = Modifier
                                .size(52.dp)
                                .clip(CircleShape)
                                .background(FlickoColors.Brand),
                        ) {
                            Icon(Icons.Filled.Check, contentDescription = stringResource(R.string.create_next), tint = Color.White)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SideButton(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(64.dp)
            .clickable(enabled = enabled, onClick = onClick),
    ) {
        Icon(icon, contentDescription = label, tint = Color.White.copy(alpha = if (enabled) 1f else 0.35f), modifier = Modifier.size(28.dp))
        Text(label, color = Color.White.copy(alpha = if (enabled) 1f else 0.35f), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun RecordButton(isRecording: Boolean, modifier: Modifier = Modifier) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(92.dp)
            .border(6.dp, Color.White.copy(alpha = 0.9f), CircleShape),
    ) {
        Box(
            modifier = Modifier
                .size(if (isRecording) 36.dp else 68.dp)
                .clip(if (isRecording) RoundedCornerShape(8.dp) else CircleShape)
                .background(FlickoColors.BrandGradient),
        )
    }
}

@Composable
private fun SegmentProgress(segments: List<Long>, currentMs: Long, maxMs: Long) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        modifier = Modifier
            .fillMaxWidth()
            .height(5.dp)
            .clip(RoundedCornerShape(50))
            .background(Color.White.copy(alpha = 0.25f)),
    ) {
        val parts = segments + if (currentMs > 0) listOf(currentMs) else emptyList()
        val used = parts.sum().coerceAtMost(maxMs)
        parts.forEachIndexed { index, ms ->
            val isCurrent = currentMs > 0 && index == parts.lastIndex
            Box(
                modifier = Modifier
                    .weight(ms.coerceAtLeast(1).toFloat())
                    .height(5.dp)
                    .background(if (isCurrent) FlickoColors.BrandPink else FlickoColors.Brand),
            )
        }
        val remaining = maxMs - used
        if (remaining > 0) {
            Spacer(modifier = Modifier.weight(remaining.toFloat()))
        }
    }
}

// ---------- Editor: ตัดช่วง + แคปชัน + โพสต์ ----------

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
internal fun EditorScreen(
    input: EditorInput,
    sound: SoundChoice?,
    soundFile: java.io.File?,
    onBack: () -> Unit,
    onPosted: () -> Unit,
    draft: VideoDraft? = null,
) {
    val context = LocalContext.current
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    val maxEnd = input.durationMs.coerceAtLeast(CameraController.MIN_MS)
    var startMs by remember { mutableStateOf(0f) }
    var endMs by remember { mutableStateOf(minOf(maxEnd, CameraController.MAX_MS).toFloat()) }
    var caption by remember { mutableStateOf(draft?.caption ?: input.remix?.defaultCaption ?: "") }
    var stageRes by remember { mutableStateOf<Int?>(null) }
    var errorRes by remember { mutableStateOf<Int?>(null) }
    var style by remember { mutableStateOf(draft?.style ?: EditStyle()) }
    // เพลงที่เลือก (เริ่มจาก "ใช้เสียงนี้" / ร่าง เปลี่ยนได้จากคลังเพลง)
    var chosenSound by remember { mutableStateOf(sound) }
    var chosenFile by remember { mutableStateOf(soundFile) }
    var showMusic by remember { mutableStateOf(false) }
    LaunchedEffect(soundFile) {
        if (chosenSound == sound && soundFile != null) chosenFile = soundFile
    }
    var outputWidth by remember { mutableIntStateOf(540) }
    LaunchedEffect(input.uri) { outputWidth = VideoEffects.outputWidth(context, input.uri) }

    val player = remember {
        ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.fromUri(input.uri))
            repeatMode = Player.REPEAT_MODE_ONE
            prepare()
            playWhenReady = true
        }
    }
    DisposableEffect(player) {
        onDispose { player.release() }
    }
    // พรีวิวเสียงที่เลือก (ปิดเสียงคลิปเดิม)
    val soundPlayer = remember(chosenFile) {
        chosenFile?.let { file ->
            ExoPlayer.Builder(context).build().apply {
                setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
                repeatMode = Player.REPEAT_MODE_ALL
                prepare()
                playWhenReady = true
            }
        }
    }
    DisposableEffect(soundPlayer, chosenSound) {
        player.volume = if (soundPlayer != null || chosenSound != null) 0f else 1f
        soundPlayer?.seekTo(0)
        player.seekTo(startMs.toLong())
        onDispose { soundPlayer?.release() }
    }
    if (showMusic) {
        MusicPickerSheet(
            currentId = chosenSound?.soundId,
            onDismiss = { showMusic = false },
            onPick = { track ->
                showMusic = false
                chosenSound = track.soundChoice
                chosenFile = null
                scope.launch {
                    val file = MusicLibrary.file(context, track)
                    if (chosenSound?.soundId == track.id) chosenFile = file
                }
            },
        )
    }
    // พรีวิวฟิลเตอร์/ข้อความแบบสด (รอพิมพ์หยุดก่อนนิดหนึ่ง)
    LaunchedEffect(style, outputWidth) {
        delay(250)
        runCatching { player.setVideoEffects(VideoEffects.effects(style, outputWidth)) }
    }
    // เล่นวนเฉพาะช่วงที่เลือก
    LaunchedEffect(player) {
        while (true) {
            delay(100)
            val position = player.currentPosition
            if (position >= endMs || position < startMs - 250) {
                player.seekTo(startMs.toLong())
                soundPlayer?.seekTo(0)
            }
        }
    }

    fun saveDraft() {
        errorRes = null
        player.pause()
        soundPlayer?.pause()
        stageRes = R.string.drafts_saving
        val meta = VideoDraft.create(draft?.id, caption, style, chosenSound ?: input.remix?.sound)
        val start = startMs.toLong()
        val end = endMs.toLong()
        val untouched = draft != null && start <= 10 && end >= input.durationMs - 50
        scope.launch {
            try {
                val library = DraftLibrary.get(context)
                val remixSource = input.remix
                val remixFile = input.remixFile
                val file = when {
                    untouched && draft != null -> library.videoFile(draft.id)
                    remixSource != null && remixFile != null ->
                        VideoProcessing.exportRemix(context, input.uri, remixFile, remixSource)
                    // เก็บช่วงที่ตัดแล้วพร้อมเสียงเดิม (ฟิลเตอร์/ข้อความ/เพลงเก็บเป็นค่าตั้ง ไว้แก้ต่อได้)
                    else -> VideoProcessing.exportForUpload(context, input.uri, start, end)
                }
                val cover = VideoProcessing.coverJpeg(file)
                if (!library.save(file, cover, meta)) throw IllegalStateException("save failed")
                store.toastRes = R.string.drafts_saved
                stageRes = null
                onPosted()
            } catch (e: Exception) {
                if (e is kotlinx.coroutines.CancellationException) throw e
                stageRes = null
                errorRes = R.string.drafts_saveFailed
                player.play()
            }
        }
    }

    fun post() {
        errorRes = null
        player.pause()
        soundPlayer?.pause()
        val sound = chosenSound
        val soundFile = chosenFile
        if (sound != null && soundFile == null) {
            errorRes = R.string.create_prepareFailed
            return
        }
        stageRes = R.string.editor_stage_compressing
        val chosenStyle = style
        val width = outputWidth
        val start = startMs.toLong()
        val end = endMs.toLong()
        val text = caption.trim()
        scope.launch {
            try {
                val remixSource = input.remix
                val remixFile = input.remixFile
                val file = if (remixSource != null && remixFile != null) {
                    VideoProcessing.exportRemix(context, input.uri, remixFile, remixSource)
                } else {
                    VideoProcessing.exportForUpload(context, input.uri, start, end, chosenStyle, width, soundFile)
                }
                val cover = VideoProcessing.coverJpeg(file)
                store.postVideo(file, cover, text, sound ?: input.remix?.sound) { stage ->
                    stageRes = when (stage) {
                        AppStore.PostStage.UploadingVideo -> R.string.editor_stage_uploading
                        AppStore.PostStage.UploadingCover -> R.string.editor_stage_cover
                        AppStore.PostStage.Publishing -> R.string.editor_stage_publishing
                    }
                }
                file.delete()
                draft?.let { DraftLibrary.get(context).delete(it.id) }
                store.toastRes = R.string.editor_posted
                stageRes = null
                onPosted()
            } catch (e: VideoTooLargeException) {
                stageRes = null
                errorRes = R.string.editor_error_tooLarge
                player.play()
            } catch (e: ApiException.Network) {
                stageRes = null
                errorRes = R.string.error_network
                player.play()
            } catch (e: ApiException) {
                stageRes = null
                errorRes = R.string.editor_error_upload
                player.play()
            } catch (e: Exception) {
                stageRes = null
                errorRes = R.string.create_prepareFailed
                player.play()
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding(),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            IconButton(onClick = onBack, enabled = stageRes == null) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.common_back), tint = Color.White)
            }
            Text(
                stringResource(R.string.editor_title),
                color = Color.White,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f),
            )
            Spacer(modifier = Modifier.width(48.dp))
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 340.dp),
        ) {
            Box(
                modifier = Modifier
                    .aspectRatio(9f / 16f)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Color.DarkGray),
            ) {
                PlayerSurface(player = player, modifier = Modifier.fillMaxSize())
            }
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
        ) {
            val remix = input.remix
            if (remix != null) {
                Text(
                    stringResource(
                        if (remix.kind == RemixChoice.Kind.Duet) R.string.remix_duetWith else R.string.remix_stitchWith,
                        remix.username,
                    ),
                    color = Color.White,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlickoColors.SurfaceRaised)
                        .padding(12.dp),
                )
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.editor_trim), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(modifier = Modifier.weight(1f))
                    Text(
                        stringResource(R.string.editor_length, String.format(Locale.US, "%.1f", (endMs - startMs) / 1000f)),
                        color = FlickoColors.TextSecondary,
                        fontSize = 13.sp,
                    )
                }
                TrimSlider(stringResource(R.string.editor_start), startMs, 0f..(maxEnd - CameraController.MIN_MS).coerceAtLeast(1).toFloat()) { value ->
                    startMs = minOf(value, endMs - CameraController.MIN_MS)
                    if (endMs - startMs > CameraController.MAX_MS) endMs = startMs + CameraController.MAX_MS
                    player.seekTo(startMs.toLong())
                }
                TrimSlider(stringResource(R.string.editor_end), endMs, CameraController.MIN_MS.toFloat()..maxEnd.toFloat()) { value ->
                    endMs = maxOf(value, startMs + CameraController.MIN_MS)
                    if (endMs - startMs > CameraController.MAX_MS) startMs = endMs - CameraController.MAX_MS
                    player.seekTo(maxOf(startMs, endMs - 1500f).toLong())
                }
                if (input.durationMs > CameraController.MAX_MS) {
                    Text(stringResource(R.string.editor_maxHint), color = FlickoColors.TextTertiary, fontSize = 12.sp)
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlickoColors.SurfaceRaised)
                        .padding(horizontal = 12.dp, vertical = 4.dp),
                ) {
                    Text(
                        "♪ " + (chosenSound?.displayTitle ?: stringResource(R.string.music_add)),
                        color = Color.White,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = { showMusic = true }) {
                        Text(
                            stringResource(if (chosenSound == null) R.string.music_browse else R.string.music_change),
                            color = FlickoColors.BrandSecondary,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                    if (chosenSound != null) {
                        TextButton(onClick = {
                            chosenSound = null
                            chosenFile = null
                        }) {
                            Text("✕", color = FlickoColors.TextTertiary)
                        }
                    }
                }
                Text(stringResource(R.string.editor_filters), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                ) {
                    VideoFilter.entries.forEach { filter ->
                        Text(
                            stringResource(filter.titleRes),
                            color = Color.White,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(RoundedCornerShape(50))
                                .background(if (style.filter == filter) FlickoColors.Brand else FlickoColors.SurfaceRaised)
                                .clickable { style = style.copy(filter = filter) }
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                        )
                    }
                }
                Text(stringResource(R.string.editor_text), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                OutlinedTextField(
                    value = style.text,
                    onValueChange = { style = style.copy(text = it.take(EditStyle.TEXT_LIMIT)) },
                    placeholder = { Text(stringResource(R.string.editor_textPlaceholder)) },
                    singleLine = true,
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = FlickoColors.Brand,
                        unfocusedBorderColor = FlickoColors.Divider,
                        cursorColor = FlickoColors.Brand,
                        focusedTextColor = Color.White,
                        unfocusedTextColor = Color.White,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                )
                if (style.trimmedText.isNotEmpty()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextPosition.entries.forEach { position ->
                            Text(
                                stringResource(position.titleRes),
                                color = Color.White,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (style.textPosition == position) FlickoColors.Brand else FlickoColors.SurfaceRaised)
                                    .clickable { style = style.copy(textPosition = position) }
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                            )
                        }
                    }
                }
            }
            Text(stringResource(R.string.editor_caption), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            OutlinedTextField(
                value = caption,
                onValueChange = { caption = it.take(300) },
                placeholder = { Text(stringResource(R.string.editor_captionPlaceholder)) },
                minLines = 3,
                maxLines = 6,
                supportingText = { Text("${caption.length}/300") },
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = FlickoColors.Brand,
                    unfocusedBorderColor = FlickoColors.Divider,
                    cursorColor = FlickoColors.Brand,
                    focusedTextColor = Color.White,
                    unfocusedTextColor = Color.White,
                ),
                modifier = Modifier.fillMaxWidth(),
            )
            TextButton(onClick = { caption += if (caption.isEmpty() || caption.endsWith(" ")) "#" else " #" }) {
                Text("# " + stringResource(R.string.editor_hashtag), color = Color.White)
            }
            errorRes?.let {
                Text(stringResource(it), color = FlickoColors.Brand, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            }
            val busy = stageRes != null
            val enabled = !busy && endMs - startMs >= CameraController.MIN_MS
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(50.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (enabled || busy) FlickoColors.Brand else FlickoColors.SurfaceRaised)
                    .clickable(enabled = enabled) { post() },
            ) {
                if (busy) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                        Spacer(modifier = Modifier.width(10.dp))
                        Text(stringResource(stageRes ?: R.string.editor_post), color = Color.White, fontWeight = FontWeight.Bold)
                    }
                } else {
                    Text(stringResource(R.string.editor_post), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                }
            }
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(FlickoColors.SurfaceRaised)
                    .clickable(enabled = !busy) { saveDraft() },
            ) {
                Text(stringResource(R.string.drafts_save), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
            Text(stringResource(R.string.editor_rules), color = FlickoColors.TextTertiary, fontSize = 12.sp)
        }
    }
}

@Composable
private fun TrimSlider(label: String, value: Float, range: ClosedFloatingPointRange<Float>, onChange: (Float) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = FlickoColors.TextSecondary, fontSize = 13.sp, modifier = Modifier.width(56.dp))
        Slider(
            value = value.coerceIn(range.start, range.endInclusive),
            onValueChange = onChange,
            valueRange = range,
            colors = SliderDefaults.colors(thumbColor = FlickoColors.Brand, activeTrackColor = FlickoColors.Brand),
            modifier = Modifier.weight(1f),
        )
        Text(
            String.format(Locale.US, "%.1fs", value / 1000f),
            color = FlickoColors.TextSecondary,
            fontSize = 12.sp,
            textAlign = TextAlign.End,
            modifier = Modifier.width(48.dp),
        )
    }
}
