package com.flicko.app.feed

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Group
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material.icons.filled.PlayCircle
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAppStore
import com.flicko.app.ui.FlickoColors

enum class FeedKind { Following, ForYou }

/** แท็บ Home: สลับ Following / For You ด้านบน */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun HomeScreen(
    isActive: Boolean,
    onOpenProfile: (String) -> Unit,
    onSearch: () -> Unit,
) {
    val store = LocalAppStore.current
    var feed by rememberSaveable { mutableStateOf(FeedKind.ForYou) }
    val scope = rememberCoroutineScope()

    val forYou = store.forYouVideos
    val following = store.followingVideos
    val forYouPager = rememberPagerState(pageCount = { forYou.size })
    val followingPager = rememberPagerState(pageCount = { following.size })

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black),
    ) {
        when (feed) {
            FeedKind.ForYou -> if (forYou.isEmpty()) {
                FeedStatus(
                    isLoading = store.isLoadingFeed,
                    errorRes = store.feedErrorRes,
                    onRetry = { scope.launch { store.refreshFeeds() } },
                )
            } else {
                FeedPager(
                    videos = forYou,
                    pagerState = forYouPager,
                    isActive = isActive,
                    onOpenProfile = onOpenProfile,
                )
            }
            FeedKind.Following -> if (following.isEmpty()) {
                FollowingEmpty(onGoForYou = { feed = FeedKind.ForYou })
            } else {
                FeedPager(
                    videos = following,
                    pagerState = followingPager,
                    isActive = isActive,
                    onOpenProfile = onOpenProfile,
                )
            }
        }

        FeedTopBar(
            selected = feed,
            onSelect = { feed = it },
            onSearch = onSearch,
            modifier = Modifier.align(Alignment.TopCenter),
        )
    }
}

@Composable
private fun FeedTopBar(
    selected: FeedKind,
    onSelect: (FeedKind) -> Unit,
    onSearch: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(horizontal = 6.dp),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(24.dp),
            modifier = Modifier.align(Alignment.Center),
        ) {
            FeedTab(stringResource(R.string.feed_following), selected == FeedKind.Following) { onSelect(FeedKind.Following) }
            FeedTab(stringResource(R.string.feed_forYou), selected == FeedKind.ForYou) { onSelect(FeedKind.ForYou) }
        }
        IconButton(onClick = onSearch, modifier = Modifier.align(Alignment.CenterEnd)) {
            Icon(
                imageVector = Icons.Filled.Search,
                contentDescription = stringResource(R.string.tab_discover),
                tint = Color.White,
                modifier = Modifier.size(26.dp),
            )
        }
    }
}

@Composable
private fun FeedTab(title: String, selected: Boolean, onClick: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            )
            .padding(vertical = 8.dp),
    ) {
        Text(
            text = title,
            color = if (selected) Color.White else Color.White.copy(alpha = 0.6f),
            fontSize = 17.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
            style = TextStyle(shadow = Shadow(Color.Black.copy(alpha = 0.35f), Offset(0f, 2f), 4f)),
        )
        Spacer(modifier = Modifier.height(5.dp))
        Box(
            modifier = Modifier
                .width(26.dp)
                .height(3.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(if (selected) Color.White else Color.Transparent),
        )
    }
}

@Composable
private fun FollowingEmpty(onGoForYou: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
    ) {
        Icon(
            imageVector = Icons.Filled.Group,
            contentDescription = null,
            tint = FlickoColors.Brand,
            modifier = Modifier.size(48.dp),
        )
        Spacer(modifier = Modifier.height(14.dp))
        Text(
            text = stringResource(R.string.feed_followingEmpty_title),
            color = Color.White,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = stringResource(R.string.feed_followingEmpty_body),
            color = FlickoColors.TextSecondary,
            fontSize = 15.sp,
            textAlign = TextAlign.Center,
        )
        Spacer(modifier = Modifier.height(18.dp))
        Button(
            onClick = onGoForYou,
            colors = ButtonDefaults.buttonColors(containerColor = FlickoColors.Brand, contentColor = Color.White),
        ) {
            Text(stringResource(R.string.feed_followingEmpty_action), fontWeight = FontWeight.SemiBold)
        }
    }
}

/** ฟีดว่าง: กำลังโหลด / โหลดไม่ได้ / ยังไม่มีคลิป */
@Composable
private fun FeedStatus(isLoading: Boolean, errorRes: Int?, onRetry: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
    ) {
        if (isLoading) {
            CircularProgressIndicator(color = FlickoColors.Brand)
        } else {
            Icon(
                imageVector = if (errorRes == null) Icons.Filled.PlayCircle else Icons.Filled.WifiOff,
                contentDescription = null,
                tint = FlickoColors.Brand,
                modifier = Modifier.size(48.dp),
            )
            Spacer(modifier = Modifier.height(14.dp))
            Text(
                text = stringResource(errorRes ?: R.string.feed_empty),
                color = Color.White,
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
            )
            Spacer(modifier = Modifier.height(16.dp))
            Button(
                onClick = onRetry,
                colors = ButtonDefaults.buttonColors(containerColor = FlickoColors.Brand, contentColor = Color.White),
            ) {
                Text(stringResource(R.string.common_retry), fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
