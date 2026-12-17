package com.flicko.app.inbox

import com.flicko.app.data.EmojiSticker
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.border
import androidx.compose.material3.DropdownMenu
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import android.text.format.DateUtils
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.GroupAdd
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.AppNotification
import com.flicko.app.data.ChatMessage
import com.flicko.app.data.Conversation
import com.flicko.app.data.GroupConversation
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.LocalInbox
import com.flicko.app.data.UserProfile
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar
import com.flicko.app.ui.ThumbnailImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private fun relativeTime(millis: Long): String =
    DateUtils.getRelativeTimeSpanString(millis, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString()

/** กล่องข้อความ: กิจกรรม (ไลก์ คอมเมนต์ ผู้ติดตามใหม่) + ข้อความส่วนตัว */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InboxScreen(
    onOpenChat: (String) -> Unit,
    onOpenProfile: (String) -> Unit,
    onOpenFeed: (List<Video>, Int) -> Unit,
    onNewMessage: () -> Unit,
    onOpenGroup: (String) -> Unit = {},
    onNewGroup: () -> Unit = {},
) {
    val inbox = LocalInbox.current
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    var showMessages by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(showMessages) {
        if (showMessages) {
            inbox.loadConversations()
            inbox.loadGroups()
        } else {
            inbox.loadNotifications()
            inbox.markNotificationsRead()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        SimpleTopBar(
            title = stringResource(R.string.tab_inbox),
            onBack = null,
            backDescription = "",
            actions = {
                if (showMessages) {
                    IconButton(onClick = onNewGroup) {
                        Icon(Icons.Filled.GroupAdd, contentDescription = stringResource(R.string.group_new), tint = Color.White)
                    }
                    IconButton(onClick = onNewMessage) {
                        Icon(Icons.Filled.Edit, contentDescription = stringResource(R.string.inbox_newMessage), tint = Color.White)
                    }
                }
            },
        )
        SingleChoiceSegmentedButtonRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            SegmentedButton(
                selected = !showMessages,
                onClick = { showMessages = false },
                shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
            ) { Text(countLabel(stringResource(R.string.inbox_activity), inbox.unreadNotifications)) }
            SegmentedButton(
                selected = showMessages,
                onClick = { showMessages = true },
                shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
            ) { Text(countLabel(stringResource(R.string.inbox_messages), inbox.unreadMessages)) }
        }

        if (!showMessages) {
            when {
                inbox.isLoadingNotifications -> Loading()
                inbox.notifications.isEmpty() -> Empty(R.string.inbox_activityEmpty_title, R.string.inbox_activityEmpty_body)
                else -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(inbox.notifications, key = { it.id }) { item ->
                        NotificationRow(
                            item = item,
                            onOpenProfile = { onOpenProfile(item.actorId) },
                            onOpenVideo = {
                                item.videoId?.let { videoId ->
                                    scope.launch {
                                        val video = store.fetchVideo(videoId)
                                        if (video != null) onOpenFeed(listOf(video), 0) else store.toastRes = R.string.inbox_videoGone
                                    }
                                }
                            },
                        )
                        HorizontalDivider(color = FlickoColors.Divider)
                    }
                }
            }
        } else {
            when {
                inbox.isLoadingConversations -> Loading()
                inbox.conversations.isEmpty() && inbox.groups.isEmpty() -> Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                    Box(modifier = Modifier.height(240.dp)) {
                        Empty(R.string.inbox_messagesEmpty_title, R.string.inbox_messagesEmpty_body)
                    }
                    Text(
                        stringResource(R.string.inbox_newMessage),
                        color = Color.White,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(FlickoColors.Brand)
                            .clickable(onClick = onNewMessage)
                            .padding(horizontal = 22.dp, vertical = 11.dp),
                    )
                }
                else -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                    // แชตส่วนตัว + แชตกลุ่ม เรียงตามข้อความล่าสุด
                    val merged: List<Pair<Long, Any>> = (
                        inbox.conversations.map { it.lastAtMillis to (it as Any) } +
                            inbox.groups.map { it.lastAtMillis to (it as Any) }
                        ).sortedByDescending { it.first }
                    items(merged, key = { (_, item) ->
                        when (item) {
                            is Conversation -> "dm-" + item.otherId
                            is GroupConversation -> "group-" + item.groupId
                            else -> item.hashCode().toString()
                        }
                    }) { (_, item) ->
                        when (item) {
                            is Conversation -> ConversationRow(item, store.myId) { onOpenChat(item.otherId) }
                            is GroupConversation -> GroupConversationRow(item, store.myId) { onOpenGroup(item.groupId) }
                        }
                        HorizontalDivider(color = FlickoColors.Divider)
                    }
                }
            }
        }
    }
}

private fun countLabel(title: String, count: Int) = if (count > 0) "$title ($count)" else title

@Composable
private fun Loading() {
    Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
        CircularProgressIndicator(color = FlickoColors.Brand)
    }
}

@Composable
private fun Empty(titleRes: Int, bodyRes: Int) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
    ) {
        Icon(Icons.Filled.Notifications, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(44.dp))
        Spacer(modifier = Modifier.height(12.dp))
        Text(stringResource(titleRes), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        Spacer(modifier = Modifier.height(6.dp))
        Text(stringResource(bodyRes), color = FlickoColors.TextSecondary, fontSize = 14.sp, textAlign = TextAlign.Center)
    }
}

@Composable
private fun NotificationRow(item: AppNotification, onOpenProfile: () -> Unit, onOpenVideo: () -> Unit) {
    val store = LocalAppStore.current
    val action = when (item.type) {
        "like" -> stringResource(R.string.inbox_liked)
        "comment" -> stringResource(R.string.inbox_commented, item.commentText ?: "")
        "reply" -> stringResource(R.string.inbox_replied, item.commentText ?: "")
        "follow" -> stringResource(R.string.inbox_followed)
        else -> ""
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .background(if (item.isRead) Color.Black else FlickoColors.SurfaceRaised.copy(alpha = 0.5f))
            .clickable { if (item.videoId != null) onOpenVideo() else onOpenProfile() }
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        Avatar(user = item.actorStub, size = 44.dp, modifier = Modifier.clickable(onClick = onOpenProfile))
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp),
        ) {
            Text(
                text = buildAnnotatedString {
                    withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(item.actorUsername) }
                    append(" ")
                    append(action)
                },
                color = Color.White,
                fontSize = 14.sp,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
            Text(relativeTime(item.createdAtMillis), color = FlickoColors.TextTertiary, fontSize = 12.sp)
        }
        if (item.type == "follow") {
            val following = store.isFollowing(item.actorId) || (store.user(item.actorId) == null && item.followingActor)
            if (!following) {
                Text(
                    stringResource(R.string.inbox_followBack),
                    color = Color.White,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(FlickoColors.Brand)
                        .clickable {
                            store.rememberUser(item.actorStub)
                            store.toggleFollow(item.actorId)
                        }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                )
            }
        } else if (item.videoThumbnailUrl != null) {
            ThumbnailImage(
                source = item.videoThumbnailUrl,
                modifier = Modifier
                    .size(width = 42.dp, height = 56.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .clickable(onClick = onOpenVideo),
            )
        }
    }
}

@Composable
private fun ConversationRow(conversation: Conversation, myId: String, onClick: () -> Unit) {
    val store = LocalAppStore.current
    val unread = conversation.unreadCount > 0
    val preview = if (conversation.lastSenderId == myId) {
        stringResource(R.string.inbox_youSaid, conversation.lastBody)
    } else {
        conversation.lastBody
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        Avatar(user = conversation.otherStub, size = 50.dp)
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 12.dp),
        ) {
            Text(
                store.displayName(conversation.otherStub),
                color = Color.White,
                fontSize = 15.sp,
                fontWeight = if (unread) FontWeight.Bold else FontWeight.SemiBold,
            )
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
            Text(relativeTime(conversation.lastAtMillis), color = FlickoColors.TextTertiary, fontSize = 12.sp)
            if (unread) {
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    conversation.unreadCount.toString(),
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

// ---------- Chat ----------

@Composable
fun ChatScreen(
    otherId: String,
    onBack: () -> Unit,
    onOpenProfile: (String) -> Unit,
    onOpenFeed: (List<com.flicko.app.data.Video>, Int) -> Unit = { _, _ -> },
) {
    val inbox = LocalInbox.current
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    val other: UserProfile? = store.user(otherId) ?: inbox.conversation(otherId)?.otherStub
    val messages: List<ChatMessage> = inbox.threads[otherId].orEmpty()
    var draft by remember { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    val listState = rememberLazyListState()

    DisposableEffect(otherId) {
        inbox.openThreadId = otherId
        onDispose { if (inbox.openThreadId == otherId) inbox.openThreadId = null }
    }
    LaunchedEffect(otherId) {
        inbox.conversation(otherId)?.otherStub?.let { store.rememberUser(it) }
        inbox.loadThread(otherId)
    }
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) listState.animateScrollToItem(messages.lastIndex)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background)
            .navigationBarsPadding()
            .imePadding(),
    ) {
        SimpleTopBar(
            title = other?.let { store.displayName(it) } ?: "",
            onBack = onBack,
            backDescription = stringResource(R.string.common_back),
            actions = {
                IconButton(onClick = { onOpenProfile(otherId) }) {
                    Avatar(user = other, size = 28.dp)
                }
            },
        )
        LazyColumn(
            state = listState,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 10.dp),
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
                        Avatar(user = other, size = 72.dp)
                        Spacer(modifier = Modifier.height(10.dp))
                        Text(other?.let { store.displayName(it) } ?: "", color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                        Text("@" + (other?.username ?: ""), color = FlickoColors.TextSecondary, fontSize = 14.sp)
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(stringResource(R.string.chat_start), color = FlickoColors.TextTertiary, fontSize = 13.sp)
                    }
                }
            }
            items(messages, key = { it.id }) { message ->
                ChatBubble(
                    message,
                    isMine = message.senderId == store.myId,
                    onOpenVideo = { video -> onOpenFeed(listOf(video), 0) },
                ) { reaction ->
                    scope.launch { inbox.react(message, otherId, reaction) }
                }
            }
        }
        if (store.isBlocked(otherId)) {
            Text(
                stringResource(R.string.chat_blocked),
                color = FlickoColors.TextSecondary,
                fontSize = 13.sp,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(14.dp),
                textAlign = TextAlign.Center,
            )
        } else {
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
                        scope.launch {
                            if (!inbox.send(otherId, text)) {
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
}

@Composable
internal fun ChatBubble(
    message: ChatMessage,
    isMine: Boolean,
    onOpenVideo: (com.flicko.app.data.Video) -> Unit,
    allowReact: Boolean = true,
    onReact: (String?) -> Unit,
) {
    val sticker = EmojiSticker.isSticker(message.body)
    var showPicker by remember { mutableStateOf(false) }
    val canReact = allowReact && !isMine && !message.isPending
    Column(
        horizontalAlignment = if (isMine) Alignment.End else Alignment.Start,
        modifier = Modifier.fillMaxWidth(),
    ) {
        message.videoId?.let { videoId ->
            com.flicko.app.feed.SharedVideoCard(videoId = videoId, onOpen = onOpenVideo)
        }
        // แชร์คลิปแบบไม่มีข้อความ (🎬) แสดงแค่การ์ดคลิป
        if (message.videoId == null || message.body != "🎬") Box {
            Text(
                message.body,
                color = Color.White,
                fontSize = if (sticker) 44.sp else 15.sp,
                modifier = Modifier
                    .widthIn(max = 280.dp)
                    .alpha(if (message.isPending) 0.6f else 1f)
                    .clip(RoundedCornerShape(18.dp))
                    .background(
                        when {
                            sticker -> SolidColor(Color.Transparent)
                            isMine -> FlickoColors.BrandGradient
                            else -> SolidColor(FlickoColors.SurfaceRaised)
                        },
                    )
                    .pointerInput(canReact, message.reaction) {
                        if (canReact) {
                            detectTapGestures(
                                // แตะสองครั้ง = หัวใจ (แตะซ้ำ = เอาออก) / กดค้าง = เลือกอีโมจิ
                                onDoubleTap = { onReact(if (message.reaction == "❤️") null else "❤️") },
                                onLongPress = { showPicker = true },
                            )
                        }
                    }
                    .padding(horizontal = if (sticker) 4.dp else 13.dp, vertical = if (sticker) 2.dp else 9.dp),
            )
            DropdownMenu(expanded = showPicker, onDismissRequest = { showPicker = false }) {
                Row(modifier = Modifier.padding(horizontal = 8.dp)) {
                    EmojiSticker.reactions.forEach { emoji ->
                        Text(
                            emoji,
                            fontSize = 26.sp,
                            modifier = Modifier
                                .clickable {
                                    showPicker = false
                                    onReact(emoji)
                                }
                                .padding(6.dp),
                        )
                    }
                    if (message.reaction != null) {
                        Text(
                            "✕",
                            color = FlickoColors.TextSecondary,
                            fontSize = 20.sp,
                            modifier = Modifier
                                .clickable {
                                    showPicker = false
                                    onReact(null)
                                }
                                .padding(8.dp),
                        )
                    }
                }
            }
        }
        message.reaction?.let { reaction ->
            Text(
                reaction,
                fontSize = 14.sp,
                modifier = Modifier
                    .offset(y = (-6).dp)
                    .padding(horizontal = 8.dp)
                    .clip(RoundedCornerShape(50))
                    .background(FlickoColors.Surface)
                    .border(1.dp, FlickoColors.Divider, RoundedCornerShape(50))
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
    }
}

// ---------- New message ----------

@Composable
fun NewMessageScreen(onBack: () -> Unit, onPick: (String) -> Unit) {
    val store = LocalAppStore.current
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<UserProfile>>(emptyList()) }

    LaunchedEffect(query) {
        val text = query.trim()
        if (text.isEmpty()) {
            results = emptyList()
            return@LaunchedEffect
        }
        delay(300)
        results = store.search(text).users
    }

    val listed = (if (query.isBlank()) store.suggestedCreators else results)
        .filter { it.id != store.myId && !store.isBlocked(it.id) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface)
            .imePadding(),
    ) {
        SimpleTopBar(title = stringResource(R.string.inbox_newMessage), onBack = onBack, backDescription = stringResource(R.string.common_back))
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 8.dp)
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
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            items(listed, key = { it.id }) { user ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            store.rememberUser(user)
                            onPick(user.id)
                        }
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                ) {
                    Avatar(user = user, size = 40.dp)
                    Column(modifier = Modifier.padding(start = 12.dp)) {
                        Text(user.shownName, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        Text("@" + user.username, color = FlickoColors.TextSecondary, fontSize = 13.sp)
                    }
                }
            }
        }
    }
}
