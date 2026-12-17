package com.flicko.app.create

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Drafts
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import org.json.JSONObject
import java.io.File
import java.util.UUID

/** ร่างคลิป: เก็บในเครื่องเท่านั้น (ไม่อัปโหลด) */
data class VideoDraft(
    val id: String,
    val createdAtMillis: Long,
    val caption: String,
    val filter: String,
    val text: String,
    val textPosition: String,
    val soundTitle: String? = null,
    val soundArtist: String? = null,
    val soundHue: Float? = null,
    val soundId: String? = null,
    val soundUrl: String? = null,
) {
    val style: EditStyle
        get() = EditStyle(
            filter = VideoFilter.entries.firstOrNull { it.name == filter } ?: VideoFilter.None,
            text = text,
            textPosition = TextPosition.entries.firstOrNull { it.name == textPosition } ?: TextPosition.Center,
        )

    val sound: SoundChoice?
        get() {
            MusicLibrary.track(soundId)?.let { return it.soundChoice }
            val url = soundUrl ?: return null
            return SoundChoice(soundTitle ?: "", soundArtist ?: "", soundHue ?: 0.6f, url, soundId)
        }

    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("created_at", createdAtMillis)
        .put("caption", caption)
        .put("filter", filter)
        .put("text", text)
        .put("text_position", textPosition)
        .put("sound_title", soundTitle ?: JSONObject.NULL)
        .put("sound_artist", soundArtist ?: JSONObject.NULL)
        .put("sound_hue", soundHue?.toDouble() ?: JSONObject.NULL)
        .put("sound_id", soundId ?: JSONObject.NULL)
        .put("sound_url", soundUrl ?: JSONObject.NULL)

    companion object {
        fun create(id: String?, caption: String, style: EditStyle, sound: SoundChoice?): VideoDraft = VideoDraft(
            id = id ?: UUID.randomUUID().toString(),
            createdAtMillis = System.currentTimeMillis(),
            caption = caption,
            filter = style.filter.name,
            text = style.text,
            textPosition = style.textPosition.name,
            soundTitle = sound?.title,
            soundArtist = sound?.artist,
            soundHue = sound?.hue,
            soundId = sound?.soundId,
            // เพลงจากคลังเก็บแค่ id
            soundUrl = sound?.sourceUrl?.takeIf { MusicLibrary.track(sound.soundId) == null },
        )

        private fun JSONObject.textOrNull(key: String): String? =
            if (isNull(key) || !has(key)) null else optString(key).takeIf { it.isNotEmpty() }

        fun fromJson(json: JSONObject): VideoDraft = VideoDraft(
            id = json.getString("id"),
            createdAtMillis = json.optLong("created_at", System.currentTimeMillis()),
            caption = json.optString("caption", ""),
            filter = json.optString("filter", VideoFilter.None.name),
            text = json.optString("text", ""),
            textPosition = json.optString("text_position", TextPosition.Center.name),
            soundTitle = json.textOrNull("sound_title"),
            soundArtist = json.textOrNull("sound_artist"),
            soundHue = if (json.isNull("sound_hue") || !json.has("sound_hue")) null else json.optDouble("sound_hue", 0.6).toFloat(),
            soundId = json.textOrNull("sound_id"),
            soundUrl = json.textOrNull("sound_url"),
        )
    }
}

/** ที่เก็บร่างในเครื่อง (โฟลเดอร์ no-backup ของแอป) */
class DraftLibrary private constructor(private val root: File) {
    var drafts: List<VideoDraft> by mutableStateOf(emptyList())
        private set

    init {
        reload()
    }

    private fun folder(id: String) = File(root, id)
    fun videoFile(id: String) = File(folder(id), "video.mp4")
    fun coverFile(id: String) = File(folder(id), "cover.jpg")
    private fun metaFile(id: String) = File(folder(id), "draft.json")

    fun reload() {
        val list = root.listFiles()?.mapNotNull { dir ->
            runCatching {
                val draft = VideoDraft.fromJson(JSONObject(metaFile(dir.name).readText()))
                draft.takeIf { videoFile(it.id).length() > 0 }
            }.getOrNull()
        }.orEmpty()
        drafts = list.sortedByDescending { it.createdAtMillis }
    }

    fun find(id: String): VideoDraft? = drafts.firstOrNull { it.id == id }

    /** บันทึกร่าง (ย้ายไฟล์วิดีโอเข้ามาเก็บ) id เดิมจะเขียนทับ */
    fun save(video: File, cover: ByteArray?, draft: VideoDraft): Boolean = runCatching {
        val dir = folder(draft.id).apply { mkdirs() }
        val target = videoFile(draft.id)
        if (video.canonicalPath != target.canonicalPath) {
            target.delete()
            if (!video.renameTo(target)) {
                video.copyTo(target, overwrite = true)
                video.delete()
            }
        }
        if (cover != null) coverFile(draft.id).writeBytes(cover)
        File(dir, "draft.json").writeText(draft.toJson().toString())
        reload()
        true
    }.getOrDefault(false)

    fun delete(id: String) {
        folder(id).deleteRecursively()
        reload()
    }

    companion object {
        @Volatile
        private var instance: DraftLibrary? = null

        fun get(context: Context): DraftLibrary = instance ?: synchronized(this) {
            instance ?: DraftLibrary(File(context.applicationContext.noBackupFilesDir, "drafts").apply { mkdirs() })
                .also { instance = it }
        }
    }
}

/** แถว "ร่าง (n)" บนโปรไฟล์ของเรา */
@Composable
fun DraftsEntryRow(count: Int, onOpen: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 8.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(FlickoColors.SurfaceRaised)
            .clickable(onClick = onOpen)
            .padding(horizontal = 14.dp)
            .height(48.dp),
    ) {
        Icon(Icons.Filled.Drafts, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(20.dp))
        Spacer(modifier = Modifier.width(10.dp))
        Text(
            stringResource(R.string.drafts_entry, count.toString()),
            color = Color.White,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f),
        )
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = FlickoColors.TextTertiary)
    }
}

/** หน้ารวมร่าง: แตะเพื่อแก้ต่อ / กดค้างเพื่อลบ */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun DraftsScreen(onBack: () -> Unit, onOpen: (String) -> Unit) {
    val context = LocalContext.current
    val library = DraftLibrary.get(context)
    var pendingDelete by remember { mutableStateOf<VideoDraft?>(null) }

    pendingDelete?.let { draft ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            containerColor = FlickoColors.SurfaceRaised,
            title = { Text(stringResource(R.string.drafts_deleteConfirm), color = Color.White, fontSize = 16.sp) },
            confirmButton = {
                TextButton(onClick = {
                    library.delete(draft.id)
                    pendingDelete = null
                }) { Text(stringResource(R.string.drafts_delete), color = FlickoColors.Brand) }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) {
                    Text(stringResource(R.string.common_cancel), color = FlickoColors.TextSecondary)
                }
            },
        )
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        SimpleTopBar(
            title = stringResource(R.string.drafts_title),
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
        )
        if (library.drafts.isEmpty()) {
            Text(
                stringResource(R.string.drafts_empty),
                color = FlickoColors.TextSecondary,
                fontSize = 15.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 80.dp),
            )
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(110.dp),
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Text(
                        stringResource(R.string.drafts_hint),
                        color = FlickoColors.TextTertiary,
                        fontSize = 12.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(8.dp),
                    )
                }
                items(library.drafts, key = { it.id }) { draft ->
                    DraftCell(
                        library = library,
                        draft = draft,
                        modifier = Modifier.combinedClickable(
                            onClick = { onOpen(draft.id) },
                            onLongClick = { pendingDelete = draft },
                        ),
                    )
                }
            }
        }
    }
}

@Composable
private fun DraftCell(library: DraftLibrary, draft: VideoDraft, modifier: Modifier) {
    val bitmap = remember(draft.id, draft.createdAtMillis) {
        runCatching { BitmapFactory.decodeFile(library.coverFile(draft.id).path)?.asImageBitmap() }.getOrNull()
    }
    Box(
        contentAlignment = Alignment.BottomStart,
        modifier = modifier
            .aspectRatio(3f / 4f)
            .background(FlickoColors.SurfaceRaised),
    ) {
        if (bitmap != null) {
            Image(bitmap = bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.6f)))),
        )
        Text(
            android.text.format.DateUtils.getRelativeTimeSpanString(draft.createdAtMillis).toString(),
            color = Color.White,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(6.dp),
        )
    }
}

/** เปิดร่างกลับเข้าหน้าตัดต่อ */
@Composable
fun DraftEditorScreen(draftId: String, onClose: () -> Unit) {
    val context = LocalContext.current
    val library = DraftLibrary.get(context)
    val draft = remember(draftId) { library.find(draftId) }
    var input by remember { mutableStateOf<EditorInput?>(null) }
    var failed by remember { mutableStateOf(false) }
    var soundFile by remember { mutableStateOf<File?>(null) }
    val sound = remember(draftId) { draft?.sound }

    LaunchedEffect(draftId) {
        if (draft == null) {
            failed = true
            return@LaunchedEffect
        }
        val uri = Uri.fromFile(library.videoFile(draft.id))
        val duration = runCatching { VideoProcessing.durationMs(context, uri) }.getOrDefault(0L)
        if (duration <= 0) {
            failed = true
            return@LaunchedEffect
        }
        input = EditorInput(uri, duration, null)
        if (sound != null) soundFile = VideoEffects.downloadSound(context, sound.sourceUrl)
    }

    val current = input
    if (current != null && draft != null) {
        EditorScreen(
            input = current,
            sound = sound,
            soundFile = soundFile,
            draft = draft,
            onBack = onClose,
            onPosted = onClose,
        )
    } else {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            if (failed) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.create_prepareFailed), color = Color.White)
                    TextButton(onClick = onClose) { Text(stringResource(R.string.common_close), color = FlickoColors.Brand) }
                }
            } else {
                CircularProgressIndicator(color = Color.White)
            }
        }
    }
}
