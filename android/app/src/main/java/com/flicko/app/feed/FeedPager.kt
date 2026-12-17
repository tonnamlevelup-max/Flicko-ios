package com.flicko.app.feed

import android.view.LayoutInflater
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.flicko.app.R
import com.flicko.app.data.Video
import com.flicko.app.data.LocalAppStore
import kotlinx.coroutines.delay

/** ฟีดแนวตั้ง ปัดขึ้นลงทีละคลิปแบบเต็มจอ */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun FeedPager(
    videos: List<Video>,
    pagerState: PagerState,
    isActive: Boolean,
    modifier: Modifier = Modifier,
    bottomInset: Dp = 0.dp,
    onOpenProfile: ((String) -> Unit)? = null,
) {
    val context = LocalContext.current
    val pool = remember { FeedPlayerPool(context.applicationContext) }
    DisposableEffect(pool) {
        onDispose { pool.releaseAll() }
    }

    val currentIndex = pagerState.settledPage
    val videoIds = videos.map { it.id }
    LaunchedEffect(videoIds, currentIndex, isActive) {
        pool.update(videos, currentIndex, isActive)
    }

    // นับ 1 วิว เมื่อคลิปเล่นอยู่บนจอครบ 2 วินาที (หยุด/ปัดออกก่อน = ไม่นับ)
    val store = LocalAppStore.current
    val currentId = videos.getOrNull(currentIndex)?.id
    val playing = isActive && !pool.isUserPaused
    LaunchedEffect(currentId, playing) {
        if (currentId == null || !playing) return@LaunchedEffect
        delay(2_000)
        store.recordView(currentId)
    }

    VerticalPager(
        state = pagerState,
        modifier = modifier.fillMaxSize(),
        beyondViewportPageCount = 1,
        key = { index -> videos[index].id },
    ) { page ->
        val video = videos[page]
        val isCurrent = page == currentIndex
        VideoPage(
            video = video,
            player = pool.players[video.id],
            isPaused = isCurrent && pool.isUserPaused,
            isPlaying = isCurrent && isActive && !pool.isUserPaused,
            bottomInset = bottomInset,
            onTogglePause = { pool.togglePause() },
            onOpenProfile = onOpenProfile,
        )
    }
}

/** แสดงวิดีโอด้วย PlayerView แบบ TextureView ไม่มีปุ่มควบคุม */
@Composable
fun PlayerSurface(player: ExoPlayer, modifier: Modifier = Modifier) {
    AndroidView(
        factory = { ctx ->
            LayoutInflater.from(ctx).inflate(R.layout.feed_player_view, null, false) as PlayerView
        },
        update = { view ->
            if (view.player !== player) view.player = player
        },
        onRelease = { view -> view.player = null },
        modifier = modifier,
    )
}
