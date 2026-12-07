package com.neotube.app.download

import android.content.Context
import android.content.SharedPreferences
import com.neotube.app.data.DownloadOption
import com.neotube.app.data.VideoItem
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONArray
import org.json.JSONObject

/** A finished download that lives in the phone's Gallery / Music app. */
data class DownloadEntry(
    val videoId: String,
    val title: String,
    val channel: String,
    val thumb: String,
    val uri: String,
    val mime: String,
    val size: Long,
    val label: String,
    val time: Long,
) {
    val isAudio get() = mime.startsWith("audio")

    fun toJson(): JSONObject = JSONObject().put("id", videoId).put("title", title).put("channel", channel)
        .put("thumb", thumb).put("uri", uri).put("mime", mime).put("size", size).put("label", label).put("time", time)

    companion object {
        fun fromJson(o: JSONObject) = DownloadEntry(
            o.getString("id"), o.optString("title"), o.optString("channel"), o.optString("thumb"),
            o.getString("uri"), o.optString("mime"), o.optLong("size"), o.optString("label"), o.optLong("time"),
        )
    }
}

data class DownloadTask(
    val key: String,
    val item: VideoItem,
    val option: DownloadOption,
    val progress: Float = 0f,
    val status: String = "Queue mein",
    val failed: Boolean = false,
)

object Downloads {
    private lateinit var sp: SharedPreferences
    val active = MutableStateFlow<List<DownloadTask>>(emptyList())
    val done = MutableStateFlow<List<DownloadEntry>>(emptyList())

    fun init(ctx: Context) {
        sp = ctx.getSharedPreferences("downloads", Context.MODE_PRIVATE)
        done.value = runCatching {
            val a = JSONArray(sp.getString("list", "[]"))
            List(a.length()) { DownloadEntry.fromJson(a.getJSONObject(it)) }
        }.getOrDefault(emptyList())
    }

    private fun persist() {
        sp.edit().putString("list", JSONArray().apply { done.value.forEach { put(it.toJson()) } }.toString()).apply()
    }

    fun add(e: DownloadEntry) { done.update { listOf(e) + it }; persist() }

    fun remove(ctx: Context, e: DownloadEntry) {
        runCatching { ctx.contentResolver.delete(android.net.Uri.parse(e.uri), null, null) }
        runCatching { java.io.File(android.net.Uri.parse(e.uri).path ?: "").takeIf { e.uri.startsWith("file:") }?.delete() }
        done.value = done.value.filter { it.uri != e.uri }
        persist()
    }

    fun update(key: String, f: (DownloadTask) -> DownloadTask) {
        active.update { list -> list.map { if (it.key == key) f(it) else it } }
    }

    fun drop(key: String) { active.update { list -> list.filter { it.key != key } } }
}
