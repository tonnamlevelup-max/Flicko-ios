package com.flicko.app.profile

import androidx.compose.material3.HorizontalDivider
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.GridOn
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.VideoCall
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.TextButton
import androidx.compose.material.icons.filled.MoreVert
import com.flicko.app.safety.ConfirmDialog
import com.flicko.app.safety.ReportSheet
import com.flicko.app.safety.ReportTarget
import kotlinx.coroutines.launch
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.AppStore
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import com.flicko.app.ui.VideoGridCell

enum class ProfileTab { Videos, Liked, Saved }

/** หน้าโปรไฟล์ (ของฉัน และของคนอื่น) */
@Composable
fun ProfileScreen(
    userId: String,
    onBack: (() -> Unit)?,
    onOpenFeed: (List<Video>, Int) -> Unit,
    onEditProfile: () -> Unit,
    onSettings: () -> Unit,
    onMessage: (() -> Unit)? = null,
    onStats: () -> Unit = {},
    onOpenFollows: (String) -> Unit = {},
    onOpenDrafts: () -> Unit = {},
) {
    val store = LocalAppStore.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val drafts = com.flicko.app.create.DraftLibrary.get(context)
    var nicknameOpen by remember { mutableStateOf(false) }
    val isMe = userId == store.myId
    val profile = store.user(userId)
    var tab by rememberSaveable { mutableStateOf(ProfileTab.Videos) }
    var menuOpen by remember { mutableStateOf(false) }
    var reportUser by remember { mutableStateOf(false) }
    var confirmBlock by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val blocked = !isMe && store.isBlocked(userId)

    if (nicknameOpen && profile != null) {
        NicknameDialog(user = profile, onDismiss = { nicknameOpen = false })
    }
    if (reportUser) {
        ReportSheet(ReportTarget(userId = userId), onDismiss = { reportUser = false })
    }
    if (confirmBlock) {
        ConfirmDialog(
            title = stringResource(R.string.safety_blockConfirm, profile?.username ?: ""),
            message = stringResource(R.string.safety_blockExplain),
            confirm = stringResource(R.string.safety_block),
            onConfirm = {
                confirmBlock = false
                scope.launch { store.setBlocked(userId, true) }
            },
            onCancel = { confirmBlock = false },
        )
    }

    LaunchedEffect(userId) {
        store.loadProfile(userId)
        if (isMe) store.loadLikedAndSaved()
    }
    LaunchedEffect(tab) {
        if (isMe && tab != ProfileTab.Videos) store.loadLikedAndSaved()
    }

    val gridVideos: List<Video> = when (tab) {
        ProfileTab.Videos -> store.videosOf(userId)
        ProfileTab.Liked -> store.likedVideos
        ProfileTab.Saved -> store.savedVideos
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        SimpleTopBar(
            title = profile?.let { store.displayName(it) } ?: "",
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
            actions = {
                if (isMe) {
                    IconButton(onClick = onSettings) {
                        Icon(
                            imageVector = Icons.Outlined.Settings,
                            contentDescription = stringResource(R.string.settings_title),
                            tint = Color.White,
                        )
                    }
                } else {
                    Box {
                        IconButton(onClick = { menuOpen = true }) {
                            Icon(
                                imageVector = Icons.Filled.MoreVert,
                                contentDescription = stringResource(R.string.safety_options),
                                tint = Color.White,
                            )
                        }
                        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.nickname_customize)) },
                                onClick = {
                                    menuOpen = false
                                    nicknameOpen = true
                                },
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.safety_reportUser)) },
                                onClick = {
                                    menuOpen = false
                                    reportUser = true
                                },
                            )
                            if (blocked) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.safety_unblock)) },
                                    onClick = {
                                        menuOpen = false
                                        scope.launch { store.setBlocked(userId, false) }
                                    },
                                )
                            } else {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.safety_block), color = FlickoColors.Brand) },
                                    onClick = {
                                        menuOpen = false
                                        confirmBlock = true
                                    },
                                )
                            }
                        }
                    }
                }
            },
        )

        LazyVerticalGrid(
            columns = GridCells.Adaptive(110.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                ProfileHeader(
                    userId = userId,
                    isMe = isMe,
                    onEditProfile = onEditProfile,
                    onSettings = onSettings,
                    onMessage = onMessage,
                    onStats = onStats,
                    onOpenFollows = onOpenFollows,
                )
            }
            item(span = { GridItemSpan(maxLineSpan) }) {
                ProfileTabs(isMe = isMe, selected = tab, onSelect = { tab = it })
            }
            if (isMe && tab == ProfileTab.Videos && drafts.drafts.isNotEmpty()) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    com.flicko.app.create.DraftsEntryRow(count = drafts.drafts.size, onOpen = onOpenDrafts)
                }
            }
            if (blocked) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 56.dp, start = 32.dp, end = 32.dp),
                    ) {
                        Text(
                            text = stringResource(R.string.safety_blockedProfile),
                            color = Color.White,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.Center,
                        )
                        TextButton(onClick = { scope.launch { store.setBlocked(userId, false) } }) {
                            Text(stringResource(R.string.safety_unblock), color = FlickoColors.Brand, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            } else if (gridVideos.isEmpty()) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    EmptyGrid(tab = tab, isMe = isMe)
                }
            } else {
                items(gridVideos, key = { it.id }) { video ->
                    VideoGridCell(video = video, showPin = tab == ProfileTab.Videos && video.isPinned) {
                        onOpenFeed(gridVideos, gridVideos.indexOf(video))
                    }
                }
            }
        }
    }
}

@Composable
private fun ProfileHeader(
    userId: String,
    isMe: Boolean,
    onEditProfile: () -> Unit,
    onSettings: () -> Unit,
    onMessage: (() -> Unit)?,
    onStats: () -> Unit,
    onOpenFollows: (String) -> Unit,
) {
    val store = LocalAppStore.current
    val profile = store.user(userId)
    var showTotalLikes by remember { mutableStateOf(false) }
    if (showTotalLikes) {
        TotalLikesDialog(
            username = profile?.username ?: "",
            total = store.totalLikes(userId),
            onClose = { showTotalLikes = false },
        )
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 12.dp, bottom = 18.dp),
    ) {
        Avatar(user = profile, size = 96.dp)
        Spacer(modifier = Modifier.height(10.dp))
        val nickname = if (isMe) null else store.nickname(userId)
        if (nickname != null) {
            Text(text = nickname, color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "@" + (profile?.username ?: ""),
                color = Color.White,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
            )
            if (profile?.isVerified == true) {
                Icon(
                    imageVector = Icons.Filled.Verified,
                    contentDescription = null,
                    tint = FlickoColors.Verified,
                    modifier = Modifier
                        .padding(start = 4.dp)
                        .size(16.dp),
                )
            }
        }
        Spacer(modifier = Modifier.height(14.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Stat(store.followingCount(userId), stringResource(R.string.profile_following)) { onOpenFollows("following") }
            StatDivider()
            Stat(store.followerCount(userId), stringResource(R.string.profile_followers)) { onOpenFollows("followers") }
            StatDivider()
            Stat(store.totalLikes(userId), stringResource(R.string.profile_likes)) { showTotalLikes = true }
        }
        Spacer(modifier = Modifier.height(16.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (isMe) {
                SecondaryButton(stringResource(R.string.profile_edit), onClick = onEditProfile)
                SecondaryButton(stringResource(R.string.stats_title), onClick = onStats)
                SecondaryButton(stringResource(R.string.settings_title), onClick = onSettings)
            } else {
                val following = store.isFollowing(userId)
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .width(150.dp)
                        .height(42.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (following) FlickoColors.SurfaceRaised else FlickoColors.Brand)
                        .clickable { store.toggleFollow(userId) },
                ) {
                    Text(
                        text = stringResource(if (following) R.string.profile_followingState else R.string.profile_follow),
                        color = Color.White,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                SecondaryButton(
                    stringResource(R.string.profile_message),
                    enabled = onMessage != null && !store.isBlocked(userId),
                    onClick = { onMessage?.invoke() },
                )
            }
        }
        Spacer(modifier = Modifier.height(14.dp))
        val bio = profile?.bio.orEmpty()
        Text(
            text = when {
                bio.isNotEmpty() -> bio
                isMe -> stringResource(R.string.profile_noBioMe)
                else -> stringResource(R.string.profile_noBio)
            },
            color = if (bio.isNotEmpty()) Color.White else FlickoColors.TextTertiary,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = 32.dp),
        )
    }
}

@Composable
private fun Stat(value: Int, label: String, onClick: (() -> Unit)? = null) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .widthIn(min = 90.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
    ) {
        Text(
            text = CountFormatter.compact(value),
            color = Color.White,
            fontSize = 17.sp,
            fontWeight = FontWeight.Bold,
        )
        Text(text = label, color = FlickoColors.TextSecondary, fontSize = 13.sp, maxLines = 1)
    }
}

@Composable
private fun StatDivider() {
    Box(
        modifier = Modifier
            .width(1.dp)
            .height(14.dp)
            .background(FlickoColors.Divider),
    )
}

@Composable
private fun SecondaryButton(title: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .height(42.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(FlickoColors.SurfaceRaised.copy(alpha = if (enabled) 1f else 0.5f))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 18.dp),
    ) {
        Text(
            text = title,
            color = if (enabled) Color.White else FlickoColors.TextTertiary,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

@Composable
private fun ProfileTabs(isMe: Boolean, selected: ProfileTab, onSelect: (ProfileTab) -> Unit) {
    val tabs = if (isMe) ProfileTab.entries.toList() else listOf(ProfileTab.Videos)
    Column {
        Row(modifier = Modifier.fillMaxWidth()) {
            tabs.forEach { item ->
                val isSelected = item == selected
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier
                        .weight(1f)
                        .clickable { onSelect(item) }
                        .padding(top = 10.dp),
                ) {
                    Icon(
                        imageVector = tabIcon(item),
                        contentDescription = stringResource(tabTitle(item)),
                        tint = if (isSelected) Color.White else FlickoColors.TextTertiary,
                        modifier = Modifier.size(22.dp),
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    Box(
                        modifier = Modifier
                            .width(44.dp)
                            .height(2.dp)
                            .background(if (isSelected) Color.White else Color.Transparent),
                    )
                }
            }
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(FlickoColors.Divider),
        )
    }
}

private fun tabIcon(tab: ProfileTab): ImageVector = when (tab) {
    ProfileTab.Videos -> Icons.Filled.GridOn
    ProfileTab.Liked -> Icons.Outlined.FavoriteBorder
    ProfileTab.Saved -> Icons.Outlined.BookmarkBorder
}

private fun tabTitle(tab: ProfileTab): Int = when (tab) {
    ProfileTab.Videos -> R.string.profile_tab_videos
    ProfileTab.Liked -> R.string.profile_tab_liked
    ProfileTab.Saved -> R.string.profile_tab_saved
}

@Composable
private fun EmptyGrid(tab: ProfileTab, isMe: Boolean) {
    val title = when (tab) {
        ProfileTab.Videos -> if (isMe) R.string.profile_empty_myVideos else R.string.profile_empty_userVideos
        ProfileTab.Liked -> R.string.profile_empty_liked
        ProfileTab.Saved -> R.string.profile_empty_saved
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 56.dp, start = 32.dp, end = 32.dp),
    ) {
        Icon(
            imageVector = if (tab == ProfileTab.Videos) Icons.Outlined.VideoCall else tabIcon(tab),
            contentDescription = null,
            tint = FlickoColors.TextTertiary,
            modifier = Modifier.size(40.dp),
        )
        Spacer(modifier = Modifier.height(10.dp))
        Text(
            text = stringResource(title),
            color = Color.White,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
        )
        if (isMe && tab == ProfileTab.Videos) {
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = stringResource(R.string.profile_empty_myVideosBody),
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
            )
        }
    }
}

/** การ์ด "ยอดถูกใจทั้งหมด" เมื่อแตะตัวเลขถูกใจในโปรไฟล์ (ภาพประกอบของ Flicko เอง) */
@Composable
private fun TotalLikesDialog(username: String, total: Int, onClose: () -> Unit) {
    androidx.compose.ui.window.Dialog(onDismissRequest = onClose) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .widthIn(max = 320.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(FlickoColors.SurfaceRaised),
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .padding(top = 28.dp)
                    .size(128.dp)
                    .clip(CircleShape)
                    .background(FlickoColors.Brand.copy(alpha = 0.18f)),
            ) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(96.dp)
                        .clip(CircleShape)
                        .background(FlickoColors.BrandSecondary.copy(alpha = 0.18f)),
                ) {
                    Icon(
                        imageVector = Icons.Filled.Favorite,
                        contentDescription = null,
                        tint = FlickoColors.Brand,
                        modifier = Modifier.size(64.dp),
                    )
                }
            }
            Text(
                stringResource(R.string.likes_title),
                color = Color.White,
                fontSize = 22.sp,
                fontWeight = FontWeight.Black,
                modifier = Modifier.padding(top = 18.dp),
            )
            Text(
                stringResource(R.string.likes_body, username, java.text.NumberFormat.getIntegerInstance().format(total)),
                color = FlickoColors.TextSecondary,
                fontSize = 16.sp,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 22.dp),
            )
            HorizontalDivider(color = FlickoColors.Divider, thickness = 0.5.dp)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(54.dp)
                    .clickable(onClick = onClose),
            ) {
                Text(stringResource(R.string.common_ok), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}
