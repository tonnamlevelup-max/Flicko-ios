package com.flicko.app.safety

import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Block
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.create.RemixChoice
import androidx.compose.material.icons.outlined.ViewColumn
import androidx.compose.material.icons.outlined.ContentCut
import com.flicko.app.data.AppStore
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.Video
import com.flicko.app.ui.FlickoColors
import kotlinx.coroutines.launch

/** สิ่งที่ถูกรายงาน */
data class ReportTarget(val videoId: String? = null, val userId: String? = null, val commentId: String? = null)

/** เมนู "..." ของคลิป: รายงาน, ไม่สนใจ (ซ่อน), บล็อก, ลบ (คลิปของเรา) */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VideoOptionsSheet(video: Video, onDismiss: () -> Unit, onRemix: ((RemixChoice.Kind) -> Unit)? = null) {
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    val isMine = video.authorId == store.myId
    val authorName = store.user(video.authorId)?.username ?: video.authorUsername
    var report by remember { mutableStateOf(false) }
    var confirmBlock by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    if (report) {
        ReportSheet(ReportTarget(videoId = video.id), onDismiss = {
            report = false
            onDismiss()
        })
        return
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = FlickoColors.Surface,
        contentColor = Color.White,
    ) {
        Column(modifier = Modifier.padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
            Text(
                stringResource(R.string.safety_options),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(bottom = 10.dp).align(Alignment.CenterHorizontally),
            )
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(FlickoColors.SurfaceRaised),
            ) {
                if (onRemix != null && video.videoUrl.startsWith("http")) {
                    OptionRow(Icons.Outlined.ViewColumn, stringResource(R.string.remix_duet)) { onRemix(RemixChoice.Kind.Duet) }
                    OptionRow(Icons.Outlined.ContentCut, stringResource(R.string.remix_stitch)) { onRemix(RemixChoice.Kind.Stitch) }
                }
                if (isMine) {
                    val pinned = store.video(video.id)?.isPinned ?: video.isPinned
                    OptionRow(
                        Icons.Outlined.PushPin,
                        stringResource(if (pinned) R.string.pin_remove else R.string.pin_add),
                    ) {
                        scope.launch {
                            store.setPinned(video.id, !pinned)
                            onDismiss()
                        }
                    }
                    OptionRow(Icons.Outlined.Delete, stringResource(R.string.safety_delete), destructive = true) { confirmDelete = true }
                } else {
                    OptionRow(Icons.Outlined.Flag, stringResource(R.string.safety_report)) { report = true }
                    OptionRow(Icons.Outlined.VisibilityOff, stringResource(R.string.safety_notInterested)) {
                        scope.launch {
                            store.hideVideo(video.id)
                            onDismiss()
                        }
                    }
                    OptionRow(Icons.Outlined.Block, stringResource(R.string.safety_blockUser, authorName), destructive = true) {
                        confirmBlock = true
                    }
                }
            }
        }
    }

    if (confirmBlock) {
        ConfirmDialog(
            title = stringResource(R.string.safety_blockConfirm, authorName),
            message = stringResource(R.string.safety_blockExplain),
            confirm = stringResource(R.string.safety_block),
            onConfirm = {
                confirmBlock = false
                scope.launch {
                    store.setBlocked(video.authorId, true)
                    onDismiss()
                }
            },
            onCancel = { confirmBlock = false },
        )
    }
    if (confirmDelete) {
        ConfirmDialog(
            title = stringResource(R.string.safety_deleteConfirm),
            message = null,
            confirm = stringResource(R.string.safety_delete),
            onConfirm = {
                confirmDelete = false
                scope.launch {
                    store.deleteVideo(video)
                    onDismiss()
                }
            },
            onCancel = { confirmDelete = false },
        )
    }
}

@Composable
fun ConfirmDialog(title: String, message: String?, confirm: String, onConfirm: () -> Unit, onCancel: () -> Unit) {
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(title) },
        text = {
            if (message != null) Text(message)
        },
        confirmButton = {
            TextButton(onClick = onConfirm) { Text(confirm, color = FlickoColors.Brand) }
        },
        dismissButton = {
            TextButton(onClick = onCancel) { Text(stringResource(R.string.common_cancel)) }
        },
        containerColor = FlickoColors.SurfaceRaised,
    )
}

@Composable
private fun OptionRow(icon: ImageVector, label: String, destructive: Boolean = false, onClick: () -> Unit) {
    val color = if (destructive) FlickoColors.Brand else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp)
            .height(54.dp),
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(22.dp))
        Spacer(modifier = Modifier.width(14.dp))
        Text(label, color = color, fontSize = 16.sp, fontWeight = FontWeight.Medium)
    }
}

/** เลือกเหตุผลที่รายงาน + รายละเอียด (ไม่บังคับ) */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReportSheet(target: ReportTarget, onDismiss: () -> Unit) {
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    var reason by remember { mutableStateOf<String?>(null) }
    var details by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = FlickoColors.Surface,
        contentColor = Color.White,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .imePadding()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp)
                .padding(bottom = 16.dp),
        ) {
            Text(stringResource(R.string.safety_report), fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(modifier = Modifier.height(4.dp))
            Text(stringResource(R.string.report_why), color = FlickoColors.TextSecondary, fontSize = 14.sp)
            Spacer(modifier = Modifier.height(8.dp))
            AppStore.reportReasons.forEach { item ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { reason = item }
                        .padding(vertical = 2.dp),
                ) {
                    RadioButton(
                        selected = reason == item,
                        onClick = { reason = item },
                        colors = RadioButtonDefaults.colors(selectedColor = FlickoColors.Brand),
                    )
                    Text(stringResource(reasonRes(item)), fontSize = 15.sp)
                }
            }
            OutlinedTextField(
                value = details,
                onValueChange = { details = it.take(500) },
                placeholder = { Text(stringResource(R.string.report_detailsPlaceholder)) },
                minLines = 2,
                maxLines = 5,
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = FlickoColors.Brand,
                    unfocusedBorderColor = FlickoColors.Divider,
                    focusedTextColor = Color.White,
                    unfocusedTextColor = Color.White,
                ),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp),
            )
            Text(
                stringResource(R.string.report_footer),
                color = FlickoColors.TextTertiary,
                fontSize = 12.sp,
                modifier = Modifier.padding(vertical = 8.dp),
            )
            val enabled = reason != null && !sending
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = androidx.compose.foundation.layout.Arrangement.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(50.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (enabled) FlickoColors.Brand else FlickoColors.SurfaceRaised)
                    .clickable(enabled = enabled) {
                        val chosen = reason ?: return@clickable
                        sending = true
                        scope.launch {
                            val ok = store.report(target.videoId, target.userId, target.commentId, chosen, details.trim())
                            sending = false
                            if (ok) onDismiss()
                        }
                    },
            ) {
                if (sending) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                } else {
                    Text(stringResource(R.string.report_submit), color = Color.White, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

internal fun reasonRes(reason: String): Int = when (reason) {
    "spam" -> R.string.report_reason_spam
    "nudity" -> R.string.report_reason_nudity
    "violence" -> R.string.report_reason_violence
    "harassment" -> R.string.report_reason_harassment
    "hate" -> R.string.report_reason_hate
    "minor_safety" -> R.string.report_reason_minor_safety
    "self_harm" -> R.string.report_reason_self_harm
    else -> R.string.report_reason_other
}
