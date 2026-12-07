package com.neotube.app.data

import android.content.Context
import android.content.SharedPreferences
import com.neotube.app.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Settings + small local libraries (history, saved, searches). */
object AppPrefs {
    private lateinit var sp: SharedPreferences

    private val _accent = MutableStateFlow(0)
    val accent: StateFlow<Int> = _accent
    private val _background = MutableStateFlow(0)
    val background: StateFlow<Int> = _background
    private val _history = MutableStateFlow<List<VideoItem>>(emptyList())
    val history: StateFlow<List<VideoItem>> = _history
    private val _saved = MutableStateFlow<List<VideoItem>>(emptyList())
    val saved: StateFlow<List<VideoItem>> = _saved
    private val _searches = MutableStateFlow<List<String>>(emptyList())
    val searches: StateFlow<List<String>> = _searches
    private val _snow = MutableStateFlow(true)
    /** Falling-snow effect over the home screens. */
    val snowFlow: StateFlow<Boolean> = _snow
    private val _apiKeyFlow = MutableStateFlow("")
    val apiKeyFlow: StateFlow<String> = _apiKeyFlow

    fun init(ctx: Context) {
        sp = ctx.getSharedPreferences("neotube", Context.MODE_PRIVATE)
        _accent.value = sp.getInt("accent", 0)
        _background.value = sp.getInt("bg", 0)
        _history.value = VideoItem.listFromJson(sp.getString("history", null))
        _saved.value = VideoItem.listFromJson(sp.getString("saved", null))
        _searches.value = sp.getString("searches", "")!!.split('\n').filter { it.isNotBlank() }
        _apiKeyFlow.value = apiKey
        _snow.value = sp.getBoolean("snow", true)
    }

    var snow: Boolean
        get() = _snow.value
        set(v) { sp.edit().putBoolean("snow", v).apply(); _snow.value = v }

    var apiKey: String
        get() = sp.getString("apiKey", null)?.takeIf { it.isNotBlank() } ?: BuildConfig.YT_API_KEY
        set(v) { sp.edit().putString("apiKey", v.trim()).apply(); _apiKeyFlow.value = apiKey }

    var region: String
        get() = sp.getString("region", "IN")!!
        set(v) = sp.edit().putString("region", v.trim().uppercase().take(2).ifEmpty { "IN" }).apply()

    var backgroundPlay: Boolean
        get() = sp.getBoolean("bgPlay", true)
        set(v) = sp.edit().putBoolean("bgPlay", v).apply()

    var autoPip: Boolean
        get() = sp.getBoolean("autoPip", true)
        set(v) = sp.edit().putBoolean("autoPip", v).apply()

    var autoplay: Boolean
        get() = sp.getBoolean("autoplay", true)
        set(v) = sp.edit().putBoolean("autoplay", v).apply()

    /** Preferred playback height; 0 = best available. */
    var quality: Int
        get() = sp.getInt("quality", 720)
        set(v) = sp.edit().putInt("quality", v).apply()

    /** Incognito: nothing is added to watch history. */
    var incognito: Boolean
        get() = sp.getBoolean("incognito", false)
        set(v) = sp.edit().putBoolean("incognito", v).apply()

    /** Auto-skip sponsor / intro / outro segments (SponsorBlock community data). */
    var sponsorBlock: Boolean
        get() = sp.getBoolean("sponsorBlock", true)
        set(v) = sp.edit().putBoolean("sponsorBlock", v).apply()

    /** Show dislike counts (Return YouTube Dislike). */
    var dislikes: Boolean
        get() = sp.getBoolean("dislikes", true)
        set(v) = sp.edit().putBoolean("dislikes", v).apply()

    fun setAccent(i: Int) { _accent.value = i; sp.edit().putInt("accent", i).apply() }
    fun setBackground(i: Int) { _background.value = i; sp.edit().putInt("bg", i).apply() }

    fun addHistory(v: VideoItem) {
        val l = (listOf(v) + _history.value.filter { it.id != v.id }).take(200)
        _history.value = l
        sp.edit().putString("history", VideoItem.listToJson(l)).apply()
    }

    fun clearHistory() { _history.value = emptyList(); sp.edit().remove("history").apply() }

    fun isSaved(id: String) = _saved.value.any { it.id == id }

    fun toggleSaved(v: VideoItem): Boolean {
        val now = !isSaved(v.id)
        val l = if (now) listOf(v) + _saved.value else _saved.value.filter { it.id != v.id }
        _saved.value = l
        sp.edit().putString("saved", VideoItem.listToJson(l)).apply()
        return now
    }

    fun addSearch(q: String) {
        val l = (listOf(q.trim()) + _searches.value.filter { !it.equals(q.trim(), true) }).take(12)
        _searches.value = l
        sp.edit().putString("searches", l.joinToString("\n")).apply()
    }

    fun clearSearches() { _searches.value = emptyList(); sp.edit().remove("searches").apply() }
}
