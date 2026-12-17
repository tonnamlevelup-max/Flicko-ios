package com.flicko.app.feed

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSourceFactory
import java.io.File

/**
 * แคชวิดีโอบนเครื่อง (สูงสุด 300 MB ลบอันที่ไม่ได้ดูนานที่สุดก่อน)
 * คลิปที่เคยดู/โหลดล่วงหน้าแล้ว เล่นซ้ำได้ทันทีโดยไม่ดึงจาก Supabase อีก = ประหยัดโควตา egress
 */
@OptIn(UnstableApi::class)
object VideoCache {
    private const val MAX_BYTES = 300L * 1024 * 1024
    private var cache: SimpleCache? = null

    @Synchronized
    private fun cache(context: Context): SimpleCache {
        cache?.let { return it }
        val app = context.applicationContext
        val created = SimpleCache(
            File(app.cacheDir, "flicko-videos"),
            LeastRecentlyUsedCacheEvictor(MAX_BYTES),
            StandaloneDatabaseProvider(app),
        )
        cache = created
        return created
    }

    fun mediaSourceFactory(context: Context): MediaSourceFactory {
        val app = context.applicationContext
        val upstream = DefaultDataSource.Factory(
            app,
            DefaultHttpDataSource.Factory()
                .setAllowCrossProtocolRedirects(true)
                .setConnectTimeoutMs(15_000)
                .setReadTimeoutMs(20_000),
        )
        val cached = CacheDataSource.Factory()
            .setCache(cache(app))
            .setUpstreamDataSourceFactory(upstream)
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
        return DefaultMediaSourceFactory(app).setDataSourceFactory(cached)
    }

    /** ขนาดแคชปัจจุบัน (ไบต์) */
    fun sizeBytes(context: Context): Long = cache(context).cacheSpace

    /** ล้างแคชวิดีโอ (จากหน้าตั้งค่า) */
    fun clear(context: Context) {
        val current = cache(context)
        current.keys.toList().forEach { key -> current.removeResource(key) }
    }
}
