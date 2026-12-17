package com.flicko.app.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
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
import com.flicko.app.data.CreatorStats
import com.flicko.app.data.LocalAppStore
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import com.flicko.app.ui.ThumbnailImage

/** สถิติครีเอเตอร์: ยอดรวม กราฟยอดวิว 14 วัน และคลิปยอดนิยม */
@Composable
fun StatsScreen(onBack: () -> Unit) {
    val store = LocalAppStore.current
    var stats by remember { mutableStateOf<CreatorStats?>(null) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        val result = store.creatorStats()
        failed = result == null
        stats = result
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface),
    ) {
        SimpleTopBar(title = stringResource(R.string.stats_title), onBack = onBack, backDescription = stringResource(R.string.common_back))
        val current = stats
        when {
            current != null -> StatsContent(current)
            failed -> Text(stringResource(R.string.error_generic), color = FlickoColors.TextSecondary, modifier = Modifier.padding(24.dp))
            else -> Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                CircularProgressIndicator(color = FlickoColors.Brand)
            }
        }
    }
}

@Composable
private fun StatsContent(stats: CreatorStats) {
    Column(
        verticalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Tile(stringResource(R.string.stats_views), stats.totalViews, Icons.Filled.PlayArrow, Modifier.weight(1f))
            Tile(stringResource(R.string.stats_likes), stats.totalLikes, Icons.Filled.Favorite, Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Tile(stringResource(R.string.stats_followers), stats.followers, Icons.Filled.People, Modifier.weight(1f))
            Tile(stringResource(R.string.stats_comments), stats.totalComments, Icons.Filled.ChatBubble, Modifier.weight(1f))
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(FlickoColors.SurfaceRaised)
                .padding(14.dp),
        ) {
            Text(stringResource(R.string.stats_viewsChart), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(
                stringResource(R.string.stats_last7, CountFormatter.compact(stats.viewsLast7)),
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
            )
            Spacer(modifier = Modifier.height(12.dp))
            BarChart(stats.days)
        }

        Text(
            stringResource(R.string.stats_newFollowers7, stats.newFollowersLast7.toString()),
            color = Color.White,
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold,
        )

        if (stats.top.isNotEmpty()) {
            Text(stringResource(R.string.stats_topVideos), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            stats.top.forEachIndexed { index, video ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        (index + 1).toString(),
                        color = FlickoColors.Brand,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Black,
                        modifier = Modifier.width(24.dp),
                    )
                    ThumbnailImage(
                        source = video.thumbnailUrl,
                        modifier = Modifier
                            .size(width = 44.dp, height = 58.dp)
                            .clip(RoundedCornerShape(6.dp)),
                    )
                    Column(modifier = Modifier.padding(start = 12.dp)) {
                        Text(
                            video.caption.ifEmpty { "—" },
                            color = Color.White,
                            fontSize = 14.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            "▶ " + CountFormatter.compact(video.viewCount) + "   ♥ " + CountFormatter.compact(video.likeCount),
                            color = FlickoColors.TextSecondary,
                            fontSize = 12.sp,
                        )
                    }
                }
            }
        }
        Text(stringResource(R.string.stats_note), color = FlickoColors.TextTertiary, fontSize = 12.sp)
    }
}

@Composable
private fun Tile(title: String, value: Int, icon: ImageVector, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(14.dp))
            .background(FlickoColors.SurfaceRaised)
            .padding(14.dp),
    ) {
        Icon(icon, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(18.dp))
        Text(CountFormatter.compact(value), color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Black)
        Text(title, color = FlickoColors.TextSecondary, fontSize = 13.sp)
    }
}

/** กราฟแท่งยอดวิวรายวัน (วาดเอง ไม่ใช้ไลบรารีเพิ่ม) */
@Composable
private fun BarChart(days: List<CreatorStats.Day>) {
    val maxViews = (days.maxOfOrNull { it.views } ?: 0).coerceAtLeast(1)
    Row(
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.Bottom,
        modifier = Modifier
            .fillMaxWidth()
            .height(150.dp),
    ) {
        days.forEachIndexed { index, day ->
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Bottom,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
            ) {
                if (day.views > 0) {
                    Text(CountFormatter.compact(day.views), color = FlickoColors.TextTertiary, fontSize = 9.sp, maxLines = 1)
                }
                val fraction = day.views.toFloat() / maxViews
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height((110f * fraction).coerceAtLeast(2f).dp)
                        .clip(RoundedCornerShape(topStart = 3.dp, topEnd = 3.dp))
                        .background(if (day.views > 0) FlickoColors.Brand else FlickoColors.Divider),
                )
                Text(
                    if (index % 2 == days.size % 2) day.shortLabel else "",
                    color = FlickoColors.TextTertiary,
                    fontSize = 9.sp,
                    maxLines = 1,
                )
            }
        }
    }
}
