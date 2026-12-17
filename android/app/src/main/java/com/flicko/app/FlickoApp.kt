package com.flicko.app

import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.filled.Email
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.CircleShape
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Inbox
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Inbox
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.delay
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import com.flicko.app.create.CreateScreen
import com.flicko.app.auth.CheckEmailScreen
import com.flicko.app.auth.OnboardingScreen
import com.flicko.app.auth.ServerSetupScreen
import com.flicko.app.auth.SignInScreen
import com.flicko.app.auth.SplashScreen
import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.ui.platform.LocalContext
import com.flicko.app.data.BackgroundCheck
import com.flicko.app.data.AppStore
import com.flicko.app.profile.StatsScreen
import com.flicko.app.profile.FollowListScreen
import com.flicko.app.create.SoundChoice
import com.flicko.app.safety.ModerationScreen
import com.flicko.app.discover.FeedLink
import com.flicko.app.discover.LocalFeedNav
import com.flicko.app.discover.SoundScreen
import com.flicko.app.discover.TagScreen
import com.flicko.app.data.InboxStore
import com.flicko.app.data.LocalInbox
import com.flicko.app.inbox.ChatScreen
import com.flicko.app.inbox.NewMessageScreen
import com.flicko.app.data.AuthPhase
import com.flicko.app.data.AuthService
import com.flicko.app.data.LocalAuth
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.Video
import com.flicko.app.discover.DiscoverScreen
import com.flicko.app.feed.FeedPager
import com.flicko.app.feed.HomeScreen
import com.flicko.app.inbox.InboxScreen
import com.flicko.app.profile.EditProfileScreen
import com.flicko.app.profile.ProfileScreen
import com.flicko.app.profile.SettingsScreen
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.blockTouchesBelow

enum class AppTab { Home, Discover, Inbox, Profile }

/** หน้าที่เปิดซ้อนเต็มจอ (ย้อนกลับด้วยปุ่ม back) */
sealed interface Route {
    data class UserProfile(val userId: String) : Route
    data class Feed(val videos: List<Video>, val startIndex: Int) : Route
    data object EditProfile : Route
    data object Settings : Route
    data object Create : Route
    data class Chat(val otherId: String) : Route
    data object NewMessage : Route
    data object Moderation : Route
    data object Stats : Route
    data class FollowList(val userId: String, val kind: String) : Route
    data class Remix(val choice: com.flicko.app.create.RemixChoice) : Route
    data class CreateWithSound(val sound: SoundChoice) : Route
    data class Tag(val tag: String) : Route
    data class Sound(val link: FeedLink.Sound) : Route
    data object Drafts : Route
    data class DraftEditor(val draftId: String) : Route
    data class Group(val groupId: String) : Route
    data object NewGroup : Route
}

@Composable
fun FlickoApp(store: AppStore, inbox: InboxStore) {
    var tab by rememberSaveable { mutableStateOf(AppTab.Home) }
    val stack = remember { mutableStateListOf<Route>() }
    val tabStates = rememberSaveableStateHolder()

    val lifecycleState by LocalLifecycleOwner.current.lifecycle.currentStateAsState()
    val isResumed = lifecycleState.isAtLeast(Lifecycle.State.RESUMED)

    val push: (Route) -> Unit = { stack.add(it) }
    val pop: () -> Unit = { if (stack.isNotEmpty()) stack.removeAt(stack.lastIndex) }
    val openFeed: (List<Video>, Int) -> Unit = { videos, index -> push(Route.Feed(videos, index)) }

    BackHandler(enabled = stack.isNotEmpty()) { pop() }

    // แตะแจ้งเตือน → ไปแท็บ Inbox
    LaunchedEffect(inbox.openRequest) {
        if (inbox.openRequest > 0) {
            stack.clear()
            tab = AppTab.Inbox
        }
    }

    // ขอสิทธิ์แจ้งเตือน (Android 13+) ครั้งเดียวหลังล็อกอิน
    val context = LocalContext.current
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    LaunchedEffect(Unit) {
        if (BackgroundCheck.isEnabled(context) && BackgroundCheck.needsPermission(context)) {
            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    val feedNav: (FeedLink) -> Unit = { link ->
        when (link) {
            is FeedLink.Tag -> push(Route.Tag(link.tag))
            is FeedLink.Sound -> push(Route.Sound(link))
            is FeedLink.Remix -> push(Route.Remix(link.choice))
        }
    }

    CompositionLocalProvider(LocalAppStore provides store, LocalInbox provides inbox, LocalFeedNav provides feedNav) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(FlickoColors.Background),
        ) {
            Column(modifier = Modifier.fillMaxSize()) {
                Box(modifier = Modifier.weight(1f)) {
                    tabStates.SaveableStateProvider(tab.name) {
                        when (tab) {
                            AppTab.Home -> HomeScreen(
                                isActive = isResumed && stack.isEmpty(),
                                onOpenProfile = { push(Route.UserProfile(it)) },
                                onSearch = { tab = AppTab.Discover },
                            )
                            AppTab.Discover -> DiscoverScreen(
                                onOpenProfile = { push(Route.UserProfile(it)) },
                                onOpenFeed = openFeed,
                            )
                            AppTab.Inbox -> InboxScreen(
                                onOpenChat = { push(Route.Chat(it)) },
                                onOpenProfile = { push(Route.UserProfile(it)) },
                                onOpenFeed = openFeed,
                                onNewMessage = { push(Route.NewMessage) },
                                onOpenGroup = { push(Route.Group(it)) },
                                onNewGroup = { push(Route.NewGroup) },
                            )
                            AppTab.Profile -> ProfileScreen(
                                userId = store.myId,
                                onBack = null,
                                onOpenFeed = openFeed,
                                onEditProfile = { push(Route.EditProfile) },
                                onSettings = { push(Route.Settings) },
                                onStats = { push(Route.Stats) },
                                onOpenFollows = { kind -> push(Route.FollowList(store.myId, kind)) },
                                onOpenDrafts = { push(Route.Drafts) },
                            )
                        }
                    }
                }
                BottomBar(
                    selected = tab,
                    inboxBadge = inbox.badgeCount,
                    onSelect = { tab = it },
                    onCreate = { push(Route.Create) },
                )
            }
            // ปุ่มสร้างคลิปวงกลมนูนขึ้นมาจากกลางแถบล่าง (วางทับนอกแถบ จะได้แตะได้ทั้งปุ่ม)
            RaisedCreateButton(
                onClick = { push(Route.Create) },
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(bottom = 18.dp),
            )

            // หน้าซ้อน: แสดงเฉพาะหน้าบนสุด และกันไม่ให้แตะทะลุลงไป
            stack.lastOrNull()?.let { route ->
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(FlickoColors.Background)
                        .blockTouchesBelow(),
                ) {
                    RouteScreen(
                        route = route,
                        isResumed = isResumed,
                        onBack = pop,
                        push = push,
                        openFeed = openFeed,
                    )
                }
            }
        }
    }
}

/** ประตูหน้าแรก: เลือกหน้าตามสถานะการล็อกอิน */
@Composable
fun FlickoRoot(auth: AuthService, store: AppStore, inbox: InboxStore) {
    LaunchedEffect(Unit) { auth.bootstrap() }
    CompositionLocalProvider(LocalAuth provides auth, LocalAppStore provides store) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(FlickoColors.Background),
        ) {
            val signedIn = auth.phase == AuthPhase.SignedIn
            LaunchedEffect(signedIn) {
                if (!signedIn) inbox.stop()
            }
            when (val phase = auth.phase) {
                AuthPhase.Loading -> SplashScreen()
                AuthPhase.NeedsServer -> ServerSetupScreen()
                AuthPhase.SignedOut -> SignInScreen()
                is AuthPhase.AwaitingEmailConfirmation -> CheckEmailScreen(phase.email)
                AuthPhase.NeedsOnboarding -> OnboardingScreen()
                AuthPhase.SignedIn -> {
                    val me = auth.me
                    LaunchedEffect(me?.id) {
                        if (me != null) {
                            store.start(auth.api, me)
                            inbox.start(auth.api, me.id)
                        }
                    }
                    if (store.myId.isNotEmpty()) {
                        FlickoApp(store, inbox)
                    } else {
                        SplashScreen()
                    }
                }
            }
            Toast(modifier = Modifier.align(Alignment.TopCenter))
        }
    }
}

/** แถบข้อความแจ้งเตือนสั้นๆ ด้านบน */
@Composable
private fun Toast(modifier: Modifier = Modifier) {
    val store = LocalAppStore.current
    val res = store.toastRes ?: return
    LaunchedEffect(res) {
        delay(2_500)
        store.toastRes = null
    }
    Text(
        text = stringResource(res),
        color = Color.White,
        fontSize = 14.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = modifier
            .statusBarsPadding()
            .padding(top = 8.dp)
            .clip(RoundedCornerShape(50))
            .background(FlickoColors.SurfaceRaised)
            .clickable { store.toastRes = null }
            .padding(horizontal = 16.dp, vertical = 10.dp),
    )
}

@Composable
private fun RouteScreen(
    route: Route,
    isResumed: Boolean,
    onBack: () -> Unit,
    push: (Route) -> Unit,
    openFeed: (List<Video>, Int) -> Unit,
) {
    when (route) {
        is Route.UserProfile -> ProfileScreen(
            userId = route.userId,
            onBack = onBack,
            onOpenFeed = openFeed,
            onEditProfile = { push(Route.EditProfile) },
            onSettings = { push(Route.Settings) },
            onMessage = { push(Route.Chat(route.userId)) },
            onOpenFollows = { kind -> push(Route.FollowList(route.userId, kind)) },
        )
        is Route.FollowList -> FollowListScreen(
            userId = route.userId,
            initialKind = route.kind,
            onBack = onBack,
            onOpenProfile = { push(Route.UserProfile(it)) },
        )
        is Route.Tag -> TagScreen(tag = route.tag, onBack = onBack, onOpenFeed = openFeed)
        is Route.Sound -> SoundScreen(
            link = route.link,
            onBack = onBack,
            onOpenFeed = openFeed,
            onUseSound = { push(Route.CreateWithSound(it)) },
        )
        is Route.CreateWithSound -> CreateScreen(onClose = onBack, sound = route.sound)
        is Route.Chat -> ChatScreen(
            otherId = route.otherId,
            onBack = onBack,
            onOpenProfile = { push(Route.UserProfile(it)) },
            onOpenFeed = openFeed,
        )
        Route.NewMessage -> NewMessageScreen(
            onBack = onBack,
            onPick = { otherId ->
                onBack()
                push(Route.Chat(otherId))
            },
        )
        is Route.Feed -> FeedRouteScreen(route = route, isResumed = isResumed, onBack = onBack)
        Route.EditProfile -> EditProfileScreen(onClose = onBack)
        Route.Settings -> SettingsScreen(onClose = onBack, onModeration = { push(Route.Moderation) })
        Route.Moderation -> ModerationScreen(onBack = onBack)
        Route.Stats -> StatsScreen(onBack = onBack)
        is Route.Remix -> CreateScreen(onClose = onBack, remix = route.choice)
        Route.Create -> CreateScreen(onClose = onBack)
        Route.Drafts -> com.flicko.app.create.DraftsScreen(
            onBack = onBack,
            onOpen = { push(Route.DraftEditor(it)) },
        )
        is Route.DraftEditor -> com.flicko.app.create.DraftEditorScreen(draftId = route.draftId, onClose = onBack)
        is Route.Group -> com.flicko.app.inbox.GroupChatScreen(
            groupId = route.groupId,
            onBack = onBack,
            onOpenFeed = openFeed,
        )
        Route.NewGroup -> com.flicko.app.inbox.NewGroupScreen(
            onBack = onBack,
            onCreated = { groupId ->
                onBack()
                push(Route.Group(groupId))
            },
        )
    }
}

/** ฟีดเต็มจอที่เปิดจากตารางคลิป (โปรไฟล์ / ค้นหา) */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun FeedRouteScreen(route: Route.Feed, isResumed: Boolean, onBack: () -> Unit) {
    val pagerState = rememberPagerState(initialPage = route.startIndex, pageCount = { route.videos.size })
    val bottomInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Box(modifier = Modifier.fillMaxSize()) {
        FeedPager(
            videos = route.videos,
            pagerState = pagerState,
            isActive = isResumed,
            bottomInset = bottomInset,
            onOpenProfile = { onBack() },
        )
        IconButton(
            onClick = onBack,
            modifier = Modifier
                .statusBarsPadding()
                .padding(4.dp),
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = stringResource(R.string.common_back),
                tint = Color.White,
            )
        }
    }
}

@Composable
private fun BottomBar(
    selected: AppTab,
    onSelect: (AppTab) -> Unit,
    onCreate: () -> Unit,
    inboxBadge: Int = 0,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(FlickoColors.Surface)
            .navigationBarsPadding(),
    ) {
        HorizontalDivider(color = FlickoColors.Divider, thickness = 0.5.dp)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .height(56.dp),
        ) {
            TabItem(AppTab.Home, selected, Icons.Filled.Home, Icons.Outlined.Home, stringResource(R.string.tab_home), onSelect, Modifier.weight(1f))
            TabItem(AppTab.Discover, selected, Icons.Filled.Search, Icons.Outlined.Search, stringResource(R.string.tab_discover), onSelect, Modifier.weight(1f))
            // ช่องว่างตรงกลาง: ปุ่มสร้างคลิปวางทับจากด้านนอก (RaisedCreateButton)
            Spacer(modifier = Modifier.weight(1f))
            TabItem(AppTab.Inbox, selected, Icons.Filled.Email, Icons.Outlined.Email, stringResource(R.string.tab_inbox), onSelect, Modifier.weight(1f), badge = inboxBadge)
            TabItem(AppTab.Profile, selected, Icons.Filled.Person, Icons.Outlined.Person, stringResource(R.string.tab_profile), onSelect, Modifier.weight(1f))
        }
    }
}

@Composable
private fun TabItem(
    tab: AppTab,
    selected: AppTab,
    selectedIcon: ImageVector,
    icon: ImageVector,
    title: String,
    onSelect: (AppTab) -> Unit,
    modifier: Modifier = Modifier,
    badge: Int = 0,
) {
    val isSelected = tab == selected
    val color = if (isSelected) Color.White else Color.White.copy(alpha = 0.5f)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.clickable(
            interactionSource = remember { MutableInteractionSource() },
            indication = null,
        ) { onSelect(tab) },
    ) {
        Box {
            Icon(
                imageVector = if (isSelected) selectedIcon else icon,
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(25.dp),
            )
            if (badge > 0) {
                Text(
                    text = if (badge > 99) "99+" else badge.toString(),
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .offset(x = 10.dp, y = (-4).dp)
                        .clip(RoundedCornerShape(50))
                        .background(FlickoColors.Brand)
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                )
            }
        }
        // แบบเดียวกับดีไซน์: ไอคอนอย่างเดียว + ขีดสีแบรนด์ใต้แท็บที่เลือก
        Box(
            modifier = Modifier
                .padding(top = 5.dp)
                .size(width = 16.dp, height = 3.dp)
                .clip(RoundedCornerShape(50))
                .background(if (isSelected) FlickoColors.Brand else Color.Transparent)
                .semantics { contentDescription = title },
        )
    }
}

/** ปุ่ม + สร้างคลิป: วงกลมขอบไล่สี ม่วงอมฟ้า → ฟ้า นูนออกจากแถบล่าง */
@Composable
private fun RaisedCreateButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(76.dp)
            .clip(CircleShape)
            .background(FlickoColors.Surface)
            .border(0.5.dp, FlickoColors.Divider, CircleShape),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(62.dp)
                .clip(CircleShape)
                .background(FlickoColors.BrandGradient)
                .clickable(onClick = onClick),
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(50.dp)
                    .clip(CircleShape)
                    .background(FlickoColors.Surface),
            ) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(26.dp)
                        .clip(CircleShape)
                        .background(Color.White),
                ) {
                    Icon(
                        imageVector = Icons.Filled.Add,
                        contentDescription = stringResource(R.string.create_title),
                        tint = FlickoColors.Surface,
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
        }
    }
}
