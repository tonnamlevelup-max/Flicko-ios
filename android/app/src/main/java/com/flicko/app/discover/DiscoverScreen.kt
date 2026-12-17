package com.flicko.app.discover

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Tag
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import kotlinx.coroutines.delay
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.AppStore
import com.flicko.app.data.HashtagStat
import com.flicko.app.data.SearchResults
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.UserProfile
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.VideoGridCell

/** ค้นหา: ผู้ใช้ แฮชแท็ก คลิปยอดนิยม (ค้นจาก Supabase) */
@Composable
fun DiscoverScreen(
    onOpenProfile: (String) -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
) {
    val store = LocalAppStore.current
    val feedNav = LocalFeedNav.current
    var query by rememberSaveable { mutableStateOf("") }
    val trimmed = query.trim()
    val focusManager = LocalFocusManager.current
    var results by remember { mutableStateOf(SearchResults()) }
    var isSearching by remember { mutableStateOf(false) }

    // รอให้พิมพ์หยุด 0.35 วิ แล้วค่อยค้น (พิมพ์ต่อ = ยกเลิกของเดิม)
    LaunchedEffect(trimmed) {
        if (trimmed.isEmpty()) {
            results = SearchResults()
            isSearching = false
            return@LaunchedEffect
        }
        isSearching = true
        delay(350)
        results = store.search(trimmed)
        isSearching = false
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background)
            .statusBarsPadding(),
    ) {
        SearchField(
            value = query,
            onValueChange = { query = it },
            onClear = {
                query = ""
                focusManager.clearFocus()
            },
            onSearch = { focusManager.clearFocus() },
        )

        LazyVerticalGrid(
            columns = GridCells.Adaptive(110.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
            contentPadding = PaddingValues(bottom = 16.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            if (trimmed.isEmpty()) {
                browseContent(store, onHashtag = { feedNav(FeedLink.Tag(it)) }, onOpenProfile, onOpenFeed)
            } else {
                resultsContent(results, isSearching, trimmed, onHashtag = { feedNav(FeedLink.Tag(it)) }, onOpenProfile, onOpenFeed)
            }
        }
    }
}

private fun LazyGridScope.fullLine(content: @Composable () -> Unit) {
    item(span = { GridItemSpan(maxLineSpan) }) { content() }
}

private fun LazyGridScope.browseContent(
    store: AppStore,
    onHashtag: (String) -> Unit,
    onOpenProfile: (String) -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
) {
    fullLine { SectionTitle(stringResource(R.string.discover_trending)) }
    fullLine {
        LazyRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(horizontal = 14.dp),
        ) {
            items(store.hashtagStats().take(12), key = { it.tag }) { tag ->
                HashtagChip(tag) { onHashtag(tag.tag) }
            }
        }
    }
    fullLine { SectionTitle(stringResource(R.string.discover_creators)) }
    store.suggestedCreators.forEach { user ->
        fullLine { UserRow(user, onOpenProfile) }
    }
    fullLine { SectionTitle(stringResource(R.string.discover_popular)) }
    val popular = store.popularVideos
    items(popular, key = { "popular_" + it.id }) { video ->
        VideoGridCell(video) { onOpenFeed(popular, popular.indexOf(video)) }
    }
}

private fun LazyGridScope.resultsContent(
    results: SearchResults,
    isSearching: Boolean,
    query: String,
    onHashtag: (String) -> Unit,
    onOpenProfile: (String) -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
) {
    val users = results.users
    val tags = results.hashtags
    val videos = results.videos

    if (isSearching && results.isEmpty) {
        fullLine {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 60.dp),
            ) {
                CircularProgressIndicator(color = FlickoColors.Brand)
            }
        }
        return
    }
    if (users.isEmpty() && tags.isEmpty() && videos.isEmpty()) {
        fullLine {
            Text(
                text = stringResource(R.string.discover_noResults, query),
                color = FlickoColors.TextSecondary,
                fontSize = 15.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 60.dp, start = 24.dp, end = 24.dp),
            )
        }
        return
    }
    if (users.isNotEmpty()) {
        fullLine { SectionTitle(stringResource(R.string.discover_users)) }
        users.forEach { user -> fullLine { UserRow(user, onOpenProfile) } }
    }
    if (tags.isNotEmpty()) {
        fullLine { SectionTitle(stringResource(R.string.discover_hashtags)) }
        tags.forEach { tag -> fullLine { HashtagRow(tag) { onHashtag(tag.tag) } } }
    }
    if (videos.isNotEmpty()) {
        fullLine { SectionTitle(stringResource(R.string.discover_videos)) }
        items(videos, key = { "result_" + it.id }) { video ->
            VideoGridCell(video) { onOpenFeed(videos, videos.indexOf(video)) }
        }
    }
}

@Composable
private fun SearchField(
    value: String,
    onValueChange: (String) -> Unit,
    onClear: () -> Unit,
    onSearch: () -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 8.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(FlickoColors.SurfaceRaised)
            .height(42.dp)
            .padding(horizontal = 12.dp),
    ) {
        Icon(Icons.Filled.Search, contentDescription = null, tint = FlickoColors.TextTertiary)
        Box(
            contentAlignment = Alignment.CenterStart,
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 8.dp),
        ) {
            if (value.isEmpty()) {
                Text(
                    text = stringResource(R.string.discover_searchPlaceholder),
                    color = FlickoColors.TextTertiary,
                    fontSize = 15.sp,
                    maxLines = 1,
                )
            }
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                cursorBrush = SolidColor(FlickoColors.Brand),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { onSearch() }),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (value.isNotEmpty()) {
            Icon(
                imageVector = Icons.Filled.Cancel,
                contentDescription = stringResource(R.string.common_cancel),
                tint = FlickoColors.TextTertiary,
                modifier = Modifier
                    .size(20.dp)
                    .clickable(onClick = onClear),
            )
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(
        text = text,
        color = Color.White,
        fontSize = 17.sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 18.dp, bottom = 8.dp),
    )
}

@Composable
private fun HashtagChip(tag: HashtagStat, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(FlickoColors.SurfaceRaised)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        Text("#", color = FlickoColors.Brand, fontWeight = FontWeight.Bold, fontSize = 14.sp)
        Spacer(modifier = Modifier.width(3.dp))
        Text(tag.tag, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
    }
}

@Composable
private fun HashtagRow(tag: HashtagStat, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 6.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .background(FlickoColors.SurfaceRaised),
        ) {
            Icon(Icons.Filled.Tag, contentDescription = null, tint = Color.White)
        }
        Column(modifier = Modifier.padding(start = 12.dp)) {
            Text(tag.tag, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            Text(
                text = stringResource(R.string.discover_videoCount, tag.videoCount.toString()),
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
            )
        }
    }
}

@Composable
private fun UserRow(user: UserProfile, onOpenProfile: (String) -> Unit) {
    val store = LocalAppStore.current
    val following = store.isFollowing(user.id)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onOpenProfile(user.id) }
            .padding(horizontal = 14.dp, vertical = 6.dp),
    ) {
        Avatar(user = user, size = 48.dp)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(user.username, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                if (user.isVerified) {
                    Icon(
                        imageVector = Icons.Filled.Verified,
                        contentDescription = null,
                        tint = FlickoColors.Verified,
                        modifier = Modifier
                            .padding(start = 4.dp)
                            .size(13.dp),
                    )
                }
            }
            Text(
                text = user.displayName + " · " + stringResource(
                    R.string.discover_followerCount,
                    CountFormatter.compact(store.followerCount(user.id)),
                ),
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
                maxLines = 1,
            )
        }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .clip(RoundedCornerShape(6.dp))
                .background(if (following) FlickoColors.SurfaceRaised else FlickoColors.Brand)
                .clickable { store.toggleFollow(user.id) }
                .height(32.dp)
                .padding(horizontal = 14.dp),
        ) {
            Text(
                text = stringResource(if (following) R.string.profile_followingState else R.string.profile_follow),
                color = Color.White,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
            )
        }
    }
}
