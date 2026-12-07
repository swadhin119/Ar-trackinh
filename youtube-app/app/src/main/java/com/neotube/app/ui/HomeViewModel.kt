package com.neotube.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Page
import com.neotube.app.data.YouTubeApi
import com.neotube.app.data.VideoItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

enum class RailTab(val title: String, val category: String?) {
    TRENDING("Trending", null),
    MUSIC("Music", YouTubeApi.CAT_MUSIC),
    GAMING("Gaming", YouTubeApi.CAT_GAMING),
    LIBRARY("Library", null),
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

class HomeViewModel : ViewModel() {
    val feeds = mutableStateMapOf<RailTab, FeedUi>()
    var search by mutableStateOf(FeedUi())
        private set
    var lastQuery by mutableStateOf("")
        private set
    private var searchJob: Job? = null

    fun feed(tab: RailTab) = feeds[tab] ?: FeedUi()

    fun load(tab: RailTab, refresh: Boolean = false) {
        if (tab == RailTab.LIBRARY) return
        val cur = feed(tab)
        if (cur.loading) return
        if (!refresh && cur.loaded && cur.next == null) return
        val token = if (refresh) null else cur.next
        feeds[tab] = cur.copy(loading = true, error = null)
        viewModelScope.launch {
            runCatching { YouTubeApi.trending(tab.category, token) }
                .onSuccess { p -> feeds[tab] = merge(if (refresh) FeedUi() else feed(tab), p) }
                .onFailure { e -> feeds[tab] = feed(tab).copy(loading = false, error = e.message ?: "Error", loaded = true) }
        }
    }

    private fun merge(old: FeedUi, p: Page): FeedUi {
        val seen = old.items.map { it.id }.toHashSet()
        return FeedUi(old.items + p.items.filter { seen.add(it.id) }, p.nextToken, loading = false, error = null, loaded = true)
    }

    fun search(q: String) {
        val query = q.trim()
        if (query.isEmpty()) return
        AppPrefs.addSearch(query)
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

    /** After the user enters a new API key: reload everything. */
    fun reset() {
        feeds.clear()
        search = FeedUi()
    }
}
