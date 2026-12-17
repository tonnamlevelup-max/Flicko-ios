package com.flicko.app.feed

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.UserProfile
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.ThumbnailImage
import kotlinx.coroutines.launch

/** แชร์คลิปให้เพื่อนใน Flicko (ส่งเข้าแชต) + ปุ่มแชร์ออกไปแอปอื่น */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ShareToFriendsSheet(video: Video, shareText: String, onDismiss: () -> Unit) {
    val store = LocalAppStore.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var people by remember { mutableStateOf<List<UserProfile>?>(null) }
    val selected = remember { mutableStateListOf<String>() }
    var query by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        people = store.shareCandidates()
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = FlickoColors.Surface,
        contentColor = Color.White,
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Text(
                stringResource(R.string.share_title),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .align(Alignment.CenterHorizontally)
                    .padding(bottom = 10.dp),
            )
            SearchBox(query, stringResource(R.string.share_search)) { query = it }
            val text = query.trim().lowercase().removePrefix("@")
            val filtered = people.orEmpty().filter {
                text.isEmpty() || it.username.lowercase().contains(text) || it.displayName.lowercase().contains(text)
            }
            Box(modifier = Modifier.heightIn(min = 160.dp, max = 380.dp)) {
                when {
                    people == null -> CircularProgressIndicator(color = FlickoColors.Brand, modifier = Modifier.align(Alignment.Center))
                    filtered.isEmpty() -> Text(
                        stringResource(if (people.orEmpty().isEmpty()) R.string.share_empty else R.string.follow_noResults),
                        color = FlickoColors.TextSecondary,
                        fontSize = 14.sp,
                        modifier = Modifier.align(Alignment.Center).padding(24.dp),
                    )
                    else -> LazyColumn {
                        items(filtered, key = { it.id }) { person ->
                            val isOn = person.id in selected
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        if (isOn) selected.remove(person.id) else if (selected.size < 20) selected.add(person.id)
                                    }
                                    .padding(horizontal = 16.dp, vertical = 8.dp),
                            ) {
                                Avatar(user = person, size = 44.dp)
                                Column(modifier = Modifier.weight(1f).padding(horizontal = 12.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(person.shownName, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                                        if (person.isVerified) {
                                            Icon(
                                                Icons.Filled.Verified,
                                                contentDescription = null,
                                                tint = FlickoColors.Verified,
                                                modifier = Modifier.padding(start = 4.dp).size(13.dp),
                                            )
                                        }
                                    }
                                    Text("@" + person.username, color = FlickoColors.TextSecondary, fontSize = 13.sp, maxLines = 1)
                                }
                                Icon(
                                    imageVector = if (isOn) Icons.Filled.CheckCircle else Icons.Outlined.Circle,
                                    contentDescription = null,
                                    tint = if (isOn) FlickoColors.Brand else FlickoColors.TextTertiary,
                                    modifier = Modifier.size(24.dp),
                                )
                            }
                        }
                    }
                }
            }
            if (selected.isNotEmpty()) {
                SearchBox(note, stringResource(R.string.share_note), showIcon = false) { note = it.take(1000) }
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 12.dp),
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center,
                    modifier = Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlickoColors.SurfaceRaised)
                        .clickable {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, shareText)
                            }
                            context.startActivity(Intent.createChooser(send, null))
                        },
                ) {
                    Icon(Icons.Outlined.Share, contentDescription = null, modifier = Modifier.size(18.dp))
                    Text(stringResource(R.string.share_more), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 6.dp))
                }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .weight(1f)
                        .height(46.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (selected.isEmpty()) SolidColor(FlickoColors.SurfaceRaised) else FlickoColors.BrandGradient)
                        .clickable(enabled = selected.isNotEmpty() && !sending) {
                            sending = true
                            scope.launch {
                                val ok = store.shareVideo(video.id, selected.toList(), note)
                                sending = false
                                if (ok) onDismiss()
                            }
                        },
                ) {
                    if (sending) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                    } else {
                        Text(
                            if (selected.isEmpty()) stringResource(R.string.share_send) else stringResource(R.string.share_sendCount, selected.size.toString()),
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchBox(value: String, placeholder: String, showIcon: Boolean = true, onChange: (String) -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 4.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(FlickoColors.SurfaceRaised)
            .padding(horizontal = 12.dp, vertical = 10.dp),
    ) {
        if (showIcon) Icon(Icons.Filled.Search, contentDescription = null, tint = FlickoColors.TextTertiary, modifier = Modifier.padding(end = 8.dp))
        Box(modifier = Modifier.weight(1f)) {
            if (value.isEmpty()) Text(placeholder, color = FlickoColors.TextTertiary, fontSize = 15.sp)
            BasicTextField(
                value = value,
                onValueChange = onChange,
                singleLine = true,
                textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                cursorBrush = SolidColor(FlickoColors.Brand),
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

/** การ์ดคลิปที่แชร์มาในแชต (แตะเพื่อดู) */
@Composable
fun SharedVideoCard(videoId: String, onOpen: (Video) -> Unit) {
    val store = LocalAppStore.current
    var video by remember(videoId) { mutableStateOf<Video?>(null) }
    var missing by remember(videoId) { mutableStateOf(false) }
    LaunchedEffect(videoId) {
        video = store.fetchVideo(videoId)
        missing = video == null
    }
    Box(
        modifier = Modifier
            .size(width = 150.dp, height = 210.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(FlickoColors.SurfaceRaised)
            .clickable { video?.let(onOpen) },
    ) {
        val current = video
        if (current != null) {
            ThumbnailImage(source = current.thumbnail, modifier = Modifier.fillMaxSize())
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.7f)))),
            )
            Icon(
                Icons.Filled.PlayArrow,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.9f),
                modifier = Modifier.align(Alignment.Center).size(36.dp),
            )
            Column(modifier = Modifier.align(Alignment.BottomStart).padding(8.dp)) {
                Text("@" + current.authorUsername, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                if (current.caption.isNotEmpty()) {
                    Text(current.caption, color = Color.White, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        } else if (missing) {
            Text(
                stringResource(R.string.share_unavailable),
                color = FlickoColors.TextSecondary,
                fontSize = 12.sp,
                modifier = Modifier.align(Alignment.Center).padding(8.dp),
            )
        }
    }
}
