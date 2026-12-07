package com.neotube.app.player

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.ResolvingDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import com.neotube.app.data.Http

/** The single ExoPlayer shared by the UI, the mini player and the background service. */
@OptIn(UnstableApi::class)
object PlayerHolder {
    lateinit var player: ExoPlayer
        private set
    lateinit var dataSourceFactory: DefaultDataSource.Factory
        private set

    fun init(ctx: Context) {
        if (::player.isInitialized) return
        val app = ctx.applicationContext
        val http = OkHttpDataSource.Factory(Http.client)
        // Per-request User-Agent matching the client the stream URL was issued for.
        val withUa = ResolvingDataSource.Factory(http) { spec ->
            val u = spec.uri.toString()
            if (u.startsWith("http")) spec.withAdditionalHeaders(mapOf("User-Agent" to Http.uaFor(u))) else spec
        }
        dataSourceFactory = DefaultDataSource.Factory(app, withUa) // handles https:// and content:// (offline)
        val load = DefaultLoadControl.Builder()
            .setBufferDurationsMs(12_000, 90_000, 500, 1_500)
            .setPrioritizeTimeOverSizeThresholds(true)
            .build()
        player = ExoPlayer.Builder(app, DefaultRenderersFactory(app).setEnableDecoderFallback(true))
            .setLoadControl(load)
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(),
                true
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .setSeekBackIncrementMs(10_000)
            .setSeekForwardIncrementMs(10_000)
            .build()
        Playback.attach(app, player)
    }
}
