package com.neotube.app.ui

import android.content.Intent
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Equalizer
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Lyrics
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Videocam
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.Format
import com.neotube.app.data.Lyrics
import com.neotube.app.data.LyricsApi
import com.neotube.app.data.MusicLib
import com.neotube.app.player.Playback
import com.neotube.app.player.PlayerHolder
import kotlinx.coroutines.launch

/** Full-screen music player with colours taken from the artwork. */
@Composable
fun NowPlayingScreen(onClose: () -> Unit, onVideo: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val cb = LocalMusic.current
    val item by Playback.current.collectAsStateWithLifecycle()
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val loading by Playback.loading.collectAsStateWithLifecycle()
    val buffering by Playback.buffering.collectAsStateWithLifecycle()
    val error by Playback.error.collectAsStateWithLifecycle()
    val shuffle by Playback.shuffle.collectAsStateWithLifecycle()
    val repeat by Playback.repeat.collectAsStateWithLifecycle()
    val queue by Playback.queue.collectAsStateWithLifecycle()
    val qi by Playback.queueIndex.collectAsStateWithLifecycle()
    val liked by MusicLib.liked.collectAsStateWithLifecycle()
    val sleepAt by Playback.sleepAt.collectAsStateWithLifecycle()
    val stream by Playback.stream.collectAsStateWithLifecycle()
    val v = item ?: return
    val colors = rememberArtColors(v.thumb, neo.accent)
    val isLiked = liked.any { it.id == v.id }

    var showLyrics by rememberSaveable { mutableStateOf(false) }
    var queueOpen by remember { mutableStateOf(false) }
    var eqOpen by remember { mutableStateOf(false) }
    var sleepOpen by remember { mutableStateOf(false) }
    var dragY by remember { mutableFloatStateOf(0f) }
    val shownY by animateFloatAsState(dragY, label = "dy")
    val threshold = with(LocalDensity.current) { 150.dp.toPx() }
    BackHandler { if (showLyrics) showLyrics = false else onClose() }

    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer { translationY = shownY.coerceAtLeast(0f) }
            .background(Color.Black)
    ) {
        // Background: blurred art + colour gradient from the artwork
        AsyncImage(
            v.thumb, null, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().alpha(0.45f).then(if (Build.VERSION.SDK_INT >= 31) Modifier.blur(90.dp) else Modifier)
        )
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(colors.main.copy(alpha = 0.55f), colors.dark.copy(alpha = 0.85f), Color.Black))))

        Column(
            Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(horizontal = 22.dp)
                .pointerInput(Unit) {
                    detectVerticalDragGestures(
                        onDragEnd = { if (dragY > threshold) onClose(); dragY = 0f },
                        onDragCancel = { dragY = 0f },
                    ) { c, dy -> if (dragY + dy >= 0) { c.consume(); dragY += dy } }
                }
        ) {
            // Top bar
            Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                RoundIcon(Icons.Rounded.ExpandMore, "Close", onClose)
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("NOW PLAYING", fontSize = 11.sp, letterSpacing = 2.sp, color = Color.White.copy(alpha = 0.7f))
                    Text(
                        if (queue.size > 1) "Queue · ${qi + 1} / ${queue.size}" else "Radio",
                        fontSize = 13.sp, fontWeight = FontWeight.SemiBold
                    )
                }
                RoundIcon(Icons.Rounded.Videocam, "Video") { Playback.setAudioOnly(false); onVideo() }
            }
            Spacer(Modifier.height(18.dp))

            // Artwork ⇄ lyrics
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                AnimatedContent(showLyrics, transitionSpec = { fadeIn(tween(250)) togetherWith fadeOut(tween(200)) }, label = "art") { lyr ->
                    if (lyr) LyricsView(v.id, v.title, v.channel, stream?.durationSec ?: 0, colors.main)
                    else Artwork(v.thumb, playing, colors.main) { showLyrics = true }
                }
                if ((loading || buffering) && error == null) CircularProgressIndicator(color = Color.White, strokeWidth = 3.dp, strokeCap = StrokeCap.Round, modifier = Modifier.size(56.dp))
            }
            Spacer(Modifier.height(16.dp))

            // Title + like
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(songTitle(v), fontWeight = FontWeight.Black, fontSize = 22.sp, maxLines = 1, modifier = Modifier.basicMarquee())
                    Text(
                        songArtist(v), fontSize = 15.sp, color = Color.White.copy(alpha = 0.75f), maxLines = 1,
                        modifier = Modifier.clickable(enabled = v.channelId.isNotEmpty()) { onClose(); cb.openChannel(v.channelId, v.channel) }
                    )
                }
                val scale by animateFloatAsState(if (isLiked) 1.15f else 1f, spring(dampingRatio = 0.35f), label = "h")
                Icon(
                    if (isLiked) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder, "Like",
                    tint = if (isLiked) Color(0xFFFF2D55) else Color.White,
                    modifier = Modifier.size(30.dp).graphicsLayer { scaleX = scale; scaleY = scale }.clickable { MusicLib.toggleLike(v) }
                )
            }
            error?.let { Text(it, color = Color(0xFFFF8A80), fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp).clickable { Playback.retry(ctx) }) }
            Spacer(Modifier.height(14.dp))
            MusicSeekBar(colors.main)
            Spacer(Modifier.height(10.dp))

            // Transport
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Shuffle, "Shuffle", tint = if (shuffle) colors.main else Color.White.copy(alpha = 0.6f),
                    modifier = Modifier.size(26.dp).clickable { Playback.toggleShuffle() })
                Icon(Icons.Rounded.SkipPrevious, "Previous", tint = Color.White, modifier = Modifier.size(44.dp).clip(CircleShape).clickable { Playback.previous() })
                Box(
                    Modifier.size(76.dp).shadow(24.dp, CircleShape, ambientColor = colors.main, spotColor = colors.main)
                        .clip(CircleShape).background(Color.White).clickable { Playback.togglePlay() },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, "Play", tint = Color.Black, modifier = Modifier.size(42.dp))
                }
                Icon(Icons.Rounded.SkipNext, "Next", tint = Color.White, modifier = Modifier.size(44.dp).clip(CircleShape).clickable { Playback.next() })
                Icon(if (repeat == 2) Icons.Rounded.RepeatOne else Icons.Rounded.Repeat, "Repeat", tint = if (repeat > 0) colors.main else Color.White.copy(alpha = 0.6f),
                    modifier = Modifier.size(26.dp).clickable { Playback.cycleRepeat() })
            }
            Spacer(Modifier.height(16.dp))

            // Tools
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Color.White.copy(alpha = 0.08f))
                    .border(1.dp, Color.White.copy(alpha = 0.1f), RoundedCornerShape(20.dp)).padding(vertical = 8.dp),
                horizontalArrangement = Arrangement.SpaceEvenly
            ) {
                Tool(Icons.Rounded.Lyrics, "Lyrics", showLyrics) { showLyrics = !showLyrics }
                Tool(Icons.AutoMirrored.Rounded.QueueMusic, "Queue", false) { queueOpen = true }
                Tool(Icons.Rounded.Equalizer, "EQ", false) { eqOpen = true }
                Tool(Icons.Rounded.Bedtime, if (sleepAt != null) "On" else "Sleep", sleepAt != null) { sleepOpen = true }
                Tool(Icons.AutoMirrored.Rounded.PlaylistAdd, "Add", false) { cb.addToPlaylist(v) }
                Tool(Icons.Rounded.Download, "Save", false) { cb.download(v) }
                Tool(Icons.Rounded.Share, "Share", false) {
                    ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "🎵 ${songTitle(v)}\n${v.url}"), "Share"))
                }
            }
            Spacer(Modifier.height(14.dp))
        }
        if (queueOpen) QueueSheet { queueOpen = false }
        if (eqOpen) EqualizerSheet { eqOpen = false }
        if (sleepOpen) PlayerSettingsSheet(stream) { sleepOpen = false }
    }
}

@Composable
private fun Artwork(url: String, playing: Boolean, glow: Color, onTap: () -> Unit) {
    val scale by animateFloatAsState(if (playing) 1f else 0.86f, spring(dampingRatio = 0.6f, stiffness = 200f), label = "art")
    var dx by remember { mutableFloatStateOf(0f) }
    val shownX by animateFloatAsState(dx, label = "dx")
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val side = minOf(maxWidth, maxHeight)
        Box(
            Modifier
                .size(side)
                .graphicsLayer {
                    scaleX = scale; scaleY = scale
                    translationX = shownX
                    rotationZ = shownX / 60f
                    alpha = 1f - (kotlin.math.abs(shownX) / 1200f).coerceAtMost(0.5f)
                }
                .pointerInput(Unit) {
                    // Slide the artwork: left = next song, right = previous.
                    detectHorizontalDragGestures(
                        onDragEnd = {
                            val t = with(density) { 90.dp.toPx() }
                            if (dx < -t) Playback.next() else if (dx > t) Playback.previous()
                            dx = 0f
                        },
                        onDragCancel = { dx = 0f },
                    ) { c, d -> c.consume(); dx += d }
                }
                .pointerInput(Unit) { detectTapGestures(onDoubleTap = { Playback.togglePlay() }, onTap = { onTap() }) }
                .shadow(40.dp, RoundedCornerShape(24.dp), ambientColor = glow, spotColor = glow)
                .clip(RoundedCornerShape(24.dp))
        ) {
            AsyncImage(url, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.25f)))))
        }
    }
}

@Composable
private fun LyricsView(id: String, title: String, channel: String, durationSec: Long, accent: Color) {
    var lyrics by remember(id) { mutableStateOf<Lyrics?>(null) }
    var loading by remember(id) { mutableStateOf(true) }
    LaunchedEffect(id) { lyrics = LyricsApi.find(id, title, channel, durationSec); loading = false }
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()
    val prog = rememberProgress(true, 200)
    val synced = lyrics?.synced.orEmpty()
    val currentLine by remember(synced) { derivedStateOf { synced.indexOfLast { it.ms <= prog.pos + 300 } } }
    LaunchedEffect(currentLine) { if (currentLine >= 0) list.animateScrollToItem((currentLine - 2).coerceAtLeast(0)) }

    Box(Modifier.fillMaxSize().clip(RoundedCornerShape(24.dp)).background(Color.Black.copy(alpha = 0.25f))) {
        when {
            loading -> CircularProgressIndicator(color = accent, modifier = Modifier.align(Alignment.Center))
            lyrics == null -> Text("Is gaane ke lyrics nahi mile 🎵", color = Color.White.copy(alpha = 0.7f), modifier = Modifier.align(Alignment.Center))
            synced.isNotEmpty() -> LazyColumn(state = list, contentPadding = PaddingValues(vertical = 120.dp, horizontal = 18.dp)) {
                itemsIndexed(synced) { i, l ->
                    val active = i == currentLine
                    val s by animateFloatAsState(if (active) 1.08f else 1f, label = "l")
                    Text(
                        l.text.ifBlank { "♪" },
                        fontSize = 21.sp, fontWeight = if (active) FontWeight.Black else FontWeight.Bold,
                        color = when {
                            active -> Color.White
                            i < currentLine -> Color.White.copy(alpha = 0.35f)
                            else -> Color.White.copy(alpha = 0.55f)
                        },
                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp).graphicsLayer { scaleX = s; scaleY = s; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f) }
                            .clickable { PlayerHolder.player.seekTo(l.ms); scope.launch { } }
                    )
                }
            }
            else -> LazyColumn(contentPadding = PaddingValues(20.dp)) {
                item { Text(lyrics!!.plain.orEmpty(), fontSize = 17.sp, lineHeight = 28.sp, textAlign = TextAlign.Start, fontWeight = FontWeight.SemiBold) }
            }
        }
        Text("lyrics: lrclib.net", fontSize = 9.sp, color = Color.White.copy(alpha = 0.4f), modifier = Modifier.align(Alignment.BottomEnd).padding(8.dp))
    }
}

@Composable
private fun MusicSeekBar(accent: Color) {
    val prog = rememberProgress(true, 200)
    var scrub by remember { mutableStateOf<Float?>(null) }
    Column {
        Box(
            Modifier.fillMaxWidth().height(26.dp)
                .pointerInput(prog.dur) {
                    detectTapGestures { o -> if (prog.dur > 0) PlayerHolder.player.seekTo((o.x / size.width * prog.dur).toLong()) }
                }
                .pointerInput(prog.dur) {
                    detectHorizontalDragGestures(
                        onDragStart = { o -> scrub = (o.x / size.width).coerceIn(0f, 1f) },
                        onDragEnd = { scrub?.let { if (prog.dur > 0) PlayerHolder.player.seekTo((it * prog.dur).toLong()) }; scrub = null },
                        onDragCancel = { scrub = null },
                    ) { c, _ -> c.consume(); scrub = (c.position.x / size.width).coerceIn(0f, 1f) }
                }
                .drawBehind {
                    val y = size.height / 2
                    val h = (if (scrub != null) 7.dp else 5.dp).toPx()
                    val f = scrub ?: prog.fraction
                    drawLine(Color.White.copy(alpha = 0.18f), Offset(0f, y), Offset(size.width, y), h, StrokeCap.Round)
                    drawLine(Color.White.copy(alpha = 0.3f), Offset(0f, y), Offset(size.width * prog.bufFraction, y), h, StrokeCap.Round)
                    if (f > 0) drawLine(Brush.horizontalGradient(listOf(Color.White, accent)), Offset(0f, y), Offset(size.width * f, y), h, StrokeCap.Round)
                    drawCircle(Color.White, (if (scrub != null) 9.dp else 7.dp).toPx(), Offset(size.width * f, y))
                }
        )
        Row(Modifier.fillMaxWidth()) {
            Text(Format.time(scrub?.let { (it * prog.dur).toLong() } ?: prog.pos), fontSize = 12.sp, color = Color.White.copy(alpha = 0.7f))
            Spacer(Modifier.weight(1f))
            Text("-" + Format.time((prog.dur - prog.pos).coerceAtLeast(0)), fontSize = 12.sp, color = Color.White.copy(alpha = 0.7f))
        }
    }
}

@Composable
private fun RoundIcon(icon: ImageVector, desc: String, onClick: () -> Unit) {
    Box(Modifier.size(42.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.1f)).clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, desc, tint = Color.White)
    }
}

@Composable
private fun Tool(icon: ImageVector, label: String, active: Boolean, onClick: () -> Unit) {
    Column(Modifier.clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).padding(horizontal = 4.dp, vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(icon, label, tint = if (active) LocalNeo.current.accent else Color.White, modifier = Modifier.size(22.dp))
        Text(label, fontSize = 10.sp, color = Color.White.copy(alpha = 0.75f))
    }
}
