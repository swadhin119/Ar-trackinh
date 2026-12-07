package com.neotube.app.download

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.IBinder
import android.provider.MediaStore
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.neotube.app.MainActivity
import com.neotube.app.R
import com.neotube.app.data.DlKind
import com.neotube.app.data.DownloadOption
import com.neotube.app.data.Http
import com.neotube.app.data.VideoItem
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONObject
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicLong
import kotlin.coroutines.coroutineContext

/** Foreground service: downloads, merges HD video + audio, and saves into the Gallery. */
class DownloadService : Service() {

    companion object {
        private const val CH = "downloads"
        private const val NID = 4401
        private const val PCHUNK = 4L shl 20 // ranged pieces; YouTube serves ~4-8 MB ranges at full speed
        private const val PARALLEL = 4

        fun start(ctx: Context, item: VideoItem, opt: DownloadOption) {
            val key = "${item.id}-${opt.label}-${System.currentTimeMillis()}"
            Downloads.active.update { it + DownloadTask(key, item, opt) }
            val i = Intent(ctx, DownloadService::class.java)
                .putExtra("key", key)
                .putExtra("item", item.toJson().toString())
                .putExtra("opt", JSONObject()
                    .put("label", opt.label).put("detail", opt.detail).put("kind", opt.kind.name)
                    .put("v", opt.videoUrl ?: "").put("a", opt.audioUrl ?: "").put("h", opt.height).toString())
            ContextCompat.startForegroundService(ctx, i)
        }

        fun cancel(ctx: Context, key: String) {
            ctx.startService(Intent(ctx, DownloadService::class.java).putExtra("cancel", key))
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val queue = Channel<Triple<String, VideoItem, DownloadOption>>(Channel.UNLIMITED)
    private var currentKey: String? = null
    private var currentJob: Job? = null
    private val cancelled = mutableSetOf<String>()
    private var pending = 0
    private lateinit var nm: NotificationManager

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CH, "Downloads", NotificationManager.IMPORTANCE_LOW))
        }
        ServiceCompat.startForeground(
            this, NID, notif("Download shuru ho raha hai…", 0, true),
            if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0
        )
        scope.launch { for (job in queue) runOne(job.first, job.second, job.third) }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) return START_NOT_STICKY
        intent.getStringExtra("cancel")?.let { key ->
            cancelled += key
            if (key == currentKey) currentJob?.cancel()
            Downloads.drop(key)
            if (pending <= 0) finishOne()
            return START_NOT_STICKY
        }
        val key = intent.getStringExtra("key") ?: return START_NOT_STICKY
        val item = VideoItem.fromJson(JSONObject(intent.getStringExtra("item")!!))
        val o = JSONObject(intent.getStringExtra("opt")!!)
        val opt = DownloadOption(
            o.getString("label"), o.optString("detail"), DlKind.valueOf(o.getString("kind")),
            o.optString("v").ifEmpty { null }, o.optString("a").ifEmpty { null }, o.optInt("h"),
        )
        pending++
        queue.trySend(Triple(key, item, opt))
        return START_NOT_STICKY
    }

    private suspend fun runOne(key: String, item: VideoItem, opt: DownloadOption) {
        if (key in cancelled) { finishOne(); return }
        currentKey = key
        val work = File(cacheDir, "dl-$key").apply { mkdirs() }
        val job = scope.launch {
            try {
                val title = item.title.take(60)
                val result: File
                val mime: String
                when (opt.kind) {
                    DlKind.MUXED -> {
                        result = File(work, "out.mp4")
                        fetch(opt.videoUrl!!, result) { p -> progress(key, title, p, "Downloading") }
                        mime = "video/mp4"
                    }
                    DlKind.MERGE -> {
                        val v = File(work, "v.mp4")
                        val a = File(work, "a.m4a")
                        // Video and audio download side by side.
                        var pv = 0f
                        var pa = 0f
                        val show = { progress(key, title, pv * 0.8f + pa * 0.15f, "Downloading") }
                        coroutineScope {
                            launch { fetch(opt.videoUrl!!, v) { p -> pv = p; show() } }
                            launch { fetch(opt.audioUrl!!, a) { p -> pa = p; show() } }
                        }
                        progress(key, title, 0.96f, "Merging HD")
                        result = File(work, "out.mp4")
                        Muxer.mux(listOf(v, a), result)
                        v.delete(); a.delete()
                        mime = "video/mp4"
                    }
                    DlKind.AUDIO -> {
                        val a = File(work, "a.m4a")
                        fetch(opt.audioUrl!!, a) { p -> progress(key, title, p * 0.95f, "Audio") }
                        result = File(work, "out.m4a")
                        runCatching { Muxer.mux(listOf(a), result) }.onFailure { a.copyTo(result, true) }
                        a.delete()
                        mime = "audio/mp4"
                    }
                }
                progress(key, title, 0.99f, "Gallery mein save")
                val name = safeName("${item.title} (${opt.label})") + if (mime.startsWith("audio")) ".m4a" else ".mp4"
                val uri = saveToGallery(result, name, mime)
                val size = result.length()
                Downloads.add(
                    DownloadEntry(item.id, item.title, item.channel, item.thumb, uri.toString(), mime, size, opt.label, System.currentTimeMillis())
                )
                Downloads.drop(key)
                toast(if (mime.startsWith("audio")) "Music app mein save ho gaya ✔" else "Gallery mein save ho gaya ✔")
                doneNotif(item.title, uri, mime)
            } catch (t: Throwable) {
                if (key in cancelled) Downloads.drop(key)
                else {
                    Downloads.update(key) { it.copy(failed = true, status = "Fail: ${t.message ?: t.javaClass.simpleName}") }
                }
            } finally {
                work.deleteRecursively()
            }
        }
        currentJob = job
        job.join()
        currentKey = null
        finishOne()
    }

    private fun finishOne() {
        pending--
        if (pending <= 0) {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    private var lastNotif = 0L
    private var lastUi = 0L
    @Synchronized
    private fun progress(key: String, title: String, p: Float, stage: String) {
        val now = System.currentTimeMillis()
        // Many connections report at once: refresh the UI at most ~6 times a second.
        if (now - lastUi < 160 && p < 0.95f) return
        lastUi = now
        Downloads.update(key) { it.copy(progress = p, status = "$stage · ${(p * 100).toInt()}%") }
        if (now - lastNotif > 700) {
            lastNotif = now
            nm.notify(NID, notif(title, (p * 100).toInt(), false, stage))
        }
    }

    /**
     * Fast parallel download: the file is split into ranged chunks and
     * [PARALLEL] connections fetch them at the same time (YouTube throttles
     * each single connection, so several together are much faster).
     */
    private suspend fun fetch(url: String, out: File, onProgress: (Float) -> Unit) = coroutineScope {
        val total = probeSize(url)
        if (total <= 0) { fetchSerial(url, out, onProgress); return@coroutineScope }
        RandomAccessFile(out, "rw").use { raf ->
            raf.setLength(total)
            val ch = raf.channel
            val done = AtomicLong(0)
            val nextChunk = AtomicLong(0)
            val chunks = (total + PCHUNK - 1) / PCHUNK
            val workers = List(PARALLEL.coerceAtMost(chunks.toInt())) {
                launch(Dispatchers.IO) {
                    val buf = ByteArray(128 * 1024)
                    while (true) {
                        val c = nextChunk.getAndIncrement()
                        if (c >= chunks) break
                        val from = c * PCHUNK
                        val to = minOf(total, from + PCHUNK) - 1
                        var attempt = 0
                        while (true) {
                            var got = 0L
                            try {
                                val req = Request.Builder().url(url).header("User-Agent", Http.uaFor(url))
                                    .header("Range", "bytes=$from-$to").build()
                                Http.client.newCall(req).execute().use { r ->
                                    if (r.code != 206) throw java.io.IOException("HTTP ${r.code}")
                                    r.body!!.byteStream().use { ins ->
                                        var pos = from
                                        while (true) {
                                            ensureActive()
                                            val n = ins.read(buf)
                                            if (n < 0) break
                                            ch.write(ByteBuffer.wrap(buf, 0, n), pos)
                                            pos += n; got += n
                                            onProgress((done.addAndGet(n.toLong()).toFloat() / total).coerceIn(0f, 1f))
                                        }
                                        if (pos != to + 1) throw java.io.IOException("Incomplete chunk")
                                    }
                                }
                                break
                            } catch (e: java.io.IOException) {
                                done.addAndGet(-got)
                                if (++attempt >= 5) throw e
                                delay(1000L * attempt)
                            }
                        }
                    }
                }
            }
            workers.joinAll()
        }
        if (out.length() == 0L) throw java.io.IOException("Empty download")
    }

    /** Size of the remote file from a 1-byte ranged request (-1 if the server will not say). */
    private fun probeSize(url: String): Long = runCatching {
        val req = Request.Builder().url(url).header("User-Agent", Http.uaFor(url)).header("Range", "bytes=0-0").build()
        Http.client.newCall(req).execute().use { r ->
            if (r.code == 206) r.header("Content-Range")?.substringAfter('/')?.toLongOrNull() ?: -1 else -1
        }
    }.getOrDefault(-1L)

    /** Fallback: plain single-connection download. */
    private suspend fun fetchSerial(url: String, out: File, onProgress: (Float) -> Unit) {
        val req = Request.Builder().url(url).header("User-Agent", Http.uaFor(url)).build()
        Http.client.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw java.io.IOException("HTTP ${r.code}")
            val total = r.body!!.contentLength()
            FileOutputStream(out).use { fos ->
                r.body!!.byteStream().use { ins ->
                    val buf = ByteArray(128 * 1024)
                    var pos = 0L
                    while (true) {
                        coroutineContext.ensureActive()
                        val n = ins.read(buf)
                        if (n < 0) break
                        fos.write(buf, 0, n); pos += n
                        if (total > 0) onProgress((pos.toFloat() / total).coerceIn(0f, 1f))
                    }
                }
            }
        }
        if (out.length() == 0L) throw java.io.IOException("Empty download")
    }

    private fun safeName(s: String) = s.replace(Regex("""[\\/:*?"<>|\n\r\t]"""), " ").replace(Regex("\\s+"), " ").trim().take(90)

    @Suppress("DEPRECATION")
    private suspend fun saveToGallery(src: File, name: String, mime: String): Uri = withContext(Dispatchers.IO) {
        val audio = mime.startsWith("audio")
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, (if (audio) Environment.DIRECTORY_MUSIC else Environment.DIRECTORY_MOVIES) + "/NeoTube")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val col = if (audio) MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            else MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val uri = contentResolver.insert(col, values) ?: throw java.io.IOException("Gallery insert failed")
            try {
                contentResolver.openOutputStream(uri)!!.use { os -> FileInputStream(src).use { it.copyTo(os, 256 * 1024) } }
                contentResolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            } catch (e: Exception) {
                contentResolver.delete(uri, null, null)
                throw e
            }
            uri
        } else {
            val dir = File(Environment.getExternalStoragePublicDirectory(
                if (audio) Environment.DIRECTORY_MUSIC else Environment.DIRECTORY_MOVIES), "NeoTube")
            dir.mkdirs()
            val dst = File(dir, name)
            src.copyTo(dst, overwrite = true)
            MediaScannerConnection.scanFile(this@DownloadService, arrayOf(dst.path), arrayOf(mime), null)
            Uri.fromFile(dst)
        }
    }

    private fun openApp(): PendingIntent = PendingIntent.getActivity(
        this, 1, Intent(this, MainActivity::class.java).putExtra("openDownloads", true).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    private fun notif(title: String, pct: Int, indeterminate: Boolean, stage: String = ""): Notification =
        NotificationCompat.Builder(this, CH)
            .setSmallIcon(R.drawable.ic_download)
            .setContentTitle(title)
            .setContentText(if (stage.isEmpty()) "NeoTube" else "$stage · $pct%")
            .setProgress(100, pct, indeterminate)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp())
            .build()

    private fun doneNotif(title: String, uri: Uri, mime: String) {
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val pi = if (uri.scheme == "content") PendingIntent.getActivity(this, uri.hashCode(), view, PendingIntent.FLAG_IMMUTABLE)
        else openApp()
        nm.notify(
            uri.hashCode(),
            NotificationCompat.Builder(this, CH)
                .setSmallIcon(R.drawable.ic_download)
                .setContentTitle("Download complete")
                .setContentText(title)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()
        )
    }

    private fun toast(m: String) {
        android.os.Handler(mainLooper).post { Toast.makeText(this, m, Toast.LENGTH_SHORT).show() }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}
