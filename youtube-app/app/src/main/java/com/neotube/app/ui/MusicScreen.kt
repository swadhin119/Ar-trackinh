package com.neotube.app.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyHorizontalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Radio
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.MusicLib
import com.neotube.app.data.VideoItem
import com.neotube.app.player.Playback
import java.util.Calendar

/** Mood / genre chips → search queries for the Data API (music category). */
private val MOODS = listOf(
    "Bollywood hits" to "latest bollywood hit songs",
    "Romantic" to "romantic hindi songs",
    "Punjabi" to "new punjabi songs",
    "Lo-fi" to "hindi lofi songs slowed reverb",
    "Party" to "party dance songs",
    "Workout" to "workout gym songs",
    "Sad" to "sad hindi songs",
    "Devotional" to "bhakti devotional songs",
    "90s" to "90s bollywood hit songs",
    "English pop" to "english pop hits",
    "Indie" to "indian indie songs",
    "Chill" to "chill songs",
)

/** Animated "aurora" glow used behind headers. */
@Composable
fun Aurora(modifier: Modifier, a: Color, b: Color) {
    val t = rememberInfiniteTransition(label = "aurora")
    val p by t.animateFloat(0f, 1f, infiniteRepeatable(tween(9000, easing = LinearEasing), RepeatMode.Reverse), label = "p")
    Canvas(modifier) {
        drawCircle(Brush.radialGradient(listOf(a.copy(alpha = 0.55f), Color.Transparent), center = Offset(size.width * (0.15f + 0.5f * p), size.height * 0.2f), radius = size.width * 0.7f), radius = size.width * 0.7f, center = Offset(size.width * (0.15f + 0.5f * p), size.height * 0.2f))
        drawCircle(Brush.radialGradient(listOf(b.copy(alpha = 0.45f), Color.Transparent), center = Offset(size.width * (0.9f - 0.4f * p), size.height * 0.55f), radius = size.width * 0.6f), radius = size.width * 0.6f, center = Offset(size.width * (0.9f - 0.4f * p), size.height * 0.55f))
    }
}

private fun greeting(): String = when (Calendar.getInstance().get(Calendar.HOUR_OF_DAY)) {
    in 5..11 -> "Good morning ☀️"
    in 12..16 -> "Good afternoon 🎧"
    in 17..21 -> "Good evening 🌆"
    else -> "Late night vibes 🌙"
}

@Composable
fun MusicScreen(vm: HomeViewModel, bottomPad: Dp, onAccount: () -> Unit, onNeedKey: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val cb = LocalMusic.current
    val fm = LocalFocusManager.current
    val apiKey by AppPrefs.apiKeyFlow.collectAsStateWithLifecycle()
    val recent by MusicLib.recent.collectAsStateWithLifecycle()
    val liked by MusicLib.liked.collectAsStateWithLifecycle()
    val playlists by MusicLib.playlists.collectAsStateWithLifecycle()
    val current by Playback.current.collectAsStateWithLifecycle()
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var selectedTitle by rememberSaveable { mutableStateOf("") }
    var query by rememberSaveable { mutableStateOf("") }

    val trendingSrc = Source.Category("10")
    val trending = vm.feed(trendingSrc)
    LaunchedEffect(apiKey, trending.loaded) { if (!vm.feed(trendingSrc).loaded) vm.load(trendingSrc) }
    val songs = trending.items

    Box(Modifier.fillMaxSize()) {
        Aurora(Modifier.fillMaxWidth().height(360.dp), neo.accent, neo.accent2)
        LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(start = 14.dp, end = 14.dp, bottom = bottomPad)) {
            item {
                Column(Modifier.padding(top = 4.dp)) {
                    ScreenHeader("Music", onAccount)
                    Text(greeting(), color = Color.White.copy(alpha = 0.75f), fontSize = 14.sp)
                    Spacer(Modifier.height(12.dp))
                    OutlinedTextField(
                        value = query, onValueChange = { query = it }, singleLine = true,
                        placeholder = { Text("Gaane, artists, albums…") },
                        leadingIcon = { Icon(Icons.Rounded.Search, null, tint = neo.accent) },
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = {
                            if (query.isNotBlank()) { selected = query.trim(); selectedTitle = query.trim(); fm.clearFocus() }
                        }),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = neo.accent, unfocusedBorderColor = Color.White.copy(alpha = 0.15f), cursorColor = neo.accent,
                            unfocusedContainerColor = Color.White.copy(alpha = 0.06f), focusedContainerColor = Color.White.copy(alpha = 0.08f),
                        ),
                        shape = RoundedCornerShape(18.dp),
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(12.dp))
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(MOODS) { (label, q) ->
                            Chip(label, selected == q) {
                                if (selected == q) selected = null else { selected = q; selectedTitle = label }
                            }
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                }
            }

            val sel = selected
            if (sel != null) {
                val src = Source.MusicSearch(sel)
                val res = vm.feed(src)
                item { LaunchedEffect(sel) { if (!vm.feed(src).loaded) vm.load(src) } }
                item {
                    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.clip(CircleShape).clickable { selected = null }.padding(6.dp)) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back") }
                        Text(selectedTitle, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    PlayShuffleRow(res.items)
                }
                if (res.items.isEmpty()) item {
                    when {
                        res.error == "NO_KEY" -> MessageBox("API key chahiye", action = "API key daalo", onAction = onNeedKey)
                        res.error != null -> MessageBox(res.error, action = "Retry", onAction = { vm.load(src, refresh = true) })
                        else -> LoadingCards(2)
                    }
                }
                itemsIndexed(res.items, key = { _, v -> "m" + v.id }) { i, v ->
                    SongRow(v, { playSongs(ctx, cb, res.items, i) }, playing = current?.id == v.id)
                }
                if (res.canLoadMore) item {
                    Text("Aur gaane", color = neo.accent, fontWeight = FontWeight.Bold, modifier = Modifier.fillMaxWidth().clickable { vm.load(src) }.padding(16.dp))
                }
                return@LazyColumn
            }

            if (trending.error == "NO_KEY") item { MessageBox("Music ke liye API key chahiye", action = "API key daalo", onAction = onNeedKey) }

            // Quick picks: 4-row horizontal grid
            if (songs.isNotEmpty()) {
                item { SectionTitle("Quick picks", Modifier.padding(top = 6.dp)) { MiniPlayAll(songs.take(20)) } }
                item {
                    LazyHorizontalGrid(GridCells.Fixed(4), Modifier.fillMaxWidth().height(268.dp)) {
                        itemsIndexed(songs.take(20), key = { _, v -> "q" + v.id }) { i, v ->
                            Box(Modifier.width(300.dp)) { SongRow(v, { playSongs(ctx, cb, songs.take(20), i) }, playing = current?.id == v.id) }
                        }
                    }
                }
            } else if (trending.error == null) item { LoadingCards(1) }

            if (recent.isNotEmpty()) {
                item { SectionTitle("Recently played") { Icon(Icons.Rounded.History, null, tint = Color.Gray) } }
                item {
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        itemsIndexed(recent.take(20), key = { _, v -> "r" + v.id }) { i, v ->
                            SquareCard(v) { playSongs(ctx, cb, recent.take(20), i) }
                        }
                    }
                }
                item {
                    val last = recent.first()
                    Row(
                        Modifier.fillMaxWidth().padding(top = 14.dp).clip(RoundedCornerShape(18.dp))
                            .background(Brush.horizontalGradient(listOf(neo.accent.copy(alpha = 0.55f), neo.accent2.copy(alpha = 0.25f))))
                            .clickable { Playback.startRadio(ctx, last); cb.openNowPlaying() }.padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        SquareArt(last.thumb, Modifier.size(56.dp), 12)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text("Mix for you", fontWeight = FontWeight.Black, fontSize = 17.sp)
                            Text("\"${songTitle(last)}\" jaise gaanon ka non-stop radio", fontSize = 12.sp, maxLines = 2, color = Color.White.copy(alpha = 0.85f))
                        }
                        Icon(Icons.Rounded.Radio, null, modifier = Modifier.size(30.dp))
                    }
                }
            }

            item { SectionTitle("Your library", Modifier.padding(top = 10.dp)) }
            item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    item {
                        LibCard("Liked songs", "${liked.size} songs", {
                            Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Color(0xFFFF2D55), neo.accent))), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Favorite, null, tint = Color.White, modifier = Modifier.size(40.dp))
                            }
                        }) { cb.openOverlay(Overlay.LikedSongs) }
                    }
                    items(playlists, key = { it.id }) { p ->
                        LibCard(p.name, "${p.items.size} songs", { PlaylistCover(p.items.map { it.thumb }, Modifier.fillMaxSize()) }) {
                            cb.openOverlay(Overlay.LocalPlaylistPage(p.id))
                        }
                    }
                    item {
                        LibCard("New playlist", "Banao", {
                            Box(Modifier.fillMaxSize().border(1.dp, neo.accent, RoundedCornerShape(14.dp)), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Add, null, tint = neo.accent, modifier = Modifier.size(40.dp))
                            }
                        }) {
                            val p = MusicLib.createPlaylist("My playlist ${playlists.size + 1}")
                            cb.openOverlay(Overlay.LocalPlaylistPage(p.id))
                        }
                    }
                }
            }

            val artists = songs.filter { it.channelId.isNotEmpty() }.distinctBy { it.channelId }.take(15)
            if (artists.isNotEmpty()) {
                item { SectionTitle("Top artists", Modifier.padding(top = 10.dp)) }
                item {
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        items(artists, key = { "a" + it.channelId }) { v ->
                            Column(Modifier.width(82.dp).clip(RoundedCornerShape(12.dp)).clickable { cb.openChannel(v.channelId, v.channel) }, horizontalAlignment = Alignment.CenterHorizontally) {
                                Box(Modifier.size(76.dp).border(2.dp, Brush.linearGradient(listOf(neo.accent, neo.accent2)), CircleShape).padding(4.dp)) { Avatar(v.channelAvatar, 68.dp) }
                                Text(songArtist(v), fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp))
                            }
                        }
                    }
                }
            }

            if (songs.isNotEmpty()) {
                item { SectionTitle("Trending songs · ${AppPrefs.region}", Modifier.padding(top = 10.dp)) { MiniPlayAll(songs) } }
                itemsIndexed(songs, key = { _, v -> "t" + v.id }) { i, v ->
                    SongRow(v, { playSongs(ctx, cb, songs, i) }, number = i + 1, playing = current?.id == v.id)
                }
            }
        }
    }
}

@Composable
fun PlayShuffleRow(list: List<VideoItem>) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val cb = LocalMusic.current
    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(
            Modifier.weight(1f).clip(CircleShape).background(Brush.horizontalGradient(listOf(neo.accent, neo.accent2)))
                .clickable(enabled = list.isNotEmpty()) { playSongs(ctx, cb, list) }.padding(vertical = 12.dp),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
        ) { Icon(Icons.Rounded.PlayArrow, null); Spacer(Modifier.width(6.dp)); Text("Play all", fontWeight = FontWeight.Bold) }
        Row(
            Modifier.weight(1f).clip(CircleShape).background(Color.White.copy(alpha = 0.08f)).border(1.dp, Color.White.copy(alpha = 0.15f), CircleShape)
                .clickable(enabled = list.isNotEmpty()) { playSongs(ctx, cb, list, 0, shuffled = true) }.padding(vertical = 12.dp),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
        ) { Icon(Icons.Rounded.Shuffle, null); Spacer(Modifier.width(6.dp)); Text("Shuffle", fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun MiniPlayAll(list: List<VideoItem>) {
    val ctx = LocalContext.current
    val cb = LocalMusic.current
    val neo = LocalNeo.current
    Row(
        Modifier.clip(CircleShape).border(1.dp, neo.accent, CircleShape).clickable { playSongs(ctx, cb, list) }.padding(horizontal = 12.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(Icons.Rounded.GraphicEq, null, tint = neo.accent, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(4.dp))
        Text("Play all", fontSize = 12.sp, color = neo.accent, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun SquareCard(v: VideoItem, onClick: () -> Unit) {
    Column(Modifier.width(132.dp).clip(RoundedCornerShape(14.dp)).clickable(onClick = onClick)) {
        SquareArt(v.thumb, Modifier.fillMaxWidth(), 14)
        Text(songTitle(v), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
        Text(songArtist(v), fontSize = 11.sp, color = Color.Gray, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun LibCard(title: String, sub: String, cover: @Composable () -> Unit, onClick: () -> Unit) {
    Column(Modifier.width(132.dp).clip(RoundedCornerShape(14.dp)).clickable(onClick = onClick)) {
        Box(Modifier.size(132.dp).clip(RoundedCornerShape(14.dp))) { cover() }
        Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
        Text(sub, fontSize = 11.sp, color = Color.Gray)
    }
}

/** Liked songs or an on-device playlist. */
@Composable
fun SongListScreen(title: String, songs: List<VideoItem>, playlistId: String?, bottomPad: Dp, onBack: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val cb = LocalMusic.current
    val current by Playback.current.collectAsStateWithLifecycle()
    var renaming by rememberSaveable { mutableStateOf(false) }
    var name by rememberSaveable(title) { mutableStateOf(title) }
    androidx.activity.compose.BackHandler(onBack = onBack)
    Box(Modifier.fillMaxSize().background(neo.bg)) {
        Aurora(Modifier.fillMaxWidth().height(320.dp), neo.accent, neo.accent2)
        LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(start = 12.dp, end = 12.dp, bottom = bottomPad)) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 8.dp)) {
                    Box(Modifier.clip(CircleShape).clickable(onClick = onBack).padding(8.dp)) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back") }
                    Spacer(Modifier.weight(1f))
                    if (playlistId != null) {
                        Text(if (renaming) "Save" else "Rename", color = neo.accent, fontWeight = FontWeight.Bold, modifier = Modifier.clickable {
                            if (renaming) MusicLib.rename(playlistId, name)
                            renaming = !renaming
                        }.padding(8.dp))
                        Text("Delete", color = Color(0xFFFF6B6B), fontWeight = FontWeight.Bold, modifier = Modifier.clickable { MusicLib.delete(playlistId); onBack() }.padding(8.dp))
                    }
                }
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    PlaylistCover(songs.map { it.thumb }, Modifier.size(190.dp))
                    Spacer(Modifier.height(14.dp))
                    if (renaming) OutlinedTextField(name, { name = it }, singleLine = true, colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent))
                    else Text(name, fontWeight = FontWeight.Black, fontSize = 24.sp)
                    Text("${songs.size} songs", color = Color.Gray)
                    Spacer(Modifier.height(14.dp))
                }
                PlayShuffleRow(songs)
            }
            if (songs.isEmpty()) item { MessageBox("Abhi koi gaana nahi. Kisi gaane ke ⋮ menu se \"Playlist mein add\" ya ❤ dabao.", icon = Icons.Rounded.Favorite) }
            itemsIndexed(songs, key = { _, v -> v.id }) { i, v ->
                SongRow(v, { playSongs(ctx, cb, songs, i) }, playing = current?.id == v.id, extraMenu = if (playlistId != null) { close ->
                    androidx.compose.material3.DropdownMenuItem({ Text("Playlist se hatao") }, { close(); MusicLib.removeFrom(playlistId, v.id) })
                } else null)
            }
        }
    }
}
