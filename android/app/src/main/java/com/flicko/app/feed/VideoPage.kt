package com.flicko.app.feed

import androidx.compose.material.icons.automirrored.outlined.Reply
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.withLink
import com.flicko.app.data.AppStore
import com.flicko.app.discover.FeedLink
import com.flicko.app.create.RemixChoice
import com.flicko.app.discover.LocalFeedNav
import android.content.Intent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.exoplayer.ExoPlayer
import com.flicko.app.R
import com.flicko.app.comments.CommentsSheet
import com.flicko.app.safety.VideoOptionsSheet
import com.flicko.app.ui.ThumbnailImage
import androidx.compose.material.icons.filled.MoreHoriz
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.Video
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.CountFormatter
import com.flicko.app.ui.FlickoColors
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.random.Random

private val TextShadow = Shadow(color = Color.Black.copy(alpha = 0.45f), offset = Offset(0f, 2f), blurRadius = 4f)

private data class HeartBurst(val id: Long, val position: Offset, val angle: Float)

/**
 * หนึ่งคลิปในฟีด: วิดีโอ + แตะหยุด + แตะสองครั้งกดหัวใจ + ปุ่มด้านขวา + ข้อมูลด้านล่าง
 * จอกว้าง (แท็บเล็ต / แนวนอน) แสดงเป็นคอลัมน์แนวตั้งตรงกลาง ไม่ครอปจนเหลือแต่กลางภาพ
 */
@Composable
fun VideoPage(
    video: Video,
    player: ExoPlayer?,
    isPaused: Boolean,
    isPlaying: Boolean,
    bottomInset: Dp,
    onTogglePause: () -> Unit,
    onOpenProfile: ((String) -> Unit)?,
) {
    BoxWithConstraints(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black),
    ) {
        val columnWidth = minOf(maxWidth, maxHeight * 9f / 16f + 96.dp)
        Box(
            modifier = Modifier
                .width(columnWidth)
                .fillMaxHeight()
                .clipToBounds(),
        ) {
            VideoPageContent(video, player, isPaused, isPlaying, bottomInset, onTogglePause, onOpenProfile)
        }
    }
}

@Composable
private fun VideoPageContent(
    video: Video,
    player: ExoPlayer?,
    isPaused: Boolean,
    isPlaying: Boolean,
    bottomInset: Dp,
    onTogglePause: () -> Unit,
    onOpenProfile: ((String) -> Unit)?,
) {
    val store = LocalAppStore.current
    val haptic = LocalHapticFeedback.current
    val bursts = remember { mutableStateListOf<HeartBurst>() }
    var showComments by remember { mutableStateOf(false) }
    var showOptions by remember { mutableStateOf(false) }
    val currentToggle by rememberUpdatedState(onTogglePause)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black),
    ) {
        ThumbnailImage(source = video.thumbnail, modifier = Modifier.fillMaxSize())
        if (player != null) {
            PlayerSurface(player = player, modifier = Modifier.fillMaxSize())
        }

        // ชั้นรับการแตะ: แตะ = หยุด/เล่น, แตะสองครั้ง = หัวใจ
        Box(
            modifier = Modifier
                .fillMaxSize()
                .pointerInput(video.id) {
                    detectTapGestures(
                        onTap = { currentToggle() },
                        onDoubleTap = { offset ->
                            bursts.add(HeartBurst(System.nanoTime(), offset, Random.nextFloat() * 36f - 18f))
                            if (!store.isLiked(video.id)) store.setLiked(video.id, true)
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        },
                    )
                },
        )

        ShadeOverlay()

        androidx.compose.animation.AnimatedVisibility(
            visible = isPaused,
            enter = scaleIn(initialScale = 1.3f) + fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.align(Alignment.Center),
        ) {
            Icon(
                imageVector = Icons.Filled.PlayArrow,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.75f),
                modifier = Modifier.size(84.dp),
            )
        }

        bursts.forEach { burst ->
            androidx.compose.runtime.key(burst.id) {
                HeartBurstView(burst = burst, onFinished = { bursts.remove(burst) })
            }
        }

        Row(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(start = 14.dp, end = 8.dp, bottom = 14.dp + bottomInset),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            VideoInfo(
                video = video,
                onOpenProfile = onOpenProfile,
                modifier = Modifier.weight(1f),
            )
            ActionColumn(
                video = video,
                isPlaying = isPlaying,
                onComment = { showComments = true },
                onMore = { showOptions = true },
                onOpenProfile = onOpenProfile,
            )
        }
    }

    if (showComments) {
        CommentsSheet(videoId = video.id, onDismiss = { showComments = false })
    }
    if (showOptions) {
        val remixNav = LocalFeedNav.current
        VideoOptionsSheet(
            video = video,
            onDismiss = { showOptions = false },
            onRemix = { kind ->
                showOptions = false
                remixNav(
                    FeedLink.Remix(
                        RemixChoice(
                            kind = kind,
                            sourceUrl = video.videoUrl,
                            username = store.user(video.authorId)?.username ?: video.authorUsername,
                            soundTitle = video.soundTitle,
                            soundArtist = video.soundArtist,
                            soundHue = video.soundHue,
                            soundId = video.soundKey,
                        ),
                    ),
                )
            },
        )
    }
}

@Composable
private fun ShadeOverlay() {
    Column(modifier = Modifier.fillMaxSize()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(140.dp)
                .background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.35f), Color.Transparent))),
        )
        Spacer(modifier = Modifier.weight(1f))
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(300.dp)
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.55f)))),
        )
    }
}

@Composable
private fun HeartBurstView(burst: HeartBurst, onFinished: () -> Unit) {
    val scale = remember { Animatable(0.3f) }
    val alpha = remember { Animatable(1f) }
    val lift = remember { Animatable(0f) }
    LaunchedEffect(burst.id) {
        scale.animateTo(1f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMedium))
        delay(250)
        coroutineScope {
            launch { scale.animateTo(1.7f, tween(400)) }
            launch { alpha.animateTo(0f, tween(400)) }
            launch { lift.animateTo(-90f, tween(400)) }
        }
        onFinished()
    }
    Icon(
        imageVector = Icons.Filled.Favorite,
        contentDescription = null,
        tint = FlickoColors.Brand,
        modifier = Modifier
            .size(96.dp)
            .graphicsLayer {
                val half = 48.dp.toPx()
                translationX = burst.position.x - half
                translationY = burst.position.y - half + lift.value.dp.toPx()
                rotationZ = burst.angle
                scaleX = scale.value
                scaleY = scale.value
                this.alpha = alpha.value
            },
    )
}

// ---------- ข้อมูลด้านล่าง ----------

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun VideoInfo(video: Video, onOpenProfile: ((String) -> Unit)?, modifier: Modifier = Modifier) {
    val store = LocalAppStore.current
    val author = store.user(video.authorId)
    val shadowStyle = TextStyle(shadow = TextShadow)
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.clickable { onOpenProfile?.invoke(video.authorId) },
        ) {
            Text(
                text = "@" + (author?.username ?: ""),
                color = Color.White,
                fontWeight = FontWeight.Bold,
                fontSize = 16.sp,
                style = shadowStyle,
            )
            if (author?.isVerified == true) {
                Icon(
                    imageVector = Icons.Filled.Verified,
                    contentDescription = null,
                    tint = FlickoColors.Verified,
                    modifier = Modifier.padding(start = 4.dp).size(14.dp),
                )
            }
        }
        val feedNav = LocalFeedNav.current
        Text(
            text = captionText(video.caption) { tag -> feedNav(FeedLink.Tag(tag)) },
            color = Color.White,
            fontSize = 15.sp,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            style = shadowStyle,
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.clickable { feedNav(FeedLink.sound(video)) },
        ) {
            Icon(
                imageVector = Icons.Filled.MusicNote,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(15.dp),
            )
            Text(
                text = video.soundDisplayTitle,
                color = Color.White,
                fontSize = 14.sp,
                maxLines = 1,
                style = shadowStyle,
                modifier = Modifier
                    .padding(start = 6.dp)
                    .width(190.dp)
                    .basicMarquee(iterations = Int.MAX_VALUE),
            )
        }
    }
}

/** ทำ #แฮชแท็ก และ @mention ให้เป็นตัวหนา และแตะ #แฮชแท็ก เพื่อเปิดหน้าแท็กได้ */
private fun captionText(caption: String, onTag: (String) -> Unit) = buildAnnotatedString {
    val words = caption.split(" ")
    words.forEachIndexed { index, word ->
        val tag = if (word.startsWith("#")) AppStore.hashtags(word).firstOrNull() else null
        when {
            tag != null -> withLink(LinkAnnotation.Clickable(tag = "tag:$tag") { onTag(tag) }) {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(word) }
            }
            word.startsWith("@") -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(word) }
            else -> append(word)
        }
        if (index < words.lastIndex) append(" ")
    }
}

// ---------- ปุ่มด้านขวา ----------

@Composable
private fun ActionColumn(
    video: Video,
    isPlaying: Boolean,
    onComment: () -> Unit,
    onMore: () -> Unit,
    onOpenProfile: ((String) -> Unit)?,
) {
    val store = LocalAppStore.current
    val context = LocalContext.current
    val liked = store.isLiked(video.id)
    val saved = store.isSaved(video.id)
    val showFollow = video.authorId != store.myId && !store.isFollowing(video.authorId)
    val shareText = stringResource(
        R.string.share_text,
        store.user(video.authorId)?.username ?: "",
        video.caption,
    )
    val shareTitle = stringResource(R.string.action_share)

    Column(
        modifier = Modifier.width(62.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(contentAlignment = Alignment.BottomCenter, modifier = Modifier.padding(bottom = 8.dp)) {
            Avatar(
                user = store.user(video.authorId),
                size = 50.dp,
                modifier = Modifier
                    .border(2.dp, Color.White, CircleShape)
                    .padding(3.dp)
                    .clickable { onOpenProfile?.invoke(video.authorId) },
            )
            androidx.compose.animation.AnimatedVisibility(
                visible = showFollow,
                enter = scaleIn() + fadeIn(),
                exit = scaleOut() + fadeOut(),
                modifier = Modifier.offset(y = 11.dp),
            ) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .background(FlickoColors.Brand)
                        .border(1.5.dp, Color.White, CircleShape)
                        .clickable { store.toggleFollow(video.authorId) },
                ) {
                    Icon(
                        imageVector = Icons.Filled.Add,
                        contentDescription = stringResource(R.string.action_follow),
                        tint = Color.White,
                        modifier = Modifier.size(15.dp),
                    )
                }
            }
        }

        ActionButton(
            icon = if (liked) Icons.Filled.Favorite else Icons.Outlined.FavoriteBorder,
            label = CountFormatter.compact(store.likeCount(video)),
            tint = if (liked) FlickoColors.Brand else Color.White,
            bounceKey = liked,
            contentDescription = stringResource(R.string.action_like),
            onClick = { store.toggleLike(video.id) },
        )
        ActionButton(
            icon = Icons.Outlined.ChatBubbleOutline,
            label = CountFormatter.compact(store.commentCount(video.id)),
            tint = Color.White,
            bounceKey = false,
            contentDescription = stringResource(R.string.action_comment),
            onClick = onComment,
        )
        ActionButton(
            icon = if (saved) Icons.Filled.Bookmark else Icons.Outlined.BookmarkBorder,
            label = CountFormatter.compact(store.saveCount(video)),
            tint = if (saved) FlickoColors.Saved else Color.White,
            bounceKey = saved,
            contentDescription = stringResource(R.string.action_save),
            onClick = { store.toggleSave(video.id) },
        )
        ActionButton(
            icon = Icons.AutoMirrored.Outlined.Reply,
            mirrored = true,
            label = CountFormatter.compact(video.shareCount),
            tint = Color.White,
            bounceKey = false,
            contentDescription = shareTitle,
            onClick = {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, shareText)
                }
                context.startActivity(Intent.createChooser(send, shareTitle))
            },
        )
        Icon(
            imageVector = Icons.Filled.MoreHoriz,
            contentDescription = stringResource(R.string.safety_options),
            tint = Color.White,
            modifier = Modifier
                .size(32.dp)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onMore,
                ),
        )
        val feedNav = LocalFeedNav.current
        Box(
            modifier = Modifier.clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
            ) { feedNav(FeedLink.sound(video)) },
        ) {
            SpinningDisc(hue = video.soundHue, isSpinning = isPlaying)
        }
    }
}

@Composable
private fun ActionButton(
    icon: ImageVector,
    label: String,
    tint: Color,
    bounceKey: Boolean,
    contentDescription: String,
    onClick: () -> Unit,
    mirrored: Boolean = false,
) {
    val bounce = remember { Animatable(1f) }
    var firstRun by remember { mutableStateOf(true) }
    LaunchedEffect(bounceKey) {
        if (firstRun) {
            firstRun = false
        } else if (bounceKey) {
            bounce.animateTo(1.25f, tween(110))
            bounce.animateTo(1f, spring(dampingRatio = 0.45f))
        }
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .widthIn(min = 52.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            ),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = tint,
            modifier = Modifier
                .size(32.dp)
                .scale(scaleX = if (mirrored) -bounce.value else bounce.value, scaleY = bounce.value),
        )
        Text(
            text = label,
            color = Color.White,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            style = TextStyle(shadow = TextShadow),
            modifier = Modifier.padding(top = 3.dp),
        )
    }
}

/** แผ่นเสียงหมุนขณะคลิปเล่น */
@Composable
private fun SpinningDisc(hue: Float, isSpinning: Boolean) {
    val rotation = remember { Animatable(0f) }
    LaunchedEffect(isSpinning) {
        if (isSpinning) {
            while (true) {
                rotation.animateTo(rotation.value + 360f, tween(6_000, easing = LinearEasing))
                rotation.snapTo(rotation.value % 360f)
            }
        }
    }
    // แผ่นเพลง: วงกลมสีแบรนด์ ขอบขาว โน้ตดนตรีตรงกลาง
    val tint = Brush.linearGradient(
        listOf(FlickoColors.Brand, Color.hsv(((hue + 0.08f) % 1f) * 360f, 0.45f, 0.95f)),
    )
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .padding(top = 6.dp)
            .size(46.dp)
            .rotate(rotation.value)
            .clip(CircleShape)
            .background(FlickoColors.Surface)
            .border(2.dp, Color.White, CircleShape)
            .padding(5.dp)
            .clip(CircleShape)
            .background(tint),
    ) {
        Icon(
            imageVector = Icons.Filled.MusicNote,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(18.dp),
        )
    }
}

