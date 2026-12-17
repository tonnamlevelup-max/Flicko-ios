package com.flicko.app.comments

import androidx.compose.ui.text.style.TextAlign
import com.flicko.app.data.EmojiSticker
import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.Comment
import com.flicko.app.data.LocalAppStore
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors

/** sheet คอมเมนต์: ตอบกลับ + ไลก์คอมเมนต์ (บันทึกใน Supabase) */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CommentsSheet(videoId: String, onDismiss: () -> Unit) {
    val store = LocalAppStore.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var draft by remember { mutableStateOf("") }
    var replyTarget by remember { mutableStateOf<Comment?>(null) }
    val focusRequester = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    var isLoading by remember { mutableStateOf(true) }
    var isSending by remember { mutableStateOf(false) }

    LaunchedEffect(videoId) {
        store.loadComments(videoId)
        isLoading = false
    }

    val topLevel = store.topLevelComments(videoId)
    val total = store.commentCount(videoId)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = FlickoColors.Surface,
        contentColor = Color.White,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.72f)
                .imePadding(),
        ) {
            Box(modifier = Modifier.fillMaxWidth().padding(bottom = 6.dp)) {
                Text(
                    text = stringResource(R.string.comments_title, CountFormatter.compact(total)),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.align(Alignment.Center),
                )
                IconButton(onClick = onDismiss, modifier = Modifier.align(Alignment.CenterEnd)) {
                    Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
                }
            }
            HorizontalDivider(color = FlickoColors.Divider)

            if (isLoading && topLevel.isEmpty()) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                ) {
                    CircularProgressIndicator(color = FlickoColors.Brand)
                }
            } else if (topLevel.isEmpty()) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(24.dp),
                ) {
                    Text(
                        text = stringResource(R.string.comments_empty),
                        color = FlickoColors.TextSecondary,
                        fontSize = 15.sp,
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
                ) {
                    items(topLevel, key = { it.id }) { comment ->
                        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            CommentRow(comment = comment, avatarSize = 36.dp, onReply = {
                                replyTarget = comment
                                focusRequester.requestFocus()
                            })
                            store.replies(comment.id, videoId).forEach { reply ->
                                Box(modifier = Modifier.padding(start = 46.dp)) {
                                    CommentRow(comment = reply, avatarSize = 26.dp, onReply = {
                                        replyTarget = comment
                                        focusRequester.requestFocus()
                                    })
                                }
                            }
                        }
                    }
                }
            }

            HorizontalDivider(color = FlickoColors.Divider)
            replyTarget?.let { target ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(FlickoColors.SurfaceRaised.copy(alpha = 0.6f))
                        .padding(horizontal = 16.dp, vertical = 6.dp),
                ) {
                    Text(
                        text = stringResource(R.string.comments_replyingTo, store.user(target.authorId)?.username ?: ""),
                        color = FlickoColors.TextSecondary,
                        fontSize = 13.sp,
                        modifier = Modifier.weight(1f),
                    )
                    Icon(
                        imageVector = Icons.Filled.Close,
                        contentDescription = stringResource(R.string.common_close),
                        tint = FlickoColors.TextTertiary,
                        modifier = Modifier
                            .size(18.dp)
                            .clickable { replyTarget = null },
                    )
                }
            }
            // แตะอีโมจิเพื่อเติมลงช่องคอมเมนต์ (ส่งอีโมจิอย่างเดียว = สติกเกอร์ตัวใหญ่)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp)
                    .padding(top = 6.dp),
            ) {
                EmojiSticker.commentPicks.forEach { emoji ->
                    Text(
                        emoji,
                        fontSize = 24.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .weight(1f)
                            .clickable { draft += emoji }
                            .padding(vertical = 6.dp),
                    )
                }
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
            ) {
                Avatar(user = store.me, size = 32.dp)
                Box(
                    contentAlignment = Alignment.CenterStart,
                    modifier = Modifier
                        .weight(1f)
                        .background(FlickoColors.SurfaceRaised, RoundedCornerShape(20.dp))
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                ) {
                    if (draft.isEmpty()) {
                        Text(
                            text = stringResource(R.string.comments_placeholder),
                            color = FlickoColors.TextTertiary,
                            fontSize = 15.sp,
                        )
                    }
                    BasicTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                        cursorBrush = SolidColor(FlickoColors.Brand),
                        maxLines = 4,
                        modifier = Modifier
                            .fillMaxWidth()
                            .focusRequester(focusRequester),
                    )
                }
                val canSend = draft.isNotBlank() && !isSending
                IconButton(
                    enabled = canSend,
                    onClick = {
                        val parent = replyTarget?.let { it.parentId ?: it.id }
                        val text = draft
                        isSending = true
                        scope.launch {
                            val ok = store.addComment(videoId, text, parent)
                            isSending = false
                            if (ok) {
                                draft = ""
                                replyTarget = null
                            }
                        }
                    },
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.Send,
                        contentDescription = stringResource(R.string.comments_send),
                        tint = if (canSend) FlickoColors.Brand else FlickoColors.TextTertiary,
                    )
                }
            }
        }
    }
}

@Composable
private fun CommentRow(comment: Comment, avatarSize: Dp, onReply: () -> Unit) {
    val store = LocalAppStore.current
    val author = store.user(comment.authorId) ?: comment.authorStub
    val liked = store.isCommentLiked(comment.id)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Avatar(user = author, size = avatarSize)
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = author.username,
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = comment.text,
                color = Color.White,
                fontSize = if (EmojiSticker.isSticker(comment.text)) 40.sp else 15.sp,
            )
            Spacer(modifier = Modifier.height(4.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(
                    text = relativeTime(comment.createdAtMillis),
                    color = FlickoColors.TextTertiary,
                    fontSize = 12.sp,
                )
                Text(
                    text = stringResource(R.string.comments_reply),
                    color = FlickoColors.TextTertiary,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable(onClick = onReply),
                )
            }
        }
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .widthIn(min = 32.dp)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                ) { store.toggleCommentLike(comment.id) },
        ) {
            Icon(
                imageVector = if (liked) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = stringResource(R.string.action_like),
                tint = if (liked) FlickoColors.Brand else FlickoColors.TextTertiary,
                modifier = Modifier.size(16.dp),
            )
            Text(
                text = CountFormatter.compact(store.commentLikeCount(comment)),
                color = FlickoColors.TextTertiary,
                fontSize = 11.sp,
            )
        }
    }
}

private fun relativeTime(millis: Long): String =
    DateUtils.getRelativeTimeSpanString(
        millis,
        System.currentTimeMillis(),
        DateUtils.MINUTE_IN_MILLIS,
        DateUtils.FORMAT_ABBREV_RELATIVE,
    ).toString()

