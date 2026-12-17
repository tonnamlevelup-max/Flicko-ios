package com.flicko.app.safety

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.ModerationItem
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import com.flicko.app.ui.ThumbnailImage
import kotlinx.coroutines.launch

/** หน้าผู้ดูแล: ดูรายงาน แล้วเลือก ปล่อยผ่าน / ซ่อนคลิป / คืนคลิป / ลบคอมเมนต์ / แบน */
@Composable
fun ModerationScreen(onBack: () -> Unit) {
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ModerationItem>?>(null) }
    var failed by remember { mutableStateOf(false) }
    var reloadKey by remember { mutableIntStateOf(0) }
    var banTarget by remember { mutableStateOf<ModerationItem?>(null) }

    LaunchedEffect(reloadKey) {
        val result = store.moderationQueue()
        failed = result == null
        items = result ?: emptyList()
    }

    val act: (ModerationItem, String) -> Unit = { item, action ->
        scope.launch {
            if (store.resolveReport(item.reportId, action)) store.toastRes = R.string.mod_done
            reloadKey += 1
        }
    }

    banTarget?.let { item ->
        ConfirmDialog(
            title = stringResource(R.string.mod_banConfirm),
            message = null,
            confirm = stringResource(R.string.mod_ban),
            onConfirm = {
                banTarget = null
                act(item, "ban_user")
            },
            onCancel = { banTarget = null },
        )
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface),
    ) {
        SimpleTopBar(title = stringResource(R.string.mod_title), onBack = onBack, backDescription = stringResource(R.string.common_back))
        val list = items
        when {
            list == null -> Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                CircularProgressIndicator(color = FlickoColors.Brand)
            }
            failed -> Text(
                stringResource(R.string.error_generic),
                color = FlickoColors.TextSecondary,
                modifier = Modifier.padding(24.dp),
            )
            list.isEmpty() -> Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
                modifier = Modifier.fillMaxSize(),
            ) {
                Icon(Icons.Filled.Shield, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(44.dp))
                Text(stringResource(R.string.mod_empty), color = FlickoColors.TextSecondary, modifier = Modifier.padding(top = 8.dp))
            }
            else -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                items(list, key = { it.reportId }) { item ->
                    ModerationRow(item = item, onAction = { action ->
                        if (action == "ban_user") banTarget = item else act(item, action)
                    })
                    HorizontalDivider(color = FlickoColors.Divider)
                }
            }
        }
    }
}

@Composable
private fun ModerationRow(item: ModerationItem, onAction: (String) -> Unit) {
    val context = LocalContext.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 12.dp),
    ) {
        if (item.videoId != null) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(width = 60.dp, height = 80.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .clickable {
                        item.videoUrl?.let { url ->
                            runCatching {
                                context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(url), "video/mp4"))
                            }
                        }
                    },
            ) {
                ThumbnailImage(source = item.videoThumbnailUrl, modifier = Modifier.fillMaxSize())
                Icon(Icons.Filled.PlayArrow, contentDescription = null, tint = Color.White)
            }
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(4.dp),
            modifier = Modifier
                .weight(1f)
                .padding(start = if (item.videoId != null) 12.dp else 0.dp),
        ) {
            Text(stringResource(reasonRes(item.reason)), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            item.targetUsername?.let {
                Text(stringResource(R.string.mod_target, it), color = FlickoColors.TextSecondary, fontSize = 13.sp)
            }
            val body = item.commentText?.let { "“$it”" } ?: item.videoCaption?.takeIf { it.isNotEmpty() }
            body?.let { Text(it, color = Color.White, fontSize = 13.sp, maxLines = 3) }
            if (item.details.isNotEmpty()) {
                Text(item.details, color = FlickoColors.TextTertiary, fontSize = 12.sp, maxLines = 3)
            }
            val by = stringResource(R.string.mod_reportedBy, item.reporterUsername)
            val count = if (item.videoReportCount > 1) " · " + stringResource(R.string.mod_reportCount, item.videoReportCount.toString()) else ""
            Text(by + count, color = FlickoColors.TextTertiary, fontSize = 12.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (item.videoIsHidden) Badge(stringResource(R.string.mod_hidden))
                if (item.targetIsBanned) Badge(stringResource(R.string.mod_banned))
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier
                    .padding(top = 4.dp)
                    .horizontalScroll(rememberScrollState()),
            ) {
                ActionChip(stringResource(R.string.mod_dismiss)) { onAction("dismiss") }
                if (item.videoId != null) {
                    if (item.videoIsHidden) {
                        ActionChip(stringResource(R.string.mod_restore)) { onAction("restore_video") }
                    } else {
                        ActionChip(stringResource(R.string.mod_hide), destructive = true) { onAction("hide_video") }
                    }
                }
                if (item.commentId != null) {
                    ActionChip(stringResource(R.string.mod_deleteComment), destructive = true) { onAction("delete_comment") }
                }
                if (item.targetUserId != null) {
                    if (item.targetIsBanned) {
                        ActionChip(stringResource(R.string.mod_unban)) { onAction("unban_user") }
                    } else {
                        ActionChip(stringResource(R.string.mod_ban), destructive = true) { onAction("ban_user") }
                    }
                }
            }
        }
    }
}

@Composable
private fun Badge(text: String) {
    Text(
        text,
        color = Color.White,
        fontSize = 11.sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(FlickoColors.Brand.copy(alpha = 0.25f))
            .padding(horizontal = 8.dp, vertical = 3.dp),
    )
}

@Composable
private fun ActionChip(text: String, destructive: Boolean = false, onClick: () -> Unit) {
    Text(
        text,
        color = if (destructive) FlickoColors.Brand else Color.White,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(Color.White.copy(alpha = 0.08f))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp),
    )
}
