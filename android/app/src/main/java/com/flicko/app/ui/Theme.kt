package com.flicko.app.ui

import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.runtime.produceState
import androidx.compose.runtime.getValue
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.data.UserProfile

/** สีของแบรนด์ Flicko (ของเราเอง) */
object FlickoColors {
    val Brand = Color(0xFF7B83F7)          // Periwinkle (สีหลัก)
    val BrandSecondary = Color(0xFF5ED3F3) // Cyan (ปลายไล่สี)
    val BrandPink = Color(0xFFA78BFA)      // Lavender (สีเสริม)
    val Saved = Color(0xFF5ED3F3)          // ฟ้า (ปุ่มบันทึก)
    val Verified = Color(0xFF38BDF8)       // ฟ้าน้ำทะเล (เครื่องหมาย Verified)
    val Background = Color(0xFF1C1D22)     // เทาเข้มอมน้ำเงิน
    val Surface = Color(0xFF23242A)
    val SurfaceRaised = Color(0xFF313239)
    val Divider = Color.White.copy(alpha = 0.12f)
    val TextSecondary = Color.White.copy(alpha = 0.62f)
    val TextTertiary = Color.White.copy(alpha = 0.42f)

    val BrandGradient: Brush = Brush.linearGradient(listOf(Brand, BrandSecondary))
}

@Composable
fun FlickoTheme(content: @Composable () -> Unit) {
    val scheme = darkColorScheme(
        primary = FlickoColors.Brand,
        onPrimary = Color.White,
        secondary = FlickoColors.BrandSecondary,
        background = FlickoColors.Background,
        onBackground = Color.White,
        surface = FlickoColors.Surface,
        onSurface = Color.White,
        surfaceVariant = FlickoColors.SurfaceRaised,
        onSurfaceVariant = FlickoColors.TextSecondary,
    )
    MaterialTheme(colorScheme = scheme, content = content)
}

/** รูปโปรไฟล์: รูปจริงถ้ามี ไม่งั้นเป็นตัวอักษรย่อบนพื้นไล่สี */
@Composable
fun Avatar(user: UserProfile?, size: Dp, modifier: Modifier = Modifier, localImage: android.graphics.Bitmap? = null) {
    val hue = user?.avatarHue ?: 0.6f
    val second = (hue + 0.12f) % 1f
    val top = Color.hsv(hue * 360f, 0.62f, 0.95f)
    val bottom = Color.hsv(second * 360f, 0.75f, 0.72f)
    val initial = (user?.displayName ?: "?").take(1).uppercase()
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(Brush.linearGradient(listOf(top, bottom))),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = initial,
            color = Color.White,
            fontWeight = FontWeight.Bold,
            fontSize = (size.value * 0.42f).sp,
        )
        val local = localImage
        val url = user?.avatarUrl
        if (local != null) {
            Image(
                bitmap = local.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else if (url != null && url.startsWith("http")) {
            val bitmap by produceState(initialValue = ImageCache.cached(url), url) {
                if (value == null) value = ImageCache.load(url)
            }
            bitmap?.let {
                Image(
                    bitmap = it.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        }
    }
}

/** ใส่ไว้บนหน้าที่ซ้อนทับ เพื่อไม่ให้การแตะทะลุลงไปหน้าข้างล่าง */
fun Modifier.blockTouchesBelow(): Modifier = this.pointerInput(Unit) {
    awaitPointerEventScope {
        while (true) {
            awaitPointerEvent()
        }
    }
}

object CountFormatter {
    /** 999 → "999", 12_300 → "12.3K", 1_250_000 → "1.3M" */
    fun compact(value: Int): String {
        return when {
            value >= 1_000_000 -> trimmed(value / 1_000_000.0) + "M"
            value >= 10_000 -> trimmed(value / 1_000.0) + "K"
            else -> value.toString()
        }
    }

    private fun trimmed(value: Double): String {
        val text = String.format(java.util.Locale.US, "%.1f", value)
        return if (text.endsWith(".0")) text.dropLast(2) else text
    }
}
