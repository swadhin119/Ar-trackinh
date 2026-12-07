package com.neotube.app.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject

class ApiException(msg: String) : Exception(msg)

data class Channel(val id: String, val title: String, val avatar: String?, val subscribers: Long = -1, val banner: String? = null, val videoCount: Long = -1)
data class Playlist(val id: String, val title: String, val thumb: String?, val count: Int)
data class Comment(val author: String, val avatar: String?, val text: String, val likes: Long, val ago: String, val replies: Int)

/** Data API v3 category ids for the swipeable chips on Home. */
data class Category(val title: String, val id: String?)

val CATEGORIES = listOf(
    Category("All", null), Category("Music", "10"), Category("Gaming", "20"), Category("Entertainment", "24"),
    Category("Comedy", "23"), Category("Sports", "17"), Category("News", "25"), Category("Tech", "28"),
    Category("Education", "27"), Category("Film", "1"),
)

/** Thin client for the YouTube Data API v3 (feeds, search, account features). */
object YouTubeApi {
    private const val BASE = "https://www.googleapis.com/youtube/v3/"

    const val CAT_MUSIC = "10"
    const val CAT_GAMING = "20"

    private suspend fun call(
        method: String,
        path: String,
        params: Map<String, String?>,
        body: JSONObject? = null,
        auth: Boolean = false,
    ): JSONObject = withContext(Dispatchers.IO) {
        val token = if (auth) Account.token() ?: throw ApiException("LOGIN") else null
        val key = AppPrefs.apiKey
        if (token == null && key.isBlank()) throw ApiException("NO_KEY")
        val url = (BASE + path).toHttpUrl().newBuilder().apply {
            params.forEach { (k, v) -> if (!v.isNullOrEmpty()) addQueryParameter(k, v) }
            if (key.isNotBlank()) addQueryParameter("key", key)
        }.build()
        val rb = when {
            body != null -> body.toString().toRequestBody("application/json".toMediaType())
            method == "POST" -> ByteArray(0).toRequestBody(null)
            else -> null
        }
        val req = Request.Builder().url(url).method(method, rb).apply {
            if (token != null) header("Authorization", "Bearer $token")
        }.build()
        Http.client.newCall(req).execute().use { r ->
            val text = r.body?.string().orEmpty()
            val json = runCatching { JSONObject(text) }.getOrElse { JSONObject() }
            if (!r.isSuccessful) {
                if (r.code == 401 && auth) Account.invalidate()
                val err = json.optJSONObject("error")
                val reason = err?.optJSONArray("errors")?.optJSONObject(0)?.optString("reason").orEmpty()
                val msg = when (reason) {
                    "quotaExceeded", "dailyLimitExceeded" -> "API quota khatam ho gaya. Kal try karo ya nayi key daalo."
                    "keyInvalid" -> "API key galat hai. Theme → Settings mein sahi key daalo."
                    "commentsDisabled" -> "Is video pe comments band hain"
                    "subscriptionDuplicate" -> "Pehle se subscribed"
                    "chartNotFound", "notFound" -> "Is category mein abhi kuch nahi hai"
                    "insufficientPermissions", "forbidden" -> "Permission nahi mili. Logout karke dobara login karo."
                    else -> if (r.code == 401) "Login expire ho gaya. Dobara login karo." else err?.optString("message")?.ifEmpty { null } ?: "HTTP ${r.code}"
                }
                throw ApiException(msg)
            }
            json
        }
    }

    private suspend fun get(path: String, params: Map<String, String?>) = call("GET", path, params, auth = false)
    suspend fun authed(path: String, params: Map<String, String?>) = call("GET", path, params, auth = true)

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

    private suspend fun withAvatars(list: List<VideoItem>): List<VideoItem> {
        val ids = list.map { it.channelId }.filter { it.isNotEmpty() }.distinct().take(50)
        if (ids.isEmpty()) return list
        val map = runCatching { channels(ids).associate { it.id to it.avatar } }.getOrDefault(emptyMap())
        return list.map { it.copy(channelAvatar = map[it.channelId] ?: it.channelAvatar) }
    }

    /** Full video data for ids, keeping the given order. */
    private suspend fun videosById(ids: List<String>): List<VideoItem> {
        if (ids.isEmpty()) return emptyList()
        val out = mutableListOf<VideoItem>()
        ids.chunked(50).forEach { chunk ->
            val byId = parseVideos(get("videos", mapOf("part" to "snippet,contentDetails,statistics", "id" to chunk.joinToString(",")))).associateBy { it.id }
            chunk.mapNotNullTo(out) { byId[it] }
        }
        return out
    }

    suspend fun channels(ids: List<String>): List<Channel> {
        if (ids.isEmpty()) return emptyList()
        val json = get("channels", mapOf("part" to "snippet,statistics,brandingSettings", "id" to ids.take(50).joinToString(","), "maxResults" to "50"))
        val arr = json.optJSONArray("items") ?: return emptyList()
        return List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            val sn = o.getJSONObject("snippet")
            val th = sn.optJSONObject("thumbnails")
            Channel(
                id = o.getString("id"),
                title = sn.optString("title"),
                avatar = th?.optJSONObject("medium")?.optString("url") ?: th?.optJSONObject("default")?.optString("url"),
                subscribers = o.optJSONObject("statistics")?.optString("subscriberCount")?.toLongOrNull() ?: -1,
                banner = o.optJSONObject("brandingSettings")?.optJSONObject("image")?.optString("bannerExternalUrl")?.ifEmpty { null },
                videoCount = o.optJSONObject("statistics")?.optString("videoCount")?.toLongOrNull() ?: -1,
            )
        }
    }

    suspend fun trending(category: String?, pageToken: String?): Page {
        val json = get(
            "videos", mapOf(
                "part" to "snippet,contentDetails,statistics", "chart" to "mostPopular",
                "regionCode" to AppPrefs.region, "videoCategoryId" to category,
                "maxResults" to "20", "pageToken" to pageToken,
            )
        )
        return Page(withAvatars(parseVideos(json)), json.optString("nextPageToken").ifEmpty { null })
    }

    suspend fun search(query: String, pageToken: String?, shorts: Boolean = false, music: Boolean = false): Page {
        val s = get(
            "search", mapOf(
                "part" to "snippet", "type" to "video", "q" to query, "maxResults" to if (shorts) "25" else "20",
                "regionCode" to AppPrefs.region, "pageToken" to pageToken,
                "videoDuration" to if (shorts) "short" else null,
                "videoCategoryId" to if (music) CAT_MUSIC else null,
            )
        )
        val ids = buildList {
            val arr = s.optJSONArray("items")
            if (arr != null) for (i in 0 until arr.length()) {
                arr.getJSONObject(i).optJSONObject("id")?.optString("videoId")?.takeIf { it.isNotEmpty() }?.let { add(it) }
            }
        }
        return Page(withAvatars(videosById(ids)), s.optString("nextPageToken").ifEmpty { null })
    }

    /** Vertical "Shorts" feed for the slide screen. */
    suspend fun shorts(pageToken: String?): Page {
        val p = search("#shorts", pageToken, shorts = true)
        return p.copy(items = p.items.filter { !it.isLive })
    }

    suspend fun video(id: String): VideoItem? = runCatching { videosById(listOf(id)).firstOrNull() }.getOrNull()

    /** Uploads of a channel, newest first (uploads playlist = "UU" + channel id without "UC"). */
    suspend fun channelVideos(channelId: String, pageToken: String?): Page =
        playlistVideos("UU" + channelId.removePrefix("UC"), pageToken, auth = false)

    suspend fun playlistVideos(playlistId: String, pageToken: String?, auth: Boolean = true): Page {
        val p = call(
            "GET", "playlistItems",
            mapOf("part" to "contentDetails", "playlistId" to playlistId, "maxResults" to "25", "pageToken" to pageToken),
            auth = auth && Account.signedIn,
        )
        val arr = p.optJSONArray("items")
        val ids = buildList {
            if (arr != null) for (i in 0 until arr.length()) {
                arr.getJSONObject(i).optJSONObject("contentDetails")?.optString("videoId")?.takeIf { it.isNotEmpty() }?.let { add(it) }
            }
        }
        return Page(withAvatars(videosById(ids)), p.optString("nextPageToken").ifEmpty { null })
    }

    // ---------- Account (OAuth) ----------

    suspend fun mySubscriptions(): List<Channel> {
        val out = mutableListOf<Channel>()
        var token: String? = null
        do {
            val j = authed("subscriptions", mapOf("part" to "snippet", "mine" to "true", "maxResults" to "50", "order" to "relevance", "pageToken" to token))
            val arr = j.optJSONArray("items")
            if (arr != null) for (i in 0 until arr.length()) {
                val sn = arr.getJSONObject(i).getJSONObject("snippet")
                val id = sn.optJSONObject("resourceId")?.optString("channelId") ?: continue
                out += Channel(id, sn.optString("title"), sn.optJSONObject("thumbnails")?.optJSONObject("default")?.optString("url"))
            }
            token = j.optString("nextPageToken").ifEmpty { null }
        } while (token != null && out.size < 150)
        return out
    }

    /** Latest uploads from the first [maxChannels] subscriptions, merged and sorted by date. */
    suspend fun subscriptionFeed(subs: List<Channel>, maxChannels: Int = 25): Page = coroutineScope {
        val lists = subs.take(maxChannels).map { ch ->
            async {
                runCatching {
                    val p = get("playlistItems", mapOf("part" to "contentDetails", "playlistId" to "UU" + ch.id.removePrefix("UC"), "maxResults" to "4"))
                    val arr = p.optJSONArray("items")
                    buildList {
                        if (arr != null) for (i in 0 until arr.length()) {
                            val cd = arr.getJSONObject(i).optJSONObject("contentDetails") ?: continue
                            add(cd.optString("videoId") to cd.optString("videoPublishedAt"))
                        }
                    }
                }.getOrDefault(emptyList())
            }
        }.awaitAll().flatten()
        val ordered = lists.filter { it.first.isNotEmpty() }.sortedByDescending { it.second }.map { it.first }.distinct().take(60)
        val avatars = subs.associate { it.id to it.avatar }
        Page(videosById(ordered).map { it.copy(channelAvatar = avatars[it.channelId]) }, null)
    }

    suspend fun likedVideos(pageToken: String?): Page {
        val j = authed("videos", mapOf("part" to "snippet,contentDetails,statistics", "myRating" to "like", "maxResults" to "25", "pageToken" to pageToken))
        return Page(withAvatars(parseVideos(j)), j.optString("nextPageToken").ifEmpty { null })
    }

    suspend fun myPlaylists(): List<Playlist> {
        val j = authed("playlists", mapOf("part" to "snippet,contentDetails", "mine" to "true", "maxResults" to "50"))
        val arr = j.optJSONArray("items") ?: return emptyList()
        return List(arr.length()) { i ->
            val o = arr.getJSONObject(i)
            val sn = o.getJSONObject("snippet")
            Playlist(o.getString("id"), sn.optString("title"), bestThumb(sn.optJSONObject("thumbnails")), o.optJSONObject("contentDetails")?.optInt("itemCount") ?: 0)
        }
    }

    suspend fun addToPlaylist(playlistId: String, videoId: String) {
        call(
            "POST", "playlistItems", mapOf("part" to "snippet"),
            JSONObject().put("snippet", JSONObject().put("playlistId", playlistId).put("resourceId", JSONObject().put("kind", "youtube#video").put("videoId", videoId))),
            auth = true,
        )
    }

    /** "like", "dislike" or "none". */
    suspend fun myRating(videoId: String): String {
        val j = authed("videos/getRating", mapOf("id" to videoId))
        return j.optJSONArray("items")?.optJSONObject(0)?.optString("rating") ?: "none"
    }

    suspend fun rate(videoId: String, rating: String) { call("POST", "videos/rate", mapOf("id" to videoId, "rating" to rating), auth = true) }

    /** Subscription id if subscribed, else null. */
    suspend fun subscriptionId(channelId: String): String? {
        val j = authed("subscriptions", mapOf("part" to "id", "mine" to "true", "forChannelId" to channelId))
        return j.optJSONArray("items")?.optJSONObject(0)?.optString("id")
    }

    suspend fun subscribe(channelId: String): String? {
        val j = call(
            "POST", "subscriptions", mapOf("part" to "snippet"),
            JSONObject().put("snippet", JSONObject().put("resourceId", JSONObject().put("kind", "youtube#channel").put("channelId", channelId))),
            auth = true,
        )
        return j.optString("id").ifEmpty { null }
    }

    suspend fun unsubscribe(subscriptionId: String) { call("DELETE", "subscriptions", mapOf("id" to subscriptionId), auth = true) }

    suspend fun comments(videoId: String, order: String, pageToken: String?): Pair<List<Comment>, String?> {
        val j = get(
            "commentThreads", mapOf(
                "part" to "snippet", "videoId" to videoId, "maxResults" to "40", "order" to order,
                "textFormat" to "plainText", "pageToken" to pageToken,
            )
        )
        val arr = j.optJSONArray("items")
        val list = buildList {
            if (arr != null) for (i in 0 until arr.length()) {
                val sn = arr.getJSONObject(i).getJSONObject("snippet")
                val top = sn.getJSONObject("topLevelComment").getJSONObject("snippet")
                add(
                    Comment(
                        top.optString("authorDisplayName"), top.optString("authorProfileImageUrl").ifEmpty { null },
                        top.optString("textDisplay"), top.optLong("likeCount"), Format.ago(top.optString("publishedAt")),
                        sn.optInt("totalReplyCount"),
                    )
                )
            }
        }
        return list to j.optString("nextPageToken").ifEmpty { null }
    }
}
