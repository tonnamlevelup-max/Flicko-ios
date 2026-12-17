package com.flicko.app.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import com.flicko.app.feed.VideoSources
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

/** โหลดรูปจาก URL แบบง่าย + แคชในหน่วยความจำ (รูปปกคลิปจาก Supabase Storage) */
object ImageCache {
    private val cache = object : LruCache<String, Bitmap>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }

    fun cached(url: String): Bitmap? = cache.get(url)

    suspend fun load(url: String): Bitmap? {
        cache.get(url)?.let { return it }
        val bitmap = withContext(Dispatchers.IO) {
            runCatching {
                val connection = URL(url).openConnection() as HttpURLConnection
                connection.connectTimeout = 15_000
                connection.readTimeout = 20_000
                try {
                    connection.inputStream.use { stream ->
                        val options = BitmapFactory.Options().apply { inSampleSize = 1 }
                        BitmapFactory.decodeStream(stream, null, options)
                    }
                } finally {
                    connection.disconnect()
                }
            }.getOrNull()
        }
        if (bitmap != null) cache.put(url, bitmap)
        return bitmap
    }
}

/** รูปปก: ชื่อ drawable ในแอป หรือ URL จากเซิร์ฟเวอร์ */
@Composable
fun ThumbnailImage(source: String?, modifier: Modifier = Modifier) {
    if (source == null) {
        Box(modifier = modifier.background(FlickoColors.SurfaceRaised))
        return
    }
    if (source.startsWith("http")) {
        val bitmap by produceState(initialValue = ImageCache.cached(source), source) {
            if (value == null) value = ImageCache.load(source)
        }
        val loaded = bitmap
        if (loaded != null) {
            Image(
                bitmap = loaded.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = modifier,
            )
        } else {
            Box(modifier = modifier.background(FlickoColors.SurfaceRaised))
        }
        return
    }
    val res = VideoSources.thumbnail(source)
    if (res != null) {
        Image(
            painter = painterResource(res),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = modifier,
        )
    } else {
        Box(modifier = modifier.background(FlickoColors.SurfaceRaised))
    }
}
