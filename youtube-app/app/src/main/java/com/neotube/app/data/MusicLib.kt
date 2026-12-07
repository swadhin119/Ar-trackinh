package com.neotube.app.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONArray
import org.json.JSONObject

data class LocalPlaylist(val id: String, val name: String, val items: List<VideoItem>)

/** On-device music library: liked songs, recently played, own playlists, sound settings. */
object MusicLib {
    private lateinit var sp: SharedPreferences

    private val _liked = MutableStateFlow<List<VideoItem>>(emptyList())
    val liked: StateFlow<List<VideoItem>> = _liked
    private val _recent = MutableStateFlow<List<VideoItem>>(emptyList())
    val recent: StateFlow<List<VideoItem>> = _recent
    private val _playlists = MutableStateFlow<List<LocalPlaylist>>(emptyList())
    val playlists: StateFlow<List<LocalPlaylist>> = _playlists

    fun init(ctx: Context) {
        sp = ctx.getSharedPreferences("music", Context.MODE_PRIVATE)
        _liked.value = VideoItem.listFromJson(sp.getString("liked", null))
        _recent.value = VideoItem.listFromJson(sp.getString("recent", null))
        _playlists.value = runCatching {
            val a = JSONArray(sp.getString("playlists", "[]"))
            List(a.length()) { i ->
                val o = a.getJSONObject(i)
                LocalPlaylist(o.getString("id"), o.getString("name"), VideoItem.listFromJson(o.optString("items")))
            }
        }.getOrDefault(emptyList())
    }

    /** Songs from the Music hub play as audio by default (saves data + battery). */
    var audioOnly: Boolean
        get() = sp.getBoolean("audioOnly", true)
        set(v) = sp.edit().putBoolean("audioOnly", v).apply()

    fun isLiked(id: String) = _liked.value.any { it.id == id }

    fun toggleLike(v: VideoItem): Boolean {
        val now = !isLiked(v.id)
        _liked.update { if (now) listOf(v) + it else it.filter { x -> x.id != v.id } }
        sp.edit().putString("liked", VideoItem.listToJson(_liked.value)).apply()
        return now
    }

    fun addRecent(v: VideoItem) {
        _recent.update { (listOf(v) + it.filter { x -> x.id != v.id }).take(100) }
        sp.edit().putString("recent", VideoItem.listToJson(_recent.value)).apply()
    }

    fun clearRecent() { _recent.value = emptyList(); sp.edit().remove("recent").apply() }

    private fun savePlaylists() {
        sp.edit().putString("playlists", JSONArray().apply {
            _playlists.value.forEach { put(JSONObject().put("id", it.id).put("name", it.name).put("items", VideoItem.listToJson(it.items))) }
        }.toString()).apply()
    }

    fun createPlaylist(name: String, first: VideoItem? = null): LocalPlaylist {
        val p = LocalPlaylist(System.currentTimeMillis().toString(), name.trim().ifEmpty { "My playlist" }, listOfNotNull(first))
        _playlists.update { it + p }
        savePlaylists()
        return p
    }

    fun addTo(id: String, v: VideoItem) {
        _playlists.update { l -> l.map { if (it.id == id && it.items.none { x -> x.id == v.id }) it.copy(items = it.items + v) else it } }
        savePlaylists()
    }

    fun removeFrom(id: String, videoId: String) {
        _playlists.update { l -> l.map { if (it.id == id) it.copy(items = it.items.filter { x -> x.id != videoId }) else it } }
        savePlaylists()
    }

    fun rename(id: String, name: String) {
        _playlists.update { l -> l.map { if (it.id == id) it.copy(name = name) else it } }
        savePlaylists()
    }

    fun delete(id: String) { _playlists.update { l -> l.filter { it.id != id } }; savePlaylists() }

    fun playlist(id: String) = _playlists.value.firstOrNull { it.id == id }

    // Sound settings (equalizer)
    var fxEnabled: Boolean
        get() = sp.getBoolean("fxOn", false)
        set(v) = sp.edit().putBoolean("fxOn", v).apply()
    var eqPreset: Int
        get() = sp.getInt("eqPreset", -1)
        set(v) = sp.edit().putInt("eqPreset", v).apply()
    var eqBands: String
        get() = sp.getString("eqBands", "") ?: ""
        set(v) = sp.edit().putString("eqBands", v).apply()
    var bass: Int
        get() = sp.getInt("bass", 0)
        set(v) = sp.edit().putInt("bass", v).apply()
    var virtualizer: Int
        get() = sp.getInt("virt", 0)
        set(v) = sp.edit().putInt("virt", v).apply()
}
