package com.neotube.app.data

import org.json.JSONArray
import org.json.JSONObject

/** One video card anywhere in the app (feed, search, related, history). */
data class VideoItem(
    val id: String,
    val title: String,
    val channel: String = "",
    val channelId: String = "",
    val thumb: String = "https://i.ytimg.com/vi/$id/hqdefault.jpg",
    val duration: String = "",
    val views: Long = -1,
    val published: String = "",
    val channelAvatar: String? = null,
    val isLive: Boolean = false,
) {
    val url: String get() = "https://www.youtube.com/watch?v=$id"

    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("channel", channel).put("channelId", channelId)
        .put("thumb", thumb).put("duration", duration).put("views", views).put("published", published)
        .put("avatar", channelAvatar ?: "").put("live", isLive)

    companion object {
        fun fromJson(o: JSONObject) = VideoItem(
            id = o.getString("id"),
            title = o.optString("title"),
            channel = o.optString("channel"),
            channelId = o.optString("channelId"),
            thumb = o.optString("thumb").ifEmpty { "https://i.ytimg.com/vi/${o.getString("id")}/hqdefault.jpg" },
            duration = o.optString("duration"),
            views = o.optLong("views", -1),
            published = o.optString("published"),
            channelAvatar = o.optString("avatar").ifEmpty { null },
            isLive = o.optBoolean("live"),
        )

        fun listToJson(list: List<VideoItem>): String = JSONArray().apply { list.forEach { put(it.toJson()) } }.toString()
        fun listFromJson(s: String?): List<VideoItem> {
            if (s.isNullOrEmpty()) return emptyList()
            return runCatching {
                val a = JSONArray(s)
                List(a.length()) { fromJson(a.getJSONObject(it)) }
            }.getOrDefault(emptyList())
        }
    }
}

data class Page(val items: List<VideoItem>, val nextToken: String?)

object Format {
    fun views(n: Long): String = when {
        n < 0 -> ""
        n >= 1_000_000_000 -> String.format("%.1fB views", n / 1e9)
        n >= 1_000_000 -> String.format("%.1fM views", n / 1e6)
        n >= 1_000 -> String.format("%.1fK views", n / 1e3)
        else -> "$n views"
    }.replace(".0", "")

    fun count(n: Long): String = views(n).removeSuffix(" views")

    fun time(ms: Long): String {
        if (ms < 0) return "0:00"
        val s = ms / 1000
        val h = s / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return if (h > 0) String.format("%d:%02d:%02d", h, m, sec) else String.format("%d:%02d", m, sec)
    }

    /** ISO-8601 duration from the Data API (PT1H2M3S) -> 1:02:03 */
    fun isoDuration(iso: String?): String {
        if (iso.isNullOrEmpty()) return ""
        val r = Regex("""P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?""").find(iso) ?: return ""
        val (d, h, m, s) = r.destructured
        val total = (d.toLongOrNull() ?: 0) * 86400 + (h.toLongOrNull() ?: 0) * 3600 +
            (m.toLongOrNull() ?: 0) * 60 + (s.toLongOrNull() ?: 0)
        return if (total == 0L) "" else time(total * 1000)
    }

    fun ago(isoDate: String?): String {
        if (isoDate.isNullOrEmpty()) return ""
        return runCatching {
            val then = java.time.Instant.parse(isoDate).toEpochMilli()
            val d = (System.currentTimeMillis() - then) / 1000
            when {
                d < 60 -> "just now"
                d < 3600 -> "${d / 60} min ago"
                d < 86400 -> "${d / 3600} hours ago"
                d < 86400 * 30 -> "${d / 86400} days ago"
                d < 86400 * 365 -> "${d / (86400 * 30)} months ago"
                else -> "${d / (86400 * 365)} years ago"
            }.replace(Regex("^1 (\\w+)s ago")) { "1 ${it.groupValues[1]} ago" }
        }.getOrDefault("")
    }

    fun bytes(b: Long): String = when {
        b <= 0 -> ""
        b >= 1L shl 30 -> String.format("%.2f GB", b / (1L shl 30).toDouble())
        b >= 1L shl 20 -> String.format("%.1f MB", b / (1L shl 20).toDouble())
        else -> String.format("%d KB", b / 1024)
    }

    private val idPatterns = listOf(
        Regex("""[?&]v=([A-Za-z0-9_-]{11})"""),
        Regex("""youtu\.be/([A-Za-z0-9_-]{11})"""),
        Regex("""/(?:shorts|embed|live|v)/([A-Za-z0-9_-]{11})"""),
    )

    /** Extracts the 11-char video id from any YouTube link (or a bare id). */
    fun videoId(text: String?): String? {
        if (text.isNullOrBlank()) return null
        val t = text.trim()
        if (Regex("^[A-Za-z0-9_-]{11}$").matches(t)) return t
        for (p in idPatterns) p.find(t)?.let { return it.groupValues[1] }
        return null
    }
}
