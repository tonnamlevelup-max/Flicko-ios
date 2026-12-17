package com.flicko.app.inbox

import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.GroupConversation
import com.flicko.app.data.GroupMessage
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.LocalInbox
import com.flicko.app.data.UserProfile
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** รูปกลุ่ม: วงกลมไล่สี + ไอคอนคน */
@Composable
fun GroupAvatar(size: Dp) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(FlickoColors.BrandGradient),
    ) {
        Icon(Icons.Filled.Groups, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.5f))
    }
}

/** แถวแชตกลุ่มในรายการข้อความ */
@Composable
internal fun GroupConversationRow(group: GroupConversation, myId: String, onClick: () -> Unit) {
    val unread = group.unreadCount > 0
    val preview = when {
        group.lastBody.isEmpty() -> stringResource(R.string.group_created)
        group.lastSenderId == myId -> stringResource(R.string.inbox_youSaid, group.lastBody)
        else -> group.lastSenderUsername + ": " + group.lastBody
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        GroupAvatar(50.dp)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    group.name,
                    color = Color.White,
                    fontSize = 15.sp,
                    fontWeight = if (unread) FontWeight.Bold else FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                Text(" · ${group.memberCount}", color = FlickoColors.TextTertiary, fontSize = 13.sp)
            }
            Text(
                preview,
                color = if (unread) Color.White else FlickoColors.TextSecondary,
                fontSize = 14.sp,
                fontWeight = if (unread) FontWeight.SemiBold else FontWeight.Normal,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(
                DateUtils.getRelativeTimeSpanString(group.lastAtMillis, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString(),
                color = FlickoColors.TextTertiary,
                fontSize = 12.sp,
            )
            if (unread) {
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    group.unreadCount.toString(),
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(50))
                        .background(FlickoColors.Brand)
                        .padding(horizontal = 7.dp, vertical = 2.dp),
                )
            }
        }
    }
}

// ---------- Group thread ----------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GroupChatScreen(
    groupId: String,
    onBack: () -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
) {
    val inbox = LocalInbox.current
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    val messages: List<GroupMessage> = inbox.groupThreads[groupId].orEmpty()
    val title = inbox.group(groupId)?.name ?: stringResource(R.string.group_title)
    var draft by remember { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    var confirmLeave by remember { mutableStateOf(false) }
    var showMembers by remember { mutableStateOf(false) }
    var showAdd by remember { mutableStateOf(false) }
    var members by remember { mutableStateOf<List<UserProfile>>(emptyList()) }
    val listState = rememberLazyListState()

    DisposableEffect(groupId) {
        inbox.openGroupId = groupId
        onDispose { if (inbox.openGroupId == groupId) inbox.openGroupId = null }
    }
    LaunchedEffect(groupId) {
        if (inbox.group(groupId) == null) inbox.loadGroups()
        inbox.loadGroupThread(groupId)
    }
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) listState.animateScrollToItem(messages.lastIndex)
    }
    LaunchedEffect(showMembers) {
        if (showMembers) members = inbox.groupMembers(groupId)
    }

    if (confirmLeave) {
        AlertDialog(
            onDismissRequest = { confirmLeave = false },
            containerColor = FlickoColors.SurfaceRaised,
            title = { Text(stringResource(R.string.group_leaveConfirm), color = Color.White, fontSize = 16.sp) },
            confirmButton = {
                TextButton(onClick = {
                    confirmLeave = false
                    scope.launch {
                        if (inbox.leaveGroup(groupId)) {
                            store.toastRes = R.string.group_left
                            onBack()
                        } else {
                            store.toastRes = R.string.error_generic
                        }
                    }
                }) { Text(stringResource(R.string.group_leave), color = FlickoColors.Brand) }
            },
            dismissButton = {
                TextButton(onClick = { confirmLeave = false }) {
                    Text(stringResource(R.string.common_cancel), color = FlickoColors.TextSecondary)
                }
            },
        )
    }
    if (showMembers) {
        ModalBottomSheet(onDismissRequest = { showMembers = false }, containerColor = FlickoColors.Surface) {
            Column(modifier = Modifier.padding(bottom = 24.dp)) {
                Text(
                    stringResource(R.string.group_membersCount, members.size.toString()),
                    color = Color.White,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                )
                if (members.size < 31) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                showMembers = false
                                showAdd = true
                            }
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                    ) {
                        Icon(Icons.Filled.PersonAdd, contentDescription = null, tint = FlickoColors.Brand)
                        Text(
                            stringResource(R.string.group_addMembers),
                            color = FlickoColors.Brand,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(start = 12.dp),
                        )
                    }
                }
                members.forEach { user ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                    ) {
                        Avatar(user = user, size = 40.dp)
                        Column(modifier = Modifier.padding(start = 12.dp)) {
                            Text(
                                store.displayName(user) + if (user.id == store.myId) " " + stringResource(R.string.group_you) else "",
                                color = Color.White,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                            Text("@" + user.username, color = FlickoColors.TextSecondary, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
    }
    if (showAdd) {
        PeoplePicker(
            title = stringResource(R.string.group_addMembers),
            action = stringResource(R.string.group_add),
            excluded = members.map { it.id }.toSet(),
            limit = (31 - members.size).coerceAtLeast(0),
            onBack = { showAdd = false },
            onDone = { picked ->
                showAdd = false
                scope.launch {
                    store.toastRes = if (inbox.addGroupMembers(groupId, picked)) R.string.group_added else R.string.error_generic
                }
            },
        )
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background)
            .navigationBarsPadding()
            .imePadding(),
    ) {
        SimpleTopBar(
            title = title,
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
            actions = {
                Box {
                    IconButton(onClick = { menuOpen = true }) {
                        Icon(Icons.Filled.MoreVert, contentDescription = stringResource(R.string.safety_options), tint = Color.White)
                    }
                    DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.group_members)) },
                            onClick = {
                                menuOpen = false
                                showMembers = true
                            },
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.group_leave), color = FlickoColors.Brand) },
                            onClick = {
                                menuOpen = false
                                confirmLeave = true
                            },
                        )
                    }
                }
            },
        )
        LazyColumn(
            state = listState,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 10.dp),
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) {
            if (messages.isEmpty()) {
                item {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 40.dp),
                    ) {
                        GroupAvatar(72.dp)
                        Spacer(modifier = Modifier.height(10.dp))
                        Text(title, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                        Text(stringResource(R.string.group_start), color = FlickoColors.TextTertiary, fontSize = 13.sp)
                    }
                }
            }
            itemsIndexed(messages, key = { _, message -> message.id }) { index, message ->
                val isMine = message.senderId == store.myId
                val showSender = !isMine && (index == 0 || messages[index - 1].senderId != message.senderId)
                Column {
                    if (showSender) {
                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp, bottom = 2.dp)) {
                            Avatar(user = message.senderStub, size = 18.dp)
                            Text(
                                store.displayName(message.senderStub),
                                color = FlickoColors.TextSecondary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier.padding(start = 6.dp),
                            )
                        }
                    }
                    ChatBubble(
                        message.asChatMessage(),
                        isMine = isMine,
                        onOpenVideo = { video -> onOpenFeed(listOf(video), 0) },
                        allowReact = false,
                    ) { }
                }
            }
        }
        if (failed) {
            Text(
                stringResource(R.string.chat_failed),
                color = FlickoColors.Brand,
                fontSize = 12.sp,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .background(FlickoColors.Surface)
                .padding(horizontal = 12.dp, vertical = 8.dp),
        ) {
            Box(
                contentAlignment = Alignment.CenterStart,
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(20.dp))
                    .background(FlickoColors.SurfaceRaised)
                    .padding(horizontal = 14.dp, vertical = 10.dp),
            ) {
                if (draft.isEmpty()) {
                    Text(stringResource(R.string.chat_placeholder), color = FlickoColors.TextTertiary, fontSize = 15.sp)
                }
                BasicTextField(
                    value = draft,
                    onValueChange = { draft = it.take(1000) },
                    textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                    cursorBrush = SolidColor(FlickoColors.Brand),
                    maxLines = 5,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            val canSend = draft.isNotBlank()
            IconButton(
                enabled = canSend,
                onClick = {
                    val text = draft
                    draft = ""
                    failed = false
                    val me = store.me
                    scope.launch {
                        if (!inbox.sendGroup(groupId, text, me)) {
                            failed = true
                            if (draft.isEmpty()) draft = text
                        }
                    }
                },
            ) {
                Icon(
                    Icons.AutoMirrored.Filled.Send,
                    contentDescription = stringResource(R.string.comments_send),
                    tint = if (canSend) FlickoColors.Brand else FlickoColors.TextTertiary,
                )
            }
        }
    }
}

// ---------- New group / people picker ----------

@Composable
fun NewGroupScreen(onBack: () -> Unit, onCreated: (String) -> Unit) {
    val inbox = LocalInbox.current
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var creating by remember { mutableStateOf(false) }
    PeoplePicker(
        title = stringResource(R.string.group_new),
        action = stringResource(R.string.group_create),
        excluded = emptySet(),
        limit = 30,
        canSubmit = name.isNotBlank() && !creating,
        header = {
            Box(
                contentAlignment = Alignment.CenterStart,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 6.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(FlickoColors.SurfaceRaised)
                    .padding(horizontal = 12.dp, vertical = 12.dp),
            ) {
                if (name.isEmpty()) {
                    Text(stringResource(R.string.group_namePlaceholder), color = FlickoColors.TextTertiary, fontSize = 15.sp)
                }
                BasicTextField(
                    value = name,
                    onValueChange = { name = it.take(50) },
                    singleLine = true,
                    textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                    cursorBrush = SolidColor(FlickoColors.Brand),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        onBack = onBack,
        onDone = { picked ->
            creating = true
            scope.launch {
                val id = inbox.createGroup(name, picked)
                creating = false
                if (id != null) onCreated(id) else store.toastRes = R.string.group_createFailed
            }
        },
    )
}

/** เลือกหลายคน (ค้นหาได้ เริ่มจากคนที่คุยด้วยล่าสุด + คนที่ติดตาม) */
@Composable
fun PeoplePicker(
    title: String,
    action: String,
    excluded: Set<String>,
    limit: Int,
    onBack: () -> Unit,
    onDone: (List<String>) -> Unit,
    canSubmit: Boolean = true,
    header: (@Composable () -> Unit)? = null,
) {
    val store = LocalAppStore.current
    var query by remember { mutableStateOf("") }
    var candidates by remember { mutableStateOf<List<UserProfile>>(emptyList()) }
    var results by remember { mutableStateOf<List<UserProfile>>(emptyList()) }
    val selected = remember { mutableStateListOf<UserProfile>() }

    LaunchedEffect(Unit) {
        candidates = store.shareCandidates()
    }
    LaunchedEffect(query) {
        val text = query.trim()
        if (text.isEmpty()) {
            results = emptyList()
            return@LaunchedEffect
        }
        delay(300)
        results = store.search(text).users
    }
    val listed = (if (query.isBlank()) candidates + store.suggestedCreators else results)
        .distinctBy { it.id }
        .filter { it.id != store.myId && !store.isBlocked(it.id) && it.id !in excluded }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface)
            .imePadding(),
    ) {
        SimpleTopBar(
            title = title,
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
            actions = {
                TextButton(
                    enabled = selected.isNotEmpty() && canSubmit,
                    onClick = { onDone(selected.map { it.id }) },
                ) {
                    Text(
                        if (selected.isEmpty()) action else "$action (${selected.size})",
                        color = if (selected.isNotEmpty() && canSubmit) FlickoColors.Brand else FlickoColors.TextTertiary,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            },
        )
        header?.invoke()
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 6.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(FlickoColors.SurfaceRaised)
                .padding(horizontal = 12.dp, vertical = 10.dp),
        ) {
            Icon(Icons.Filled.Search, contentDescription = null, tint = FlickoColors.TextTertiary)
            Box(modifier = Modifier.padding(start = 8.dp)) {
                if (query.isEmpty()) {
                    Text(stringResource(R.string.inbox_searchPeople), color = FlickoColors.TextTertiary, fontSize = 15.sp)
                }
                BasicTextField(
                    value = query,
                    onValueChange = { query = it },
                    singleLine = true,
                    textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                    cursorBrush = SolidColor(FlickoColors.Brand),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        if (selected.isNotEmpty()) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 14.dp, vertical = 4.dp),
            ) {
                selected.forEach { user ->
                    Text(
                        store.displayName(user) + "  ✕",
                        color = Color.White,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(FlickoColors.Brand.copy(alpha = 0.35f))
                            .clickable { selected.remove(user) }
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
            }
        }
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            items(listed, key = { it.id }) { user ->
                val isOn = selected.any { it.id == user.id }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            if (isOn) {
                                selected.removeAll { it.id == user.id }
                            } else if (selected.size < limit) {
                                selected.add(user)
                                store.rememberUser(user)
                            } else {
                                store.toastRes = R.string.group_limit
                            }
                        }
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                ) {
                    Avatar(user = user, size = 40.dp)
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .padding(start = 12.dp),
                    ) {
                        Text(store.displayName(user), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        Text("@" + user.username, color = FlickoColors.TextSecondary, fontSize = 13.sp)
                    }
                    Icon(
                        if (isOn) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                        contentDescription = null,
                        tint = if (isOn) FlickoColors.Brand else FlickoColors.TextTertiary,
                    )
                }
                HorizontalDivider(color = FlickoColors.Divider)
            }
        }
    }
}
