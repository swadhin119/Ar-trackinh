package com.neotube.app.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs

data class LyricLine(val ms: Long, val text: String)
data class Lyrics(val synced: List<LyricLine>, val plain: String?)

/** Free synced lyrics from lrclib.net (no key needed). */
object LyricsApi {
    private val cache = HashMap<String, Lyrics?>()

    private val junk = Regex(
        """(?i)\b(official\s+(music\s+)?video|official\s+audio|full\s+video|full\s+song|lyrical(\s+video)?|lyric(s)?\s+video|lyrics|video\s+song|audio\s+song|title\s+(track|song)|4k|hd|hq|mv|visualizer|remastered)\b"""
    )

    /** "Arijit Singh - Tum Hi Ho (Official Video) | Aashiqui 2" -> (Tum Hi Ho, Arijit Singh) */
    fun clean(title: String, channel: String): Pair<String, String> {
        var t = title.replace(Regex("""[(\[{].*?[)\]}]"""), " ")
        t = t.split('|', '｜', '•').first()
        var artist = channel.replace(Regex("""(?i)\s*-\s*topic$|vevo$|official$|\bmusic$"""), "").trim()
        if (t.contains(" - ")) {
            val (a, b) = t.split(" - ", limit = 2)
            artist = a.trim(); t = b
        }
        t = t.replace(junk, " ").replace(Regex("""(?i)\b(ft|feat)\.?\s.*$"""), " ")
        return t.replace(Regex("\\s+"), " ").trim(' ', '-', ':', ',') to artist
    }

    private fun parseLrc(s: String): List<LyricLine> = s.lines().mapNotNull { line ->
        val m = Regex("""^\[(\d+):(\d+(?:\.\d+)?)]\s*(.*)$""").find(line.trim()) ?: return@mapNotNull null
        val ms = m.groupValues[1].toLong() * 60_000 + (m.groupValues[2].toDouble() * 1000).toLong()
        LyricLine(ms, m.groupValues[3])
    }

    private fun fetch(url: String): String? = runCatching {
        Http.client.newCall(Request.Builder().url(url).header("User-Agent", "NeoTube/3.0 (Android)").build()).execute().use { r ->
            if (r.isSuccessful) r.body?.string() else null
        }
    }.getOrNull()

    suspend fun find(id: String, title: String, channel: String, durationSec: Long): Lyrics? = withContext(Dispatchers.IO) {
        cache[id]?.let { return@withContext it }
        val (track, artist) = clean(title, channel)
        if (track.isBlank()) return@withContext null
        val urls = listOf(
            "https://lrclib.net/api/search".toHttpUrl().newBuilder().addQueryParameter("track_name", track).addQueryParameter("artist_name", artist).build(),
            "https://lrclib.net/api/search".toHttpUrl().newBuilder().addQueryParameter("q", "$track $artist").build(),
            "https://lrclib.net/api/search".toHttpUrl().newBuilder().addQueryParameter("q", track).build(),
        )
        var best: JSONObject? = null
        for (u in urls) {
            val arr = fetch(u.toString())?.let { runCatching { JSONArray(it) }.getOrNull() } ?: continue
            val all = List(arr.length()) { arr.getJSONObject(it) }.filter { !it.optBoolean("instrumental") }
            fun score(o: JSONObject): Double {
                val d = o.optDouble("duration", 0.0)
                val durOk = durationSec <= 0 || abs(d - durationSec) < 6
                return (if (!o.isNull("syncedLyrics")) 2.0 else 0.0) + (if (durOk) 1.5 else 0.0)
            }
            best = all.maxByOrNull { score(it) }
            if (best != null && score(best) >= 2.0) break
        }
        val res = best?.let {
            val synced = if (it.isNull("syncedLyrics")) emptyList() else parseLrc(it.optString("syncedLyrics"))
            val plain = if (it.isNull("plainLyrics")) null else it.optString("plainLyrics")
            if (synced.isEmpty() && plain.isNullOrBlank()) null else Lyrics(synced, plain)
        }
        cache[id] = res
        res
    }
}
