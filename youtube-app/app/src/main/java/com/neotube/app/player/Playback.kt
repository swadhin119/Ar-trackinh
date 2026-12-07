package com.neotube.app.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import android.media.audiofx.LoudnessEnhancer
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Chapter
import com.neotube.app.data.Extras
import com.neotube.app.data.MusicLib
import com.neotube.app.data.SkipSegment
import com.neotube.app.data.Votes
import kotlinx.coroutines.flow.MutableSharedFlow
import com.neotube.app.data.Quality
import com.neotube.app.data.ResolvedStream
import com.neotube.app.data.StreamResolver
import com.neotube.app.data.VideoItem
import com.neotube.app.download.DownloadEntry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/** App-wide playback state + queue (what is playing, quality, audio-only, sleep timer...). */
@OptIn(UnstableApi::class)
object Playback {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private lateinit var app: Context
    private lateinit var player: ExoPlayer

    val current = MutableStateFlow<VideoItem?>(null)
    val stream = MutableStateFlow<ResolvedStream?>(null)
    val loading = MutableStateFlow(false)
    val error = MutableStateFlow<String?>(null)
    val quality = MutableStateFlow<Quality?>(null)
    val audioOnly = MutableStateFlow(false)
    val isPlaying = MutableStateFlow(false)
    val buffering = MutableStateFlow(false)
    val speed = MutableStateFlow(1f)
    val loop = MutableStateFlow(false)
    val offline = MutableStateFlow(false)
    /** Epoch ms when the sleep timer fires, -1 = "end of video", null = off. */
    val sleepAt = MutableStateFlow<Long?>(null)
    /** Playing inside the vertical Shorts slider (loops, no autoplay-next). */
    val shorts = MutableStateFlow(false)
    val segments = MutableStateFlow<List<SkipSegment>>(emptyList())
    val votes = MutableStateFlow<Votes?>(null)
    val chapters = MutableStateFlow<List<Chapter>>(emptyList())
    /** A-B repeat points in ms. */
    val abA = MutableStateFlow<Long?>(null)
    val abB = MutableStateFlow<Long?>(null)
    /** Volume boost in percent (100 = normal). */
    val boost = MutableStateFlow(100)
    /** One-off messages for the player UI (e.g. "Sponsor skipped"). */
    val events = MutableSharedFlow<String>(extraBufferCapacity = 8)

    // ---- Music queue ----
    /** Started from the Music hub: audio-first, queue + radio. */
    val musicMode = MutableStateFlow(false)
    val queue = MutableStateFlow<List<VideoItem>>(emptyList())
    val queueIndex = MutableStateFlow(-1)
    val shuffle = MutableStateFlow(false)
    /** 0 = off, 1 = repeat all, 2 = repeat one */
    val repeat = MutableStateFlow(0)

    private var extrasJob: Job? = null
    private var enhancer: LoudnessEnhancer? = null
    private val skipped = mutableSetOf<Long>()

    private val back = ArrayDeque<VideoItem>()
    private var resolveJob: Job? = null
    private var sleepJob: Job? = null
    private var retriedFor: String? = null
    private var controller: ListenableFuture<MediaController>? = null

    fun attach(ctx: Context, p: ExoPlayer) {
        app = ctx
        player = p
        p.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) { isPlaying.value = playing }
            override fun onPlaybackStateChanged(state: Int) {
                buffering.value = state == Player.STATE_BUFFERING
                if (state == Player.STATE_ENDED) onEnded()
            }
            override fun onPlayerError(e: PlaybackException) = onError(e)
            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                applyBoost()
                AudioFx.attach(audioSessionId)
            }
        })
        AudioFx.attach(p.audioSessionId)
        // Watcher: SponsorBlock auto-skip + A-B repeat.
        scope.launch {
            while (true) {
                delay(300)
                if (!player.isPlaying) continue
                val pos = player.currentPosition
                val a = abA.value
                val b = abB.value
                if (a != null && b != null && b > a && pos >= b) { player.seekTo(a); continue }
                if (AppPrefs.sponsorBlock) {
                    val seg = segments.value.firstOrNull { pos >= it.startMs && pos < it.endMs - 400 }
                    if (seg != null && seg.startMs !in skipped) {
                        skipped += seg.startMs
                        player.seekTo(seg.endMs)
                        events.tryEmit("⏭ ${seg.label} skip kiya")
                    }
                }
            }
        }
    }

    fun setBoost(percent: Int) {
        boost.value = percent
        applyBoost()
    }

    private fun applyBoost() {
        runCatching { enhancer?.release() }
        enhancer = null
        val p = boost.value
        if (p <= 100 || !::player.isInitialized) return
        runCatching {
            enhancer = LoudnessEnhancer(player.audioSessionId).apply {
                setTargetGain((2000 * kotlin.math.log10(p / 100.0)).toInt())
                enabled = true
            }
        }
    }

    fun setAB() {
        val pos = player.currentPosition
        when {
            abA.value == null -> { abA.value = pos; events.tryEmit("A point set") }
            abB.value == null && pos > abA.value!! -> { abB.value = pos; events.tryEmit("A-B repeat on") }
            else -> clearAB()
        }
    }

    fun clearAB() { abA.value = null; abB.value = null }

    private fun resetExtras() {
        extrasJob?.cancel()
        segments.value = emptyList()
        votes.value = null
        chapters.value = emptyList()
        skipped.clear()
        clearAB()
    }

    private fun loadExtras(id: String) {
        extrasJob = scope.launch {
            if (AppPrefs.sponsorBlock) launch { segments.value = Extras.skipSegments(id) }
            if (AppPrefs.dislikes) launch { votes.value = Extras.votes(id) }
        }
    }

    /** Creates the player + binds the background service (once). */
    fun ensureStarted(ctx: Context) {
        PlayerHolder.init(ctx)
        if (controller == null) {
            val c = ctx.applicationContext
            controller = MediaController.Builder(c, SessionToken(c, ComponentName(c, PlaybackService::class.java))).buildAsync()
        }
    }

    // ---------- queue API ----------

    /** Play a list of songs (Music hub). */
    fun playQueue(ctx: Context, list: List<VideoItem>, start: Int = 0, shuffled: Boolean = false) {
        if (list.isEmpty()) return
        var l = list
        var s = start.coerceIn(l.indices)
        if (shuffled) {
            val first = l[s]
            l = listOf(first) + (l - first).shuffled()
            s = 0
        }
        shuffle.value = shuffled
        queue.value = l
        queueIndex.value = s
        play(ctx, l[s], music = true, fromQueue = true)
    }

    /** One song from the Music hub: becomes a radio (related songs get added automatically). */
    fun playSong(ctx: Context, item: VideoItem) = playQueue(ctx, listOf(item))

    fun playAt(i: Int) {
        val l = queue.value
        if (i !in l.indices || !::app.isInitialized) return
        queueIndex.value = i
        play(app, l[i], music = musicMode.value, fromQueue = true)
    }

    fun addToQueue(ctx: Context, item: VideoItem) {
        if (current.value == null) { playQueue(ctx, listOf(item)); return }
        queue.value = queue.value.filter { it.id != item.id } + item
        if (queueIndex.value < 0) queueIndex.value = queue.value.indexOfFirst { it.id == current.value?.id }
    }

    fun playNext(ctx: Context, item: VideoItem) {
        if (current.value == null) { playQueue(ctx, listOf(item)); return }
        val l = queue.value.filter { it.id != item.id }.toMutableList()
        val idx = l.indexOfFirst { it.id == current.value?.id }
        if (idx < 0) { l.add(0, current.value!!); l.add(1, item); queueIndex.value = 0 }
        else { l.add(idx + 1, item); queueIndex.value = idx }
        queue.value = l
    }

    fun removeFromQueue(i: Int) {
        val l = queue.value.toMutableList()
        if (i !in l.indices || i == queueIndex.value) return
        l.removeAt(i)
        if (i < queueIndex.value) queueIndex.value -= 1
        queue.value = l
    }

    fun moveInQueue(from: Int, to: Int) {
        val l = queue.value.toMutableList()
        if (from !in l.indices || to !in l.indices) return
        val cur = l.getOrNull(queueIndex.value)
        l.add(to, l.removeAt(from))
        queue.value = l
        queueIndex.value = l.indexOf(cur)
    }

    fun toggleShuffle() {
        val on = !shuffle.value
        shuffle.value = on
        if (on) {
            val i = queueIndex.value
            val l = queue.value
            if (i >= 0 && i < l.size - 1) queue.value = l.take(i + 1) + l.drop(i + 1).shuffled()
        }
    }

    fun cycleRepeat() {
        repeat.value = (repeat.value + 1) % 3
        setLoop(repeat.value == 2)
    }

    /** Endless radio from a song: it plays and similar songs keep getting queued. */
    fun startRadio(ctx: Context, item: VideoItem) = playQueue(ctx, listOf(item))

    fun play(
        ctx: Context,
        item: VideoItem,
        addToBack: Boolean = true,
        shortsMode: Boolean = false,
        music: Boolean = false,
        fromQueue: Boolean = false,
    ) {
        ensureStarted(ctx)
        if (!fromQueue) {
            queue.value = emptyList()
            queueIndex.value = -1
        }
        if (music != musicMode.value) {
            musicMode.value = music
            audioOnly.value = music && MusicLib.audioOnly
        }
        shorts.value = shortsMode
        resetExtras()
        current.value?.let { if (addToBack && it.id != item.id) back.addLast(it) }
        while (back.size > 50) back.removeFirst()
        current.value = item
        stream.value = null
        error.value = null
        offline.value = false
        loading.value = true
        retriedFor = null
        player.stop()
        player.clearMediaItems()
        resolveJob?.cancel()
        resolveJob = scope.launch {
            try {
                val rs = StreamResolver.resolve(item.id)
                val merged = rs.copy(
                    item = rs.item.copy(
                        thumb = item.thumb.ifEmpty { rs.item.thumb },
                        channelAvatar = rs.item.channelAvatar ?: item.channelAvatar,
                        channelId = item.channelId.ifEmpty { rs.item.channelId },
                        published = item.published.ifEmpty { rs.item.published },
                        views = if (rs.item.views >= 0) rs.item.views else item.views,
                    )
                )
                stream.value = merged
                current.value = merged.item
                if (!AppPrefs.incognito) AppPrefs.addHistory(merged.item)
                if (musicMode.value) {
                    if (!AppPrefs.incognito) MusicLib.addRecent(merged.item)
                    // Radio: keep the queue filled with similar songs.
                    if (queueIndex.value >= queue.value.size - 2) {
                        val have = queue.value.map { it.id }.toHashSet()
                        val more = merged.related.filter { !it.isLive && it.id !in have && it.duration.isNotEmpty() }.take(15)
                        queue.value = queue.value.map { if (it.id == merged.item.id) merged.item else it } + more
                    }
                }
                chapters.value = Extras.chapters(merged.description)
                loadExtras(item.id)
                val q = pickQuality(merged)
                quality.value = q
                load(merged, q, 0, true)
                prefetchNext(merged)
            } catch (c: CancellationException) {
                throw c
            } catch (e: Throwable) {
                if (current.value?.id == item.id) error.value = friendly(e)
            } finally {
                if (current.value?.id == item.id) loading.value = false
            }
        }
    }

    /** Warm up whatever is likely to play next so "next" starts instantly. */
    private fun prefetchNext(rs: ResolvedStream) {
        val l = queue.value
        val i = queueIndex.value
        val nextId = if (l.isNotEmpty() && i in 0 until l.size - 1) l[i + 1].id
        else if (musicMode.value || AppPrefs.autoplay) rs.related.firstOrNull { !it.isLive }?.id else null
        nextId?.let { scope.launch { kotlinx.coroutines.delay(4000); StreamResolver.prefetch(it) } }
    }

    fun retry(ctx: Context) {
        current.value?.let { StreamResolver.invalidate(it.id); play(ctx, it, addToBack = false, music = musicMode.value, fromQueue = true) }
    }

    /** Plays a file saved by the downloader (works offline). */
    fun playLocal(ctx: Context, d: DownloadEntry) {
        ensureStarted(ctx)
        resolveJob?.cancel()
        current.value?.let { if (it.id != d.videoId) back.addLast(it) }
        val item = VideoItem(id = d.videoId, title = d.title, channel = d.channel, thumb = d.thumb)
        resetExtras()
        shorts.value = false
        current.value = item
        stream.value = null
        error.value = null
        loading.value = false
        quality.value = null
        offline.value = true
        val mi = MediaItem.Builder().setUri(Uri.parse(d.uri)).setMediaId(d.videoId).setMediaMetadata(meta(item)).build()
        player.setMediaSource(ProgressiveMediaSource.Factory(PlayerHolder.dataSourceFactory).createMediaSource(mi))
        player.prepare()
        player.playWhenReady = true
    }

    private fun meta(item: VideoItem) = MediaMetadata.Builder()
        .setTitle(item.title)
        .setArtist(item.channel)
        .setArtworkUri(Uri.parse(item.thumb))
        .build()

    private fun progressive(url: String, mediaId: String, m: MediaMetadata?): MediaSource {
        val b = MediaItem.Builder().setUri(url).setMediaId(mediaId)
        if (m != null) b.setMediaMetadata(m)
        return ProgressiveMediaSource.Factory(PlayerHolder.dataSourceFactory).createMediaSource(b.build())
    }

    private fun load(rs: ResolvedStream, q: Quality?, positionMs: Long, playWhenReady: Boolean) {
        val m = meta(rs.item)
        val id = rs.item.id
        val source: MediaSource = when {
            rs.isLive && rs.hlsUrl != null -> HlsMediaSource.Factory(PlayerHolder.dataSourceFactory).createMediaSource(
                MediaItem.Builder().setUri(rs.hlsUrl).setMediaId(id).setMediaMetadata(m).build()
            )
            audioOnly.value && rs.audioUrl != null -> progressive(rs.audioUrl, id, m)
            q == null -> {
                error.value = "Is video ka koi playable stream nahi mila"
                return
            }
            q.audioUrl == null -> progressive(q.videoUrl, id, m)
            else -> MergingMediaSource(true, progressive(q.videoUrl, id, m), progressive(q.audioUrl, "$id-a", null))
        }
        player.setMediaSource(source, positionMs)
        player.repeatMode = if (loop.value || shorts.value) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
        player.setPlaybackSpeed(speed.value)
        player.prepare()
        player.playWhenReady = playWhenReady
    }

    private fun pickQuality(rs: ResolvedStream): Quality? {
        val list = rs.qualities
        if (list.isEmpty()) return null
        val pref = AppPrefs.quality
        if (pref == 0) return list.first()
        return list.firstOrNull { it.height <= pref } ?: list.last()
    }

    fun setQuality(q: Quality) {
        val rs = stream.value ?: return
        quality.value = q
        AppPrefs.quality = q.height
        load(rs, q, player.currentPosition, player.playWhenReady)
    }

    fun setAudioOnly(on: Boolean) {
        if (audioOnly.value == on) return
        audioOnly.value = on
        val rs = stream.value ?: return
        load(rs, quality.value, player.currentPosition, player.playWhenReady)
    }

    fun setSpeed(s: Float) { speed.value = s; player.setPlaybackSpeed(s) }

    fun setLoop(on: Boolean) {
        loop.value = on
        player.repeatMode = if (on) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
    }

    fun togglePlay() {
        if (!::player.isInitialized) return
        if (player.playbackState == Player.STATE_ENDED) player.seekTo(0)
        if (player.isPlaying) player.pause() else player.play()
    }

    /** minutes: 0 = off, -1 = end of current video. */
    fun setSleep(minutes: Int) {
        sleepJob?.cancel()
        when {
            minutes == 0 -> sleepAt.value = null
            minutes < 0 -> sleepAt.value = -1
            else -> {
                val at = System.currentTimeMillis() + minutes * 60_000L
                sleepAt.value = at
                sleepJob = scope.launch {
                    delay(minutes * 60_000L)
                    player.pause()
                    sleepAt.value = null
                }
            }
        }
    }

    fun next() {
        val ctx = if (::app.isInitialized) app else return
        val l = queue.value
        val i = queueIndex.value
        if (l.isNotEmpty() && i >= 0) {
            when {
                i < l.size - 1 -> { playAt(i + 1); return }
                repeat.value == 1 -> { playAt(0); return }
            }
        }
        val rs = stream.value ?: return
        val seen = back.map { it.id }.toSet() + (current.value?.id ?: "")
        val nxt = rs.related.firstOrNull { it.id !in seen && !it.isLive } ?: rs.related.firstOrNull() ?: return
        if (musicMode.value) {
            queue.value = queue.value + nxt
            playAt(queue.value.lastIndex)
        } else play(ctx, nxt)
    }

    fun previous() {
        if (!::player.isInitialized) return
        if (player.currentPosition > 5_000) { player.seekTo(0); return }
        if (queue.value.isNotEmpty() && queueIndex.value > 0) { playAt(queueIndex.value - 1); return }
        if (back.isEmpty()) { player.seekTo(0); return }
        play(app, back.removeLast(), addToBack = false)
    }

    fun pause() { if (::player.isInitialized) player.pause() }

    fun close() {
        queue.value = emptyList()
        queueIndex.value = -1
        musicMode.value = false
        resetExtras()
        resolveJob?.cancel()
        sleepJob?.cancel()
        sleepAt.value = null
        if (::player.isInitialized) { player.stop(); player.clearMediaItems() }
        current.value = null
        stream.value = null
        loading.value = false
        error.value = null
    }

    private fun onEnded() {
        if (sleepAt.value == -1L) { sleepAt.value = null; return }
        if (loop.value || shorts.value || offline.value) return
        if (musicMode.value || (queue.value.isNotEmpty() && queueIndex.value < queue.value.size - 1) || AppPrefs.autoplay) next()
    }

    private fun onError(e: PlaybackException) {
        val cause = e.cause
        val expired = cause is HttpDataSource.InvalidResponseCodeException && cause.responseCode in listOf(403, 410)
        val cur = current.value
        // Stream links expire after a few hours (or get rejected): resolve again once and continue.
        if (cur != null && !offline.value && retriedFor != cur.id && (expired || e.errorCode in RETRY_CODES)) {
            retriedFor = cur.id
            StreamResolver.invalidate(cur.id)
            val pos = player.currentPosition
            scope.launch {
                runCatching { StreamResolver.resolve(cur.id) }.onSuccess { rs ->
                    stream.value = rs.copy(item = stream.value?.item ?: rs.item)
                    val q = rs.qualities.firstOrNull { it.height == quality.value?.height } ?: pickQuality(rs)
                    quality.value = q
                    load(stream.value!!, q, pos, true)
                }.onFailure { error.value = friendly(it) }
            }
            return
        }
        error.value = "Playback error: ${e.errorCodeName}"
    }

    private val RETRY_CODES = setOf(
        PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS,
        PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
        PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED,
    )

    fun friendly(e: Throwable): String {
        val n = e.javaClass.simpleName
        val m = e.message.orEmpty()
        return when {
            n.contains("AgeRestricted") -> "Ye video age-restricted hai"
            n.contains("Private") -> "Ye video private hai"
            n.contains("GeoRestricted") -> "Ye video aapke desh mein available nahi hai"
            n.contains("ContentNotAvailable") -> "Video available nahi hai: $m"
            n.contains("ReCaptcha") -> "YouTube ne thodi der ke liye rok diya (captcha). Baad mein try karo"
            e is java.io.IOException -> "Internet check karo"
            else -> "Video load nahi hua: ${m.ifEmpty { n }}"
        }
    }
}
