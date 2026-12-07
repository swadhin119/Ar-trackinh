package com.neotube.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Channel
import com.neotube.app.data.Page
import com.neotube.app.data.Playlist
import com.neotube.app.data.VideoItem
import com.neotube.app.data.YouTubeApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** The four outlined circles of the sketch. */
enum class RailTab(val title: String) {
    HOME("Home"),
    SHORTS("Shorts"),
    MUSIC("Music"),
    LIBRARY("Library"),
}

data class FeedUi(
    val items: List<VideoItem> = emptyList(),
    val next: String? = null,
    val loading: Boolean = false,
    val error: String? = null,
    val loaded: Boolean = false,
) {
    val canLoadMore get() = loaded && next != null && !loading && error == null
}

/** Something that can be listed in a [CollectionScreen]. */
sealed interface Source {
    val key: String
    suspend fun fetch(token: String?): Page

    data class Category(val id: String?) : Source {
        override val key get() = "cat:${id ?: "all"}"
        override suspend fun fetch(token: String?) = YouTubeApi.trending(id, token)
    }
    data object Shorts : Source {
        override val key = "shorts"
        override suspend fun fetch(token: String?) = YouTubeApi.shorts(token)
    }
    /** Songs for a mood / genre / typed query in the Music hub. */
    data class MusicSearch(val query: String) : Source {
        override val key get() = "ms:$query"
        override suspend fun fetch(token: String?) = YouTubeApi.search(query, token, music = true)
    }
    data object Liked : Source {
        override val key = "liked"
        override suspend fun fetch(token: String?) = YouTubeApi.likedVideos(token)
    }
    data class PlaylistSrc(val id: String) : Source {
        override val key get() = "pl:$id"
        override suspend fun fetch(token: String?) = YouTubeApi.playlistVideos(id, token)
    }
    data class ChannelSrc(val id: String) : Source {
        override val key get() = "ch:$id"
        override suspend fun fetch(token: String?) = YouTubeApi.channelVideos(id, token)
    }
}

class HomeViewModel : ViewModel() {
    val feeds = mutableStateMapOf<String, FeedUi>()
    var search by mutableStateOf(FeedUi())
        private set
    var lastQuery by mutableStateOf("")
        private set
    private var searchJob: Job? = null

    // Account data
    var subs by mutableStateOf<List<Channel>>(emptyList())
        private set
    var subsFeed by mutableStateOf(FeedUi())
        private set
    var playlists by mutableStateOf<List<Playlist>>(emptyList())
        private set
    val channelInfo = mutableStateMapOf<String, Channel>()

    fun feed(src: Source) = feeds[src.key] ?: FeedUi()

    fun load(src: Source, refresh: Boolean = false) {
        val cur = feed(src)
        if (cur.loading) return
        if (!refresh && cur.loaded && cur.next == null) return
        val token = if (refresh) null else cur.next
        feeds[src.key] = cur.copy(loading = true, error = null)
        viewModelScope.launch {
            runCatching { src.fetch(token) }
                .onSuccess { p -> feeds[src.key] = merge(if (refresh) FeedUi() else feed(src), p) }
                .onFailure { e -> feeds[src.key] = feed(src).copy(loading = false, error = e.message ?: "Error", loaded = true) }
        }
    }

    private fun merge(old: FeedUi, p: Page): FeedUi {
        val seen = old.items.map { it.id }.toHashSet()
        return FeedUi(old.items + p.items.filter { seen.add(it.id) }, p.nextToken, loading = false, error = null, loaded = true)
    }

    fun loadSubs(refresh: Boolean = false) {
        if (subsFeed.loading || (subsFeed.loaded && !refresh)) return
        subsFeed = subsFeed.copy(loading = true, error = null)
        viewModelScope.launch {
            runCatching {
                val s = YouTubeApi.mySubscriptions()
                subs = s
                YouTubeApi.subscriptionFeed(s)
            }.onSuccess { subsFeed = FeedUi(it.items, null, loading = false, loaded = true) }
                .onFailure { e -> subsFeed = subsFeed.copy(loading = false, loaded = true, error = e.message ?: "Error") }
        }
    }

    fun loadPlaylists() {
        viewModelScope.launch { runCatching { YouTubeApi.myPlaylists() }.onSuccess { playlists = it } }
    }

    fun loadChannel(id: String) {
        if (channelInfo.containsKey(id)) return
        viewModelScope.launch { runCatching { YouTubeApi.channels(listOf(id)).firstOrNull() }.getOrNull()?.let { channelInfo[id] = it } }
    }

    fun search(q: String) {
        val query = q.trim()
        if (query.isEmpty()) return
        if (!AppPrefs.incognito) AppPrefs.addSearch(query)
        lastQuery = query
        searchJob?.cancel()
        search = FeedUi(loading = true)
        searchJob = viewModelScope.launch {
            runCatching { YouTubeApi.search(query, null) }
                .onSuccess { search = merge(FeedUi(), it) }
                .onFailure { e -> search = FeedUi(error = e.message ?: "Error", loaded = true) }
        }
    }

    fun moreSearch() {
        val cur = search
        if (!cur.canLoadMore) return
        search = cur.copy(loading = true)
        searchJob = viewModelScope.launch {
            runCatching { YouTubeApi.search(lastQuery, cur.next) }
                .onSuccess { search = merge(cur, it) }
                .onFailure { e -> search = cur.copy(loading = false, error = e.message) }
        }
    }

    /** After a new API key / login change: reload everything. */
    fun reset() {
        feeds.clear()
        search = FeedUi()
        subsFeed = FeedUi()
        subs = emptyList()
        playlists = emptyList()
    }
}
