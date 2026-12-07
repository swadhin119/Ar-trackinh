package com.neotube.app.data

import androidx.core.text.HtmlCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.schabi.newpipe.extractor.Image
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.stream.StreamType
import org.schabi.newpipe.extractor.stream.VideoStream

/** A playable quality. [audioUrl] is null when the stream already contains audio. */
data class Quality(
    val label: String,
    val height: Int,
    val videoUrl: String,
    val audioUrl: String?,
    val mp4: Boolean,
)

enum class DlKind { MUXED, MERGE, AUDIO }

data class DownloadOption(
    val label: String,
    val detail: String,
    val kind: DlKind,
    val videoUrl: String?,
    val audioUrl: String?,
    val height: Int,
)

data class ResolvedStream(
    val item: VideoItem,
    val description: String,
    val likes: Long,
    val subscribers: Long,
    val uploadDate: String,
    val durationSec: Long,
    val isLive: Boolean,
    val hlsUrl: String?,
    val qualities: List<Quality>,
    val audioUrl: String?,
    val downloads: List<DownloadOption>,
    val related: List<VideoItem>,
)

/** Turns a video id into real stream URLs for our own player / downloader. */
object StreamResolver {

    private fun best(images: List<Image>?): String? = images?.maxByOrNull { it.height }?.url

    private fun bestAudio(list: List<AudioStream>, m4aOnly: Boolean): AudioStream? {
        val progressive = list.filter { it.isUrl && it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }
        // Prefer the original language track over auto-dubbed ones.
        val original = progressive.filter { it.audioTrackType == null || it.audioTrackType == AudioTrackType.ORIGINAL }
            .ifEmpty { progressive }
        val pool = if (m4aOnly) original.filter { it.format == MediaFormat.M4A } else original
        return pool.maxByOrNull { it.averageBitrate }
    }

    private fun isAvc(v: VideoStream) = v.codec?.startsWith("avc") == true

    private class Entry(val at: Long, val job: Deferred<ResolvedStream>)
    private val cache = LinkedHashMap<String, Entry>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private const val TTL = 2L * 60 * 60 * 1000 // stream links stay valid ~6 h; refresh well before

    /**
     * Cached + de-duplicated: a prefetch that is still running is simply awaited,
     * so tapping a video that was prefetched starts instantly.
     */
    suspend fun resolve(id: String): ResolvedStream {
        val e = synchronized(cache) {
            val now = System.currentTimeMillis()
            cache[id]?.takeIf { now - it.at < TTL && !(it.job.isCompleted && it.job.getCompletionExceptionOrNull() != null) }
                ?: Entry(now, scope.async { fetch(id) }).also {
                    cache[id] = it
                    while (cache.size > 40) cache.remove(cache.keys.first())
                }
        }
        return try {
            e.job.await()
        } catch (t: Throwable) {
            synchronized(cache) { if (cache[id] === e) cache.remove(id) }
            throw t
        }
    }

    /** Forget a cached result (e.g. its links were rejected). */
    fun invalidate(id: String) = synchronized(cache) { cache.remove(id); Unit }

    private val prefetchGate = Semaphore(2)

    /** Resolve in the background so a later tap plays immediately. */
    fun prefetch(id: String) {
        if (id.isBlank()) return
        synchronized(cache) { if (cache.containsKey(id)) return }
        scope.launch { prefetchGate.withPermit { runCatching { resolve(id) } } }
    }

    private suspend fun fetch(id: String): ResolvedStream = withContext(Dispatchers.IO) {
        val info = StreamInfo.getInfo("https://www.youtube.com/watch?v=$id")

        val audioAny = bestAudio(info.audioStreams, m4aOnly = false)
        val audioM4a = bestAudio(info.audioStreams, m4aOnly = true)

        val videoOnly = info.videoOnlyStreams.filter { it.isUrl && it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }
        val muxed = info.videoStreams.filter { it.isUrl && it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }

        // Playback: one entry per height, prefer MP4/AVC (best hardware decode), fallback to WebM (VP9).
        val qualities = mutableListOf<Quality>()
        if (audioAny != null) {
            videoOnly.groupBy { it.height }.toSortedMap(compareByDescending { it }).forEach { (h, list) ->
                val pick = list.sortedWith(
                    compareByDescending<VideoStream> { isAvc(it) }.thenByDescending { it.fps }
                ).first()
                val fps = if (pick.fps > 30) pick.fps.toString() else ""
                qualities += Quality("${h}p$fps", h, pick.content, audioAny.content, pick.format == MediaFormat.MPEG_4)
            }
        }
        muxed.forEach { m ->
            if (qualities.none { it.height == m.height }) {
                qualities += Quality("${m.height}p", m.height, m.content, null, m.format == MediaFormat.MPEG_4)
            }
        }
        qualities.sortByDescending { it.height }

        // Downloads: MP4 only, so they open in every gallery app.
        val downloads = mutableListOf<DownloadOption>()
        if (audioM4a != null) {
            videoOnly.filter { it.format == MediaFormat.MPEG_4 }.groupBy { it.height }
                .toSortedMap(compareByDescending { it }).forEach { (h, list) ->
                    val pick = list.sortedWith(
                        compareByDescending<VideoStream> { isAvc(it) }.thenByDescending { it.fps }
                    ).first()
                    val tag = when {
                        h >= 2160 -> "4K"
                        h >= 1440 -> "2K"
                        h >= 1080 -> "Full HD"
                        h >= 720 -> "HD"
                        else -> "SD"
                    }
                    downloads += DownloadOption(
                        "${h}p${if (pick.fps > 30) pick.fps else ""}", "$tag · MP4 · ${pick.codec?.substringBefore('.') ?: ""}",
                        DlKind.MERGE, pick.content, audioM4a.content, h
                    )
                }
        }
        muxed.filter { it.format == MediaFormat.MPEG_4 }.forEach { m ->
            if (downloads.none { it.height == m.height }) {
                downloads += DownloadOption("${m.height}p", "Fast · MP4", DlKind.MUXED, m.content, null, m.height)
            }
        }
        downloads.sortByDescending { it.height }
        if (audioM4a != null) {
            downloads += DownloadOption(
                "Audio", "M4A · ${audioM4a.averageBitrate.coerceAtLeast(0)} kbps", DlKind.AUDIO, null, audioM4a.content, 0
            )
        }

        val related = info.relatedItems.filterIsInstance<StreamInfoItem>().mapNotNull { r ->
            val rid = Format.videoId(r.url) ?: return@mapNotNull null
            VideoItem(
                id = rid,
                title = r.name,
                channel = r.uploaderName ?: "",
                thumb = best(r.thumbnails) ?: "https://i.ytimg.com/vi/$rid/hqdefault.jpg",
                duration = if (r.duration > 0) Format.time(r.duration * 1000) else "",
                views = r.viewCount,
                published = r.textualUploadDate ?: "",
                channelAvatar = best(r.uploaderAvatars),
                isLive = r.streamType == StreamType.LIVE_STREAM,
            )
        }

        val isLive = info.streamType == StreamType.LIVE_STREAM || info.streamType == StreamType.AUDIO_LIVE_STREAM
        val desc = info.description?.content.orEmpty()

        ResolvedStream(
            item = VideoItem(
                id = id,
                title = info.name,
                channel = info.uploaderName ?: "",
                channelId = info.uploaderUrl?.substringAfterLast('/') ?: "",
                thumb = "https://i.ytimg.com/vi/$id/hqdefault.jpg",
                duration = if (info.duration > 0) Format.time(info.duration * 1000) else "",
                views = info.viewCount,
                published = info.textualUploadDate ?: "",
                channelAvatar = best(info.uploaderAvatars),
                isLive = isLive,
            ),
            description = HtmlCompat.fromHtml(desc, HtmlCompat.FROM_HTML_MODE_COMPACT).toString().trim(),
            likes = info.likeCount,
            subscribers = info.uploaderSubscriberCount,
            uploadDate = info.textualUploadDate ?: "",
            durationSec = info.duration,
            isLive = isLive,
            hlsUrl = info.hlsUrl?.ifEmpty { null },
            qualities = qualities,
            audioUrl = audioAny?.content,
            downloads = downloads,
            related = related,
        )
    }
}
