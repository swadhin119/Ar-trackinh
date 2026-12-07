package com.neotube.app.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Upload
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.Format
import com.neotube.app.player.Playback
import com.neotube.app.player.PlayerHolder
import kotlinx.coroutines.delay

class Progress(val pos: Long, val dur: Long, val buffered: Long) {
    val fraction get() = if (dur > 0) (pos.toFloat() / dur).coerceIn(0f, 1f) else 0f
    val bufFraction get() = if (dur > 0) (buffered.toFloat() / dur).coerceIn(0f, 1f) else 0f
}

/** Polls the player position a few times per second while visible. */
@Composable
fun rememberProgress(active: Boolean = true, intervalMs: Long = 250): Progress {
    var pos by remember { mutableLongStateOf(0L) }
    var dur by remember { mutableLongStateOf(0L) }
    var buf by remember { mutableLongStateOf(0L) }
    LaunchedEffect(active) {
        while (active) {
            runCatching {
                val p = PlayerHolder.player
                pos = p.currentPosition
                dur = p.duration.takeIf { it > 0 } ?: 0L
                buf = p.bufferedPosition
            }
            delay(intervalMs)
        }
    }
    return Progress(pos, dur, buf)
}

private val WEIGHTS = floatArrayOf(0.9f, 0.9f, 2.1f, 1.3f, 0.9f)

/**
 * Bottom bar exactly like the sketch: one long box split by slanted lines into
 * [ ↑ link ] [ search ] [ mini player ] [ theme ] [ ↓ downloads ], with the mini
 * player card floating above it.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun NeoBottomBar(
    miniVisible: Boolean,
    activeDownloads: Int,
    onLink: () -> Unit,
    onSearch: () -> Unit,
    onMiniToggle: () -> Unit,
    onOpenPlayer: () -> Unit,
    onTheme: () -> Unit,
    onDownloads: () -> Unit,
    searchSelected: Boolean,
    downloadsSelected: Boolean,
    modifier: Modifier = Modifier,
    expanded: Boolean = true,
    onOrb: () -> Unit = {},
) {
    val neo = LocalNeo.current
    val current by Playback.current.collectAsStateWithLifecycle()
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()

    Column(modifier.fillMaxWidth().navigationBarsPadding().padding(start = 12.dp, end = 12.dp, bottom = 10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                androidx.compose.animation.AnimatedVisibility(
                    visible = miniVisible && current != null,
                    enter = slideInVertically { it } + fadeIn(),
                    exit = slideOutVertically { it } + fadeOut(),
                ) {
                    MiniPlayerCard(
                        onOpenPlayer = onOpenPlayer, onClose = onMiniToggle,
                        modifier = if (expanded) Modifier.fillMaxWidth(0.74f) else Modifier.fillMaxWidth().padding(end = 8.dp)
                    )
                }
            }
            // Collapsed: just one glowing button. Tap = whole menu slides in.
            androidx.compose.animation.AnimatedVisibility(
                visible = !expanded,
                enter = scaleIn() + fadeIn(),
                exit = scaleOut() + fadeOut(),
            ) { MenuOrb(onOrb) }
        }
        androidx.compose.animation.AnimatedVisibility(
            visible = expanded,
            enter = slideInVertically { it } + fadeIn(),
            exit = slideOutVertically { it } + fadeOut(),
        ) {
        val skew = 14.dp
        Row(
            Modifier
                .fillMaxWidth()
                .height(74.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Brush.verticalGradient(listOf(neo.surface.copy(alpha = 0.96f), neo.bg.copy(alpha = 0.98f))))
                .border(1.dp, neo.accent, RoundedCornerShape(10.dp))
                .drawBehind {
                    val total = WEIGHTS.sum()
                    var acc = 0f
                    val s = skew.toPx()
                    for (i in 0 until WEIGHTS.size - 1) {
                        acc += WEIGHTS[i]
                        val x = size.width * acc / total
                        drawLine(neo.accent, Offset(x + s / 2, 0f), Offset(x - s / 2, size.height), strokeWidth = 1.dp.toPx(), cap = StrokeCap.Round)
                    }
                },
            verticalAlignment = Alignment.CenterVertically
        ) {
            BarIcon(Icons.Rounded.Upload, "Link", WEIGHTS[0], false, onLink)
            BarIcon(Icons.Rounded.Search, "Search", WEIGHTS[1], searchSelected, onSearch)
            // Mini player segment
            Box(
                Modifier
                    .weight(WEIGHTS[2])
                    .fillMaxHeight()
                    .combinedClickable(onClick = { if (current != null) onMiniToggle() else onSearch() }, onLongClick = { if (current != null) onOpenPlayer() }),
                contentAlignment = Alignment.Center
            ) {
                if (current == null) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.MusicNote, null, tint = neo.accent, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("mini player", color = neo.accent, fontStyle = FontStyle.Italic, fontSize = 17.sp, fontWeight = FontWeight.Medium)
                    }
                } else {
                    Row(Modifier.padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Equalizer(playing, neo.accent)
                        Spacer(Modifier.width(8.dp))
                        Column(Modifier.weight(1f)) {
                            Text(current!!.title, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.basicMarquee())
                            Text(if (miniVisible) "hold = full player" else "tap = mini player", color = neo.accent, fontSize = 9.sp, maxLines = 1)
                        }
                    }
                }
            }
            // Theme segment: icon + handwritten-ish label like the sketch
            Box(Modifier.weight(WEIGHTS[3]).fillMaxHeight().clickable(onClick = onTheme), contentAlignment = Alignment.Center) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Palette, null, tint = neo.accent, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(3.dp))
                    Text("Theme", color = neo.accent, fontSize = 17.sp, fontStyle = FontStyle.Italic, fontWeight = FontWeight.Medium)
                }
            }
            Box(Modifier.weight(WEIGHTS[4]).fillMaxHeight().clickable(onClick = onDownloads), contentAlignment = Alignment.Center) {
                BadgedBox(badge = { if (activeDownloads > 0) Badge(containerColor = neo.accent) { Text("$activeDownloads") } }) {
                    Icon(Icons.Rounded.Download, "Downloads", tint = if (downloadsSelected) Color.White else neo.accent, modifier = Modifier.size(30.dp))
                }
            }
        }
        }
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.BarIcon(icon: ImageVector, desc: String, weight: Float, selected: Boolean, onClick: () -> Unit) {
    val neo = LocalNeo.current
    Box(Modifier.weight(weight).fillMaxHeight().clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        if (selected) Box(Modifier.size(44.dp).background(Brush.radialGradient(listOf(neo.accent.copy(alpha = 0.4f), Color.Transparent)), CircleShape))
        Icon(icon, desc, tint = if (selected) Color.White else neo.accent, modifier = Modifier.size(30.dp))
    }
}

@Composable
fun Equalizer(playing: Boolean, color: Color, modifier: Modifier = Modifier) {
    val t = rememberInfiniteTransition(label = "eq")
    val h = List(4) { i ->
        t.animateFloat(0.25f, 1f, infiniteRepeatable(tween(380 + i * 110), RepeatMode.Reverse), label = "b$i")
    }
    Row(modifier.height(18.dp), horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.Bottom) {
        h.forEach { v ->
            Box(Modifier.width(3.dp).fillMaxHeight(if (playing) v.value else 0.25f).background(color, RoundedCornerShape(2.dp)))
        }
    }
}

/** The small floating "music" card from the sketch: thumb, title, seek bar, ◁ ▶ ▷. */
@Composable
fun MiniPlayerCard(onOpenPlayer: () -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    val current by Playback.current.collectAsStateWithLifecycle()
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val loading by Playback.loading.collectAsStateWithLifecycle()
    val buffering by Playback.buffering.collectAsStateWithLifecycle()
    val item = current ?: return
    val prog = rememberProgress()
    var scrub by remember { mutableStateOf<Float?>(null) }

    var dragX by remember { mutableFloatStateOf(0f) }
    var dragYv by remember { mutableFloatStateOf(0f) }
    Column(
        modifier
            .offset(y = 1.dp)
            .graphicsLayer { translationX = dragX * 0.5f; translationY = dragYv.coerceAtMost(0f) * 0.4f }
            .pointerInput(Unit) {
                // Slide gestures: up = open full player, left = next, right = previous.
                detectDragGestures(
                    onDragEnd = {
                        val t = 60.dp.toPx()
                        when {
                            dragYv < -t -> onOpenPlayer()
                            dragX < -t -> Playback.next()
                            dragX > t -> Playback.previous()
                        }
                        dragX = 0f; dragYv = 0f
                    },
                    onDragCancel = { dragX = 0f; dragYv = 0f },
                ) { change, d -> change.consume(); dragX += d.x; dragYv += d.y }
            }
            .clip(slantShape(10.dp))
            .background(Brush.verticalGradient(listOf(neo.card, neo.surface)))
            .border(1.dp, neo.accent, slantShape(10.dp))
            .padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 6.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clickable(onClick = onOpenPlayer)) {
            AsyncImage(
                model = item.thumb, contentDescription = null, contentScale = ContentScale.Crop,
                modifier = Modifier.size(width = 40.dp, height = 24.dp).clip(RoundedCornerShape(4.dp)).border(1.dp, neo.accent, RoundedCornerShape(4.dp))
            )
            Spacer(Modifier.width(8.dp))
            Text(item.title, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.weight(1f).basicMarquee())
            Icon(Icons.Rounded.Close, "Hide", tint = Color.Gray, modifier = Modifier.size(18.dp).clickable(onClick = onClose))
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 2.dp)) {
            Text(Format.time(prog.pos), color = neo.accent, fontSize = 9.sp)
            Box(
                Modifier
                    .weight(1f)
                    .height(18.dp)
                    .padding(horizontal = 6.dp)
                    .pointerInput(prog.dur) {
                        detectTapGestures { o -> if (prog.dur > 0) PlayerHolder.player.seekTo((o.x / size.width * prog.dur).toLong()) }
                    }
                    .pointerInput(prog.dur) {
                        detectHorizontalDragGestures(
                            onDragEnd = { scrub?.let { f -> PlayerHolder.player.seekTo((f * prog.dur).toLong()) }; scrub = null },
                            onDragCancel = { scrub = null },
                        ) { change, _ -> scrub = (change.position.x / size.width).coerceIn(0f, 1f) }
                    }
                    .drawBehind {
                        val y = size.height / 2
                        val f = scrub ?: prog.fraction
                        drawLine(Color.White.copy(alpha = 0.15f), Offset(0f, y), Offset(size.width, y), 3.dp.toPx(), StrokeCap.Round)
                        drawLine(Color.White.copy(alpha = 0.3f), Offset(0f, y), Offset(size.width * prog.bufFraction, y), 3.dp.toPx(), StrokeCap.Round)
                        drawLine(neo.accent, Offset(0f, y), Offset(size.width * f, y), 3.dp.toPx(), StrokeCap.Round)
                        drawCircle(neo.accent, 5.dp.toPx(), Offset(size.width * f, y))
                    }
            )
            Text(Format.time(prog.dur), color = neo.accent, fontSize = 9.sp)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.SkipPrevious, "Previous", tint = neo.accent, modifier = Modifier.size(28.dp).clip(CircleShape).clickable { Playback.previous() })
            Spacer(Modifier.width(18.dp))
            Box(
                Modifier.size(34.dp).clip(CircleShape).background(neo.accent).clickable { Playback.togglePlay() },
                contentAlignment = Alignment.Center
            ) {
                if (loading || buffering) CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.fillMaxSize().padding(6.dp))
                else Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, null, tint = Color.White)
            }
            Spacer(Modifier.width(18.dp))
            Icon(Icons.Rounded.SkipNext, "Next", tint = neo.accent, modifier = Modifier.size(28.dp).clip(CircleShape).clickable { Playback.next() })
        }
    }
}
