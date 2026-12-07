package com.neotube.app.ui

import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlaylistPlay
import androidx.compose.material.icons.rounded.Radio
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.MusicLib
import com.neotube.app.data.VideoItem
import com.neotube.app.player.AudioFx
import com.neotube.app.player.Playback

/** App-level actions the music screens need, without passing lambdas everywhere. */
class MusicCallbacks(
    val openNowPlaying: () -> Unit = {},
    val addToPlaylist: (VideoItem) -> Unit = {},
    val download: (VideoItem) -> Unit = {},
    val openOverlay: (Overlay) -> Unit = {},
    val openChannel: (String, String) -> Unit = { _, _ -> },
)

val LocalMusic = staticCompositionLocalOf { MusicCallbacks() }

/** Plays a list of songs and opens Now Playing. */
fun playSongs(ctx: Context, cb: MusicCallbacks, list: List<VideoItem>, index: Int = 0, shuffled: Boolean = false) {
    Playback.playQueue(ctx, list, index, shuffled)
    cb.openNowPlaying()
}

/** Strips "(Official Video)", "| Movie name" etc. so song titles look clean. */
fun songTitle(v: VideoItem): String =
    v.title.replace(Regex("""(?i)\s*[(\[](official|full|lyric|lyrical|video|audio|hd|4k)[^)\]]*[)\]]"""), "").split(" | ").first().trim().ifEmpty { v.title }

fun songArtist(v: VideoItem): String = v.channel.removeSuffix(" - Topic").removeSuffix("VEVO").trim()

/** Square artwork crop of a 16:9 thumbnail. */
@Composable
fun SquareArt(url: String?, modifier: Modifier = Modifier, corner: Int = 10) {
    Box(modifier.aspectRatio(1f).clip(RoundedCornerShape(corner.dp)).background(LocalNeo.current.card)) {
        AsyncImage(url, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

@Composable
fun SongRow(item: VideoItem, onClick: () -> Unit, number: Int? = null, playing: Boolean = false, extraMenu: (@Composable (close: () -> Unit) -> Unit)? = null) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val cb = LocalMusic.current
    var menu by remember { mutableStateOf(false) }
    val liked by MusicLib.liked.collectAsStateWithLifecycle()
    val isLiked = liked.any { it.id == item.id }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
            .background(if (playing) neo.accent.copy(alpha = 0.14f) else Color.Transparent)
            .clickable(onClick = onClick).padding(horizontal = 6.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (number != null) {
            Text(
                "$number", fontWeight = FontWeight.Black, fontSize = 15.sp, color = if (number <= 3) neo.accent else Color.Gray,
                modifier = Modifier.width(28.dp)
            )
        }
        Box {
            SquareArt(item.thumb, Modifier.size(52.dp), 8)
            if (playing) Box(Modifier.size(52.dp).clip(RoundedCornerShape(8.dp)).background(Color.Black.copy(alpha = 0.45f)), contentAlignment = Alignment.Center) {
                val p by Playback.isPlaying.collectAsStateWithLifecycle()
                Equalizer(p, neo.accent)
            }
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(songTitle(item), fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (playing) neo.accent else Color.White)
            Text(
                listOf(songArtist(item), item.duration).filter { it.isNotEmpty() }.joinToString(" • "),
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
        }
        if (isLiked) Icon(Icons.Rounded.Favorite, null, tint = neo.accent, modifier = Modifier.size(16.dp))
        Box {
            IconButton(onClick = { menu = true }) { Icon(Icons.Rounded.MoreVert, "More", tint = Color.Gray) }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ Text("Play next") }, { menu = false; Playback.playNext(ctx, item); toast(ctx, "Agla yahi bajega") }, leadingIcon = { Icon(Icons.Rounded.PlaylistPlay, null) })
                DropdownMenuItem({ Text("Queue mein daalo") }, { menu = false; Playback.addToQueue(ctx, item); toast(ctx, "Queue mein add") }, leadingIcon = { Icon(Icons.AutoMirrored.Rounded.QueueMusic, null) })
                DropdownMenuItem({ Text("Radio shuru karo") }, { menu = false; Playback.startRadio(ctx, item); cb.openNowPlaying() }, leadingIcon = { Icon(Icons.Rounded.Radio, null) })
                DropdownMenuItem({ Text(if (isLiked) "Unlike" else "Like") }, { menu = false; MusicLib.toggleLike(item) }, leadingIcon = { Icon(if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder, null) })
                DropdownMenuItem({ Text("Playlist mein add") }, { menu = false; cb.addToPlaylist(item) }, leadingIcon = { Icon(Icons.AutoMirrored.Rounded.PlaylistAdd, null) })
                DropdownMenuItem({ Text("Download") }, { menu = false; cb.download(item) }, leadingIcon = { Icon(Icons.Rounded.Download, null) })
                if (item.channelId.isNotEmpty()) DropdownMenuItem({ Text("Artist page") }, { menu = false; cb.openChannel(item.channelId, item.channel) }, leadingIcon = { Icon(Icons.Rounded.Person, null) })
                extraMenu?.invoke { menu = false }
            }
        }
    }
}

fun toast(ctx: Context, m: String) = Toast.makeText(ctx, m, Toast.LENGTH_SHORT).show()

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QueueSheet(onDismiss: () -> Unit) {
    val neo = LocalNeo.current
    val queue by Playback.queue.collectAsStateWithLifecycle()
    val index by Playback.queueIndex.collectAsStateWithLifecycle()
    val shuffle by Playback.shuffle.collectAsStateWithLifecycle()
    val repeat by Playback.repeat.collectAsStateWithLifecycle()
    val list = rememberLazyListState()
    LaunchedEffect(Unit) { if (index > 0) list.scrollToItem((index - 1).coerceAtLeast(0)) }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = neo.surface) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding()) {
            Row(Modifier.padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Up next", style = MaterialTheme.typography.titleLarge)
                    Text("${queue.size} songs · radio apne aap aage gaane jodta rahega", fontSize = 12.sp, color = Color.Gray)
                }
                Chip("Shuffle", shuffle) { Playback.toggleShuffle() }
                Spacer(Modifier.width(6.dp))
                Chip(listOf("Repeat off", "Repeat all", "Repeat 1")[repeat], repeat > 0) { Playback.cycleRepeat() }
            }
            if (queue.isEmpty()) MessageBox("Queue khali hai. Music tab se koi gaana chalao.", icon = Icons.AutoMirrored.Rounded.QueueMusic)
            LazyColumn(state = list, modifier = Modifier.fillMaxWidth().height(560.dp), contentPadding = PaddingValues(12.dp)) {
                itemsIndexed(queue, key = { i, v -> "$i-${v.id}" }) { i, v ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1f)) { SongRow(v, onClick = { Playback.playAt(i) }, playing = i == index) }
                        Column {
                            Icon(Icons.Rounded.KeyboardArrowUp, "Up", tint = Color.Gray, modifier = Modifier.size(22.dp).clickable { Playback.moveInQueue(i, i - 1) })
                            Icon(Icons.Rounded.KeyboardArrowDown, "Down", tint = Color.Gray, modifier = Modifier.size(22.dp).clickable { Playback.moveInQueue(i, i + 1) })
                        }
                        if (i != index) Icon(Icons.Rounded.Close, "Remove", tint = Color.Gray, modifier = Modifier.padding(4.dp).size(20.dp).clickable { Playback.removeFromQueue(i) })
                        else Spacer(Modifier.width(28.dp))
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun EqualizerSheet(onDismiss: () -> Unit) {
    val neo = LocalNeo.current
    val fx by AudioFx.state.collectAsStateWithLifecycle()
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).verticalScroll(rememberScrollState()).navigationBarsPadding().padding(bottom = 20.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Equalizer", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                Switch(fx.enabled, { AudioFx.setEnabled(it) }, enabled = fx.available, colors = SwitchDefaults.colors(checkedTrackColor = neo.accent))
            }
            if (!fx.available) {
                Text("Pehle koi gaana chalao. Kuch phones pe equalizer support nahi hota.", color = Color.Gray, fontSize = 13.sp)
                return@Column
            }
            Spacer(Modifier.height(10.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                fx.presets.forEachIndexed { i, n -> Chip(n, fx.preset == i) { AudioFx.usePreset(i) } }
            }
            Spacer(Modifier.height(16.dp))
            // Vertical-looking band sliders laid out as rows
            fx.bandFreqs.forEachIndexed { i, f ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (f >= 1000) "${f / 1000}k" else "$f", fontSize = 12.sp, color = Color.Gray, modifier = Modifier.width(44.dp))
                    Slider(
                        value = fx.bandLevels.getOrElse(i) { 0 }.toFloat(),
                        onValueChange = { AudioFx.setBand(i, it.toInt()) },
                        valueRange = fx.range.first.toFloat()..fx.range.last.toFloat(),
                        colors = SliderDefaults.colors(thumbColor = neo.accent, activeTrackColor = neo.accent),
                        modifier = Modifier.weight(1f)
                    )
                    Text("${fx.bandLevels.getOrElse(i) { 0 } / 100}dB", fontSize = 11.sp, modifier = Modifier.width(44.dp))
                }
            }
            Spacer(Modifier.height(10.dp))
            Text("Bass boost", fontWeight = FontWeight.SemiBold)
            Slider(fx.bass.toFloat(), { AudioFx.setBass(it.toInt()) }, valueRange = 0f..1000f, colors = SliderDefaults.colors(thumbColor = neo.accent, activeTrackColor = neo.accent))
            Text("3D surround", fontWeight = FontWeight.SemiBold)
            Slider(fx.virt.toFloat(), { AudioFx.setVirt(it.toInt()) }, valueRange = 0f..1000f, colors = SliderDefaults.colors(thumbColor = neo.accent, activeTrackColor = neo.accent))
        }
    }
}

/** Add a song to one of the on-device playlists (or create a new one). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LocalPlaylistSheet(item: VideoItem, onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val lists by MusicLib.playlists.collectAsStateWithLifecycle()
    var name by remember { mutableStateOf("") }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 16.dp)) {
            Text("Playlist mein add karo", style = MaterialTheme.typography.titleLarge)
            Text(songTitle(item), color = Color.Gray, fontSize = 13.sp, maxLines = 1)
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(
                    name, { name = it }, singleLine = true, placeholder = { Text("Nayi playlist ka naam") }, modifier = Modifier.weight(1f),
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent, cursorColor = neo.accent), shape = RoundedCornerShape(12.dp)
                )
                Spacer(Modifier.width(8.dp))
                Button(onClick = {
                    MusicLib.createPlaylist(name, item); toast(ctx, "Playlist ban gayi ✔"); onDismiss()
                }, colors = ButtonDefaults.buttonColors(containerColor = neo.accent)) { Icon(Icons.Rounded.Add, null) }
            }
            Spacer(Modifier.height(10.dp))
            lists.forEach { p ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).clickable { MusicLib.addTo(p.id, item); toast(ctx, "\"${p.name}\" mein add"); onDismiss() }.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    PlaylistCover(p.items.map { it.thumb }, Modifier.size(46.dp))
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(p.name, fontWeight = FontWeight.SemiBold)
                        Text("${p.items.size} songs", fontSize = 12.sp, color = Color.Gray)
                    }
                }
            }
        }
    }
}

/** 2x2 mosaic cover from the first four songs. */
@Composable
fun PlaylistCover(thumbs: List<String>, modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    Box(modifier.aspectRatio(1f).clip(RoundedCornerShape(10.dp)).background(Brush.linearGradient(listOf(neo.accent, neo.accent2)))) {
        if (thumbs.size >= 4) {
            Column(Modifier.fillMaxSize()) {
                for (r in 0..1) Row(Modifier.weight(1f)) {
                    for (c in 0..1) AsyncImage(thumbs[r * 2 + c], null, contentScale = ContentScale.Crop, modifier = Modifier.weight(1f).fillMaxSize())
                }
            }
        } else if (thumbs.isNotEmpty()) {
            AsyncImage(thumbs.first(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        } else {
            Icon(Icons.AutoMirrored.Rounded.QueueMusic, null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(28.dp))
        }
    }
}

@Composable
fun GlowBorder(modifier: Modifier = Modifier) = Box(modifier.border(1.dp, Brush.linearGradient(listOf(LocalNeo.current.accent, Color.Transparent, LocalNeo.current.accent2)), RoundedCornerShape(16.dp)))
