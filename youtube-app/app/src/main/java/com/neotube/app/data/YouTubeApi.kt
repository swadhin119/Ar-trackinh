package com.neotube.app.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Request
import org.json.JSONObject

class ApiException(msg: String) : Exception(msg)

/** Thin client for the YouTube Data API v3 (feeds, search, channel avatars). */
object YouTubeApi {
    private const val BASE = "https://www.googleapis.com/youtube/v3/"

    /** Data API category ids used by the left rail. */
    const val CAT_MUSIC = "10"
    const val CAT_GAMING = "20"

    private fun get(path: String, params: Map<String, String?>): JSONObject {
        val key = AppPrefs.apiKey
        if (key.isBlank()) throw ApiException("NO_KEY")
        val url = (BASE + path).toHttpUrl().newBuilder().apply {
            params.forEach { (k, v) -> if (!v.isNullOrEmpty()) addQueryParameter(k, v) }
            addQueryParameter("key", key)
        }.build()
        Http.client.newCall(Request.Builder().url(url).build()).execute().use { r ->
            val body = r.body?.string().orEmpty()
            val json = runCatching { JSONObject(body) }.getOrElse { JSONObject() }
            if (!r.isSuccessful) {
                val err = json.optJSONObject("error")
                val reason = err?.optJSONArray("errors")?.optJSONObject(0)?.optString("reason").orEmpty()
                val msg = when (reason) {
                    "quotaExceeded", "dailyLimitExceeded" -> "API quota khatam ho gaya. Kal try karo ya nayi key daalo."
                    "keyInvalid", "badRequest" -> "API key galat hai. Theme → Settings mein sahi key daalo."
                    else -> err?.optString("message")?.ifEmpty { null } ?: "HTTP ${r.code}"
                }
                throw ApiException(msg)
            }
            return json
        }
    }

    private fun parseVideos(json: JSONObject): List<VideoItem> {
        val arr = json.optJSONArray("items") ?: return emptyList()
        return List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            val sn = o.getJSONObject("snippet")
            val st = o.optJSONObject("statistics")
            val cd = o.optJSONObject("contentDetails")
            VideoItem(
                id = o.getString("id"),
                title = sn.optString("title"),
                channel = sn.optString("channelTitle"),
                channelId = sn.optString("channelId"),
                thumb = bestThumb(sn.optJSONObject("thumbnails")) ?: "https://i.ytimg.com/vi/${o.getString("id")}/hqdefault.jpg",
                duration = Format.isoDuration(cd?.optString("duration")),
                views = st?.optString("viewCount")?.toLongOrNull() ?: -1,
                published = Format.ago(sn.optString("publishedAt")),
                isLive = sn.optString("liveBroadcastContent") == "live",
            )
        }
    }

    private fun bestThumb(t: JSONObject?): String? {
        if (t == null) return null
        for (k in listOf("maxres", "standard", "high", "medium", "default")) {
            t.optJSONObject(k)?.optString("url")?.takeIf { it.isNotEmpty() }?.let { return it }
        }
        return null
    }

    /** Adds channel avatars to a list (one extra cheap request). */
    private fun withAvatars(list: List<VideoItem>): List<VideoItem> {
        val ids = list.map { it.channelId }.filter { it.isNotEmpty() }.distinct().take(50)
        if (ids.isEmpty()) return list
        val map = runCatching {
            val json = get("channels", mapOf("part" to "snippet", "id" to ids.joinToString(","), "maxResults" to "50"))
            val arr = json.optJSONArray("items")
            buildMap {
                if (arr != null) for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    val th = o.getJSONObject("snippet").optJSONObject("thumbnails")
                    val u = th?.optJSONObject("default")?.optString("url") ?: th?.optJSONObject("medium")?.optString("url")
                    if (u != null) put(o.getString("id"), u)
                }
            }
        }.getOrDefault(emptyMap())
        return list.map { it.copy(channelAvatar = map[it.channelId]) }
    }

    suspend fun trending(category: String?, pageToken: String?): Page = withContext(Dispatchers.IO) {
        val json = get(
            "videos", mapOf(
                "part" to "snippet,contentDetails,statistics",
                "chart" to "mostPopular",
                "regionCode" to AppPrefs.region,
                "videoCategoryId" to category,
                "maxResults" to "20",
                "pageToken" to pageToken,
            )
        )
        Page(withAvatars(parseVideos(json)), json.optString("nextPageToken").ifEmpty { null })
    }

    suspend fun search(query: String, pageToken: String?): Page = withContext(Dispatchers.IO) {
        val s = get(
            "search", mapOf(
                "part" to "snippet", "type" to "video", "q" to query, "maxResults" to "20",
                "regionCode" to AppPrefs.region, "pageToken" to pageToken, "safeSearch" to "none",
            )
        )
        val ids = buildList {
            val arr = s.optJSONArray("items")
            if (arr != null) for (i in 0 until arr.length()) {
                arr.getJSONObject(i).optJSONObject("id")?.optString("videoId")?.takeIf { it.isNotEmpty() }?.let { add(it) }
            }
        }
        val items = if (ids.isEmpty()) emptyList() else {
            val v = get("videos", mapOf("part" to "snippet,contentDetails,statistics", "id" to ids.joinToString(",")))
            val byId = parseVideos(v).associateBy { it.id }
            ids.mapNotNull { byId[it] }
        }
        Page(withAvatars(items), s.optString("nextPageToken").ifEmpty { null })
    }

    /** Fetch full card data for a single id (used for links opened from outside). */
    suspend fun video(id: String): VideoItem? = withContext(Dispatchers.IO) {
        runCatching {
            parseVideos(get("videos", mapOf("part" to "snippet,contentDetails,statistics", "id" to id))).firstOrNull()
        }.getOrNull()
    }
}
