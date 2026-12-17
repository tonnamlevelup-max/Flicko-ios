package com.flicko.app.discover

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Tag
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.create.SoundChoice
import androidx.compose.foundation.clickable
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.Video
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import com.flicko.app.ui.VideoGridCell

/** ลิงก์จากฟีด/หน้าค้นหาไปหน้าแฮชแท็กหรือเพลง */
sealed interface FeedLink {
    data class Tag(val tag: String) : FeedLink
    data class Sound(val id: String, val title: String, val artist: String, val hue: Float) : FeedLink
    data class Remix(val choice: com.flicko.app.create.RemixChoice) : FeedLink

    companion object {
        fun sound(video: Video): FeedLink = Sound(video.soundKey, video.soundTitle, video.soundArtist, video.soundHue)
    }
}

/** ตัวเปิดหน้าแฮชแท็ก/เพลง (ตั้งค่าใน FlickoApp) */
val LocalFeedNav = staticCompositionLocalOf<(FeedLink) -> Unit> { {} }

@Composable
fun TagScreen(tag: String, onBack: () -> Unit, onOpenFeed: (List<Video>, Int) -> Unit) {
    val store = LocalAppStore.current
    var videos by remember { mutableStateOf<List<Video>?>(null) }
    LaunchedEffect(tag) { videos = store.videosWithTag(tag) }
    val list = videos.orEmpty()
    CollectionScreen(
        title = "#$tag",
        heading = "#$tag",
        subtitle = null,
        countLine = stringResource(R.string.discover_videoCount, list.size.toString()) + " · " +
            stringResource(R.string.tag_views, CountFormatter.compact(list.sumOf { it.viewCount })),
        icon = Icons.Filled.Tag,
        iconBackground = FlickoColors.Brand,
        videos = videos,
        onBack = onBack,
        onOpenFeed = onOpenFeed,
    )
}

@Composable
fun SoundScreen(
    link: FeedLink.Sound,
    onBack: () -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
    onUseSound: (SoundChoice) -> Unit,
) {
    val store = LocalAppStore.current
    var videos by remember { mutableStateOf<List<Video>?>(null) }
    LaunchedEffect(link) { videos = store.videosWithSound(link.id) }
    // คลิปต้นฉบับของเสียงนี้ (ไม่มีแล้ว = คลิปที่เก่าที่สุดที่ใช้เสียงนี้)
    val playable = videos.orEmpty().filter { it.videoUrl.startsWith("http") }
    // เพลงจากคลังของ Flicko ใช้ไฟล์ในแอป
    val sourceUrl = com.flicko.app.create.MusicLibrary.track(link.id)?.link
        ?: (playable.firstOrNull { it.id == link.id } ?: playable.minByOrNull { it.createdAtMillis })?.videoUrl
    CollectionScreen(
        action = sourceUrl?.let { url ->
            stringResource(R.string.sound_use) to { onUseSound(SoundChoice(link.title, link.artist, link.hue, url, link.id)) }
        },
        title = stringResource(R.string.sound_title),
        heading = link.title,
        subtitle = link.artist.ifEmpty { null },
        countLine = stringResource(R.string.discover_videoCount, videos.orEmpty().size.toString()),
        icon = Icons.Filled.MusicNote,
        iconBackground = Color.hsv((link.hue.coerceIn(0f, 1f)) * 360f, 0.75f, 0.85f),
        videos = videos,
        onBack = onBack,
        onOpenFeed = onOpenFeed,
    )
}

@Composable
private fun CollectionScreen(
    action: Pair<String, () -> Unit>? = null,
    title: String,
    heading: String,
    subtitle: String?,
    countLine: String,
    icon: ImageVector,
    iconBackground: Color,
    videos: List<Video>?,
    onBack: () -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        SimpleTopBar(title = title, onBack = onBack, backDescription = stringResource(R.string.common_back))
        LazyVerticalGrid(
            columns = GridCells.Adaptive(110.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
            contentPadding = PaddingValues(bottom = 24.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                ) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(96.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(iconBackground),
                    ) {
                        Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(44.dp))
                    }
                    Column(modifier = Modifier.padding(start = 16.dp)) {
                        Text(
                            heading,
                            color = Color.White,
                            fontSize = 21.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (subtitle != null) {
                            Text(subtitle, color = FlickoColors.TextSecondary, fontSize = 15.sp)
                        }
                        Text(countLine, color = FlickoColors.TextSecondary, fontSize = 14.sp)
                        if (action != null) {
                            Text(
                                "♪ " + action.first,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .padding(top = 8.dp)
                                    .clip(RoundedCornerShape(50))
                                    .background(FlickoColors.Brand)
                                    .clickable(onClick = action.second)
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                            )
                        }
                    }
                }
            }
            when {
                videos == null -> item(span = { GridItemSpan(maxLineSpan) }) {
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxWidth().padding(top = 40.dp)) {
                        CircularProgressIndicator(color = FlickoColors.Brand)
                    }
                }
                videos.isEmpty() -> item(span = { GridItemSpan(maxLineSpan) }) {
                    Text(
                        stringResource(R.string.tag_empty),
                        color = FlickoColors.TextSecondary,
                        fontSize = 15.sp,
                        modifier = Modifier.padding(top = 40.dp, start = 24.dp, end = 24.dp),
                    )
                }
                else -> items(videos, key = { it.id }) { video ->
                    VideoGridCell(video) { onOpenFeed(videos, videos.indexOf(video)) }
                }
            }
        }
    }
}
