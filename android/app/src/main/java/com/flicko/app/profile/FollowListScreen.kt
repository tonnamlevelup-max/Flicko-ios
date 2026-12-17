package com.flicko.app.profile

import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.DropdownMenu
import androidx.compose.material.icons.filled.PersonRemove
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.FollowListState
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.UserProfile
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar

/** รายชื่อ กำลังติดตาม / ผู้ติดตาม (สลับแท็บได้ด้านบน) */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FollowListScreen(userId: String, initialKind: String, onBack: () -> Unit, onOpenProfile: (String) -> Unit) {
    val store = LocalAppStore.current
    var kind by rememberSaveable { mutableStateOf(initialKind) }
    var state by remember { mutableStateOf<FollowListState>(FollowListState.Loading) }
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    var nicknameTarget by remember { mutableStateOf<UserProfile?>(null) }
    LaunchedEffect(kind) {
        state = FollowListState.Loading
        state = store.followList(userId, kind)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        SimpleTopBar(
            title = "@" + (store.user(userId)?.username ?: ""),
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
        )
        SingleChoiceSegmentedButtonRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            SegmentedButton(
                selected = kind == "following",
                onClick = { kind = "following" },
                shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
            ) {
                Text(stringResource(R.string.profile_following) + " " + CountFormatter.compact(store.followingCount(userId)))
            }
            SegmentedButton(
                selected = kind == "followers",
                onClick = { kind = "followers" },
                shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
            ) {
                Text(stringResource(R.string.profile_followers) + " " + CountFormatter.compact(store.followerCount(userId)))
            }
        }

        // ค้นหาในรายชื่อจาก username หรือชื่อที่แสดง
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 6.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(FlickoColors.SurfaceRaised)
                .padding(horizontal = 12.dp, vertical = 10.dp),
        ) {
            Icon(Icons.Filled.Search, contentDescription = null, tint = FlickoColors.TextTertiary, modifier = Modifier.padding(end = 8.dp))
            Box(modifier = Modifier.weight(1f)) {
                if (query.isEmpty()) Text(stringResource(R.string.follow_search), color = FlickoColors.TextTertiary, fontSize = 15.sp)
                BasicTextField(
                    value = query,
                    onValueChange = { query = it },
                    singleLine = true,
                    textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                    cursorBrush = SolidColor(FlickoColors.Brand),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            if (query.isNotEmpty()) {
                Icon(
                    Icons.Filled.Close,
                    contentDescription = null,
                    tint = FlickoColors.TextTertiary,
                    modifier = Modifier
                        .size(18.dp)
                        .clickable { query = "" },
                )
            }
        }

        when (val current = state) {
            FollowListState.Loading -> Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                CircularProgressIndicator(color = FlickoColors.Brand)
            }
            FollowListState.Hidden -> Message(
                Icons.Filled.Lock,
                stringResource(if (kind == "followers") R.string.follow_hiddenFollowers else R.string.follow_hiddenFollowing),
            )
            FollowListState.Failed -> Message(Icons.Filled.People, stringResource(R.string.error_generic))
            is FollowListState.Loaded -> if (current.users.isEmpty()) {
                Message(
                    Icons.Filled.People,
                    stringResource(if (kind == "followers") R.string.follow_emptyFollowers else R.string.follow_emptyFollowing),
                )
            } else if (filterUsers(current.users, query, store.nicknames).isEmpty()) {
                Message(Icons.Filled.Search, stringResource(R.string.follow_noResults))
            } else {
                val canRemove = kind == "followers" && userId == store.myId
                nicknameTarget?.let { target ->
                    NicknameDialog(user = target, onDismiss = { nicknameTarget = null })
                }
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(filterUsers(current.users, query, store.nicknames), key = { it.id }) { user ->
                        FollowRow(
                            user = user,
                            isFollowersTab = kind == "followers",
                            canRemove = canRemove,
                            onOpenProfile = onOpenProfile,
                            onNickname = { nicknameTarget = user },
                            onRemove = {
                                // เอาออกจากจอทันที ถ้าไม่สำเร็จค่อยใส่กลับ
                                state = FollowListState.Loaded(current.users.filter { it.id != user.id })
                                scope.launch {
                                    if (!store.removeFollower(user.id)) state = current
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun Message(icon: ImageVector, text: String) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
    ) {
        Icon(icon, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(40.dp))
        Text(
            text,
            color = FlickoColors.TextSecondary,
            fontSize = 15.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 12.dp),
        )
    }
}

@Composable
private fun FollowRow(
    user: UserProfile,
    isFollowersTab: Boolean,
    canRemove: Boolean,
    onOpenProfile: (String) -> Unit,
    onNickname: () -> Unit,
    onRemove: () -> Unit,
) {
    val store = LocalAppStore.current
    var menuOpen by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onOpenProfile(user.id) }
            .padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        Avatar(user = user, size = 48.dp)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    store.displayName(user),
                    color = Color.White,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (user.isVerified) {
                    Icon(
                        imageVector = Icons.Filled.Verified,
                        contentDescription = null,
                        tint = FlickoColors.Verified,
                        modifier = Modifier
                            .padding(start = 4.dp)
                            .size(14.dp),
                    )
                }
            }
            Text("@" + user.username, color = FlickoColors.TextSecondary, fontSize = 13.sp, maxLines = 1)
        }
        if (user.id != store.myId) {
            val following = store.isFollowing(user.id)
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .width(104.dp)
                    .height(32.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (following) FlickoColors.SurfaceRaised else FlickoColors.Brand)
                    .clickable {
                        store.rememberUser(user)
                        store.toggleFollow(user.id)
                    },
            ) {
                // ในรายชื่อผู้ติดตาม ถ้าเราติดตามกลับแล้ว = เพื่อนกัน
                Text(
                    stringResource(
                        when {
                            following && isFollowersTab -> R.string.follow_friends
                            following -> R.string.profile_followingState
                            isFollowersTab -> R.string.follow_followBack
                            else -> R.string.action_follow
                        },
                    ),
                    color = Color.White,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
        if (user.id != store.myId) {
            Box {
                Icon(
                    imageVector = Icons.Filled.MoreHoriz,
                    contentDescription = stringResource(R.string.safety_options),
                    tint = FlickoColors.TextSecondary,
                    modifier = Modifier
                        .padding(start = 4.dp)
                        .size(32.dp)
                        .clip(RoundedCornerShape(50))
                        .clickable { menuOpen = true }
                        .padding(4.dp),
                )
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.nickname_customize)) },
                        leadingIcon = { Icon(Icons.Filled.Edit, contentDescription = null) },
                        onClick = {
                            menuOpen = false
                            onNickname()
                        },
                    )
                    if (canRemove) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.follow_remove)) },
                            leadingIcon = { Icon(Icons.Filled.PersonRemove, contentDescription = null) },
                            onClick = {
                                menuOpen = false
                                onRemove()
                            },
                        )
                    }
                }
            }
        }
    }
}

private fun filterUsers(users: List<UserProfile>, query: String, nicknames: Map<String, String> = emptyMap()): List<UserProfile> {
    val text = query.trim().lowercase().removePrefix("@")
    if (text.isEmpty()) return users
    return users.filter {
        it.username.lowercase().contains(text) ||
            it.displayName.lowercase().contains(text) ||
            nicknames[it.id]?.lowercase()?.contains(text) == true
    }
}
