package com.neotube.app.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject

data class SkipSegment(val startMs: Long, val endMs: Long, val category: String) {
    val label get() = when (category) {
        "sponsor" -> "Sponsor"
        "selfpromo" -> "Self-promo"
        "interaction" -> "Subscribe reminder"
        "intro" -> "Intro"
        "outro" -> "Outro"
        "music_offtopic" -> "Non-music part"
        else -> category
    }
}

data class Votes(val likes: Long, val dislikes: Long)

data class Chapter(val startMs: Long, val title: String)

/** Community extras: SponsorBlock segments, Return YouTube Dislike counts, description chapters. */
object Extras {
    private fun getJson(url: String): String? = runCatching {
        Http.client.newCall(Request.Builder().url(url).header("User-Agent", "NeoTube/2.0").build()).execute().use { r ->
            if (r.isSuccessful) r.body?.string() else null
        }
    }.getOrNull()

    suspend fun skipSegments(videoId: String): List<SkipSegment> = withContext(Dispatchers.IO) {
        val url = "https://sponsor.ajay.app/api/skipSegments".toHttpUrl().newBuilder()
            .addQueryParameter("videoID", videoId)
            .addQueryParameter("categories", """["sponsor","selfpromo","interaction","intro","outro","music_offtopic"]""")
            .build().toString()
        val body = getJson(url) ?: return@withContext emptyList()
        runCatching {
            val a = JSONArray(body)
            List(a.length()) { i ->
                val o = a.getJSONObject(i)
                val seg = o.getJSONArray("segment")
                SkipSegment((seg.getDouble(0) * 1000).toLong(), (seg.getDouble(1) * 1000).toLong(), o.optString("category"))
            }.filter { it.endMs - it.startMs > 1000 }.sortedBy { it.startMs }
        }.getOrDefault(emptyList())
    }

    suspend fun votes(videoId: String): Votes? = withContext(Dispatchers.IO) {
        val body = getJson("https://returnyoutubedislikeapi.com/votes?videoId=$videoId") ?: return@withContext null
        runCatching { JSONObject(body).let { Votes(it.optLong("likes"), it.optLong("dislikes")) } }.getOrNull()
    }

    private val chapterLine = Regex("""^\s*[\[(]?((?:\d{1,2}:)?\d{1,2}:\d{2})[\])]?\s*[-–—:|.]?\s*(.+?)\s*$""")

    /** YouTube-style chapters: description lines starting with a timestamp, first one at 0:00. */
    fun chapters(description: String): List<Chapter> {
        val list = description.lines().mapNotNull { line ->
            val m = chapterLine.find(line) ?: return@mapNotNull null
            val parts = m.groupValues[1].split(':').map { it.toLong() }
            val sec = parts.fold(0L) { acc, v -> acc * 60 + v }
            Chapter(sec * 1000, m.groupValues[2].trim().trimStart('-', '–', ':', ' '))
        }.distinctBy { it.startMs }.sortedBy { it.startMs }
        return if (list.size >= 2 && list.first().startMs == 0L) list else emptyList()
    }
}
