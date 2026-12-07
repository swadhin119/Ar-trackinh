package com.neotube.app.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.media.AudioManager
import android.os.Build
import android.view.ViewGroup
import androidx.activity.compose.BackHandler
import androidx.annotation.OptIn
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.automirrored.rounded.Comment
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.ThumbDown
import com.neotube.app.data.Account
import com.neotube.app.data.YouTubeApi
import androidx.compose.material.icons.rounded.AspectRatio
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.BrightnessHigh
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Forward10
import androidx.compose.material.icons.rounded.Fullscreen
import androidx.compose.material.icons.rounded.FullscreenExit
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.LockOpen
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PictureInPictureAlt
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Replay10
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import coil.compose.AsyncImage
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Format
import com.neotube.app.data.ResolvedStream
import com.neotube.app.data.VideoItem
import com.neotube.app.player.Playback
import com.neotube.app.player.PlayerHolder
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

fun Context.findActivity(): Activity? {
    var c = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}

private val RESIZE_MODES = listOf("Fit", "Zoom", "Stretch")

@OptIn(UnstableApi::class)
private fun resizeOf(i: Int) = when (i) {
    1 -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
    2 -> AspectRatioFrameLayout.RESIZE_MODE_FILL
    else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
}

/** Only the video surface (also used for picture-in-picture). */
@OptIn(UnstableApi::class)
@Composable
fun VideoSurface(modifier: Modifier = Modifier, resize: Int = 0) {
    AndroidView(
        factory = { ctx ->
            PlayerView(ctx).apply {
                layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
                useController = false
                setShutterBackgroundColor(android.graphics.Color.TRANSPARENT)
                setBackgroundColor(android.graphics.Color.BLACK)
                setKeepContentOnPlayerReset(true)
                player = PlayerHolder.player
                com.neotube.app.player.FrameGrab.view = java.lang.ref.WeakReference(this)
            }
        },
        update = { it.resizeMode = resizeOf(resize) },
        onRelease = { it.player = null },
        modifier = modifier,
    )
}

fun enterPip(activity: Activity?) {
    if (activity == null || Build.VERSION.SDK_INT < 26) return
    runCatching {
        activity.enterPictureInPictureMode(
            android.app.PictureInPictureParams.Builder().setAspectRatio(android.util.Rational(16, 9)).build()
        )
    }
}

@Composable
fun PlayerScreen(
    onMinimize: () -> Unit,
    onDownload: (VideoItem, ResolvedStream?) -> Unit,
    onChannel: (String, String) -> Unit = { _, _ -> },
    onComments: (String) -> Unit = {},
    onPlaylist: (String) -> Unit = {},
    onNeedLogin: () -> Unit = {},
) {
    val ctx = LocalContext.current
    val activity = remember(ctx) { ctx.findActivity() }
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    var fsRequested by remember { mutableStateOf(false) }
    val fullscreen = landscape || fsRequested
    val neo = LocalNeo.current

    val current by Playback.current.collectAsStateWithLifecycle()
    val stream by Playback.stream.collectAsStateWithLifecycle()

    fun setFullscreen(on: Boolean) {
        fsRequested = on
        activity?.requestedOrientation =
            if (on) ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
    }

    // Immersive mode in fullscreen.
    DisposableEffect(fullscreen) {
        val w = activity?.window
        if (w != null) {
            val c = WindowCompat.getInsetsController(w, w.decorView)
            if (fullscreen) {
                c.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                c.hide(WindowInsetsCompat.Type.systemBars())
            } else c.show(WindowInsetsCompat.Type.systemBars())
        }
        onDispose { }
    }
    DisposableEffect(Unit) {
        onDispose {
            activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            activity?.window?.let { WindowCompat.getInsetsController(it, it.decorView).show(WindowInsetsCompat.Type.systemBars()) }
        }
    }

    BackHandler {
        if (fullscreen) setFullscreen(false) else onMinimize()
    }

    val item = current ?: return
    var settingsOpen by remember { mutableStateOf(false) }
    // Slide down on the video to minimize into the mini player.
    var dragY by remember { mutableFloatStateOf(0f) }
    val shownY by animateFloatAsState(dragY, label = "drag")
    val density = LocalDensity.current
    val threshold = with(density) { 140.dp.toPx() }

    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer {
                translationY = shownY.coerceAtLeast(0f)
                alpha = (1f - shownY.coerceAtLeast(0f) / (threshold * 4)).coerceIn(0.3f, 1f)
                val sc = (1f - shownY.coerceAtLeast(0f) / (threshold * 12)).coerceIn(0.85f, 1f)
                scaleX = sc; scaleY = sc
            }
            .background(if (fullscreen) Color.Black else neo.bg)
    ) {
        if (fullscreen) {
            VideoStage(
                Modifier.fillMaxSize(), fullscreen = true, item = item,
                onMinimize = { setFullscreen(false); onMinimize() },
                onFullscreen = { setFullscreen(!fullscreen) },
                onSettings = { settingsOpen = true },
                onPip = { enterPip(activity) },
            )
        } else {
            // Ambient glow: blurred thumbnail bleeding behind the video, for a premium feel.
            AsyncImage(
                model = item.thumb, contentDescription = null, contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxWidth().height(320.dp).alpha(0.55f).then(if (Build.VERSION.SDK_INT >= 31) Modifier.blur(70.dp) else Modifier)
            )
            Box(Modifier.fillMaxWidth().height(320.dp).background(Brush.verticalGradient(listOf(Color.Transparent, neo.bg))))
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                VideoStage(
                    Modifier.fillMaxWidth().aspectRatio(16f / 9f), fullscreen = false, item = item,
                    onMinimize = onMinimize,
                    onFullscreen = { setFullscreen(true) },
                    onSettings = { settingsOpen = true },
                    onPip = { enterPip(activity) },
                    onSlide = { dy -> dragY = (dragY + dy).coerceIn(-threshold, threshold * 4) },
                    onSlideEnd = {
                        when {
                            dragY > threshold -> { dragY = 0f; onMinimize() }
                            dragY < -threshold * 0.6f -> { dragY = 0f; setFullscreen(true) }
                            else -> dragY = 0f
                        }
                    },
                )
                Details(
                    item, stream,
                    onDownload = { onDownload(item, stream) }, onPip = { enterPip(activity) },
                    onChannel = onChannel, onComments = onComments, onPlaylist = onPlaylist, onNeedLogin = onNeedLogin,
                )
            }
        }
        if (settingsOpen) PlayerSettingsSheet(stream, onDismiss = { settingsOpen = false })
    }
}

/** Video + all gestures + premium controls overlay. */
@Composable
private fun VideoStage(
    modifier: Modifier,
    fullscreen: Boolean,
    item: VideoItem,
    onMinimize: () -> Unit,
    onFullscreen: () -> Unit,
    onSettings: () -> Unit,
    onPip: () -> Unit,
    onSlide: (Float) -> Unit = {},
    onSlideEnd: () -> Unit = {},
) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val loading by Playback.loading.collectAsStateWithLifecycle()
    val buffering by Playback.buffering.collectAsStateWithLifecycle()
    val error by Playback.error.collectAsStateWithLifecycle()
    val audioOnly by Playback.audioOnly.collectAsStateWithLifecycle()
    val quality by Playback.quality.collectAsStateWithLifecycle()

    var controls by remember { mutableStateOf(true) }
    var locked by remember { mutableStateOf(false) }
    var resize by remember { mutableIntStateOf(0) }
    var poke by remember { mutableIntStateOf(0) }
    var seekFlash by remember { mutableIntStateOf(0) } // -1 back, +1 fwd
    var seekFlashTick by remember { mutableIntStateOf(0) }
    var hud by remember { mutableStateOf<Pair<ImageVector, Float>?>(null) }
    var toast by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(controls, playing, poke, locked) {
        if (controls && (playing || locked)) { delay(3500); controls = false }
    }
    LaunchedEffect(seekFlashTick) { if (seekFlashTick > 0) { delay(650); seekFlash = 0 } }
    LaunchedEffect(toast) { if (toast != null) { delay(1400); toast = null } }
    LaunchedEffect(Unit) { Playback.events.collect { toast = it } }
    var turbo by remember { mutableStateOf(false) }

    val audio = remember { ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager }
    val activity = remember(ctx) { ctx.findActivity() }

    Box(modifier.background(Color.Black).clip(RoundedCornerShape(if (fullscreen) 0.dp else 0.dp))) {
        VideoSurface(Modifier.fillMaxSize(), resize)

        if (audioOnly) AudioArt(item)

        // Gestures: tap = show/hide, double tap = ±10s, vertical drag = brightness (left) / volume (right).
        Box(
            Modifier
                .fillMaxSize()
                .pointerInput(locked) {
                    detectTapGestures(
                        onPress = {
                            tryAwaitRelease()
                            if (turbo) { turbo = false; PlayerHolder.player.setPlaybackSpeed(Playback.speed.value) }
                        },
                        onLongPress = {
                            if (!locked) { turbo = true; controls = false; PlayerHolder.player.setPlaybackSpeed(2f) }
                        },
                        onTap = { controls = !controls; poke++ },
                        onDoubleTap = { o ->
                            if (locked) return@detectTapGestures
                            val p = PlayerHolder.player
                            if (o.x > size.width / 2) { p.seekTo(p.currentPosition + 10_000); seekFlash = 1 }
                            else { p.seekTo((p.currentPosition - 10_000).coerceAtLeast(0)); seekFlash = -1 }
                            seekFlashTick++
                        }
                    )
                }
                .pointerInput(locked, fullscreen) {
                    if (locked) return@pointerInput
                    if (!fullscreen) {
                        // Portrait: slide down = minimize, slide up = fullscreen.
                        detectVerticalDragGestures(onDragEnd = onSlideEnd, onDragCancel = onSlideEnd) { change, dy ->
                            change.consume(); onSlide(dy)
                        }
                        return@pointerInput
                    }
                    var left = true
                    var value = 0f
                    detectVerticalDragGestures(
                        onDragStart = { o ->
                            left = o.x < size.width / 2
                            value = if (left) {
                                val b = activity?.window?.attributes?.screenBrightness ?: -1f
                                if (b < 0) 0.5f else b
                            } else {
                                audio.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() / audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            }
                        },
                        onDragEnd = { hud = null },
                        onDragCancel = { hud = null },
                    ) { change, dy ->
                        change.consume()
                        value = (value - dy / (size.height * 0.9f)).coerceIn(0f, 1f)
                        if (left) {
                            activity?.window?.let { w ->
                                val a = w.attributes
                                a.screenBrightness = value.coerceAtLeast(0.02f)
                                w.attributes = a
                            }
                            hud = Icons.Rounded.BrightnessHigh to value
                        } else {
                            val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            audio.setStreamVolume(AudioManager.STREAM_MUSIC, (value * max).toInt(), 0)
                            hud = Icons.AutoMirrored.Rounded.VolumeUp to value
                        }
                    }
                }
        )

        // Double-tap ripple
        if (seekFlash != 0) {
            Box(
                Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(0.38f)
                    .align(if (seekFlash > 0) Alignment.CenterEnd else Alignment.CenterStart)
                    .clip(RoundedCornerShape(topStartPercent = if (seekFlash > 0) 50 else 0, bottomStartPercent = if (seekFlash > 0) 50 else 0, topEndPercent = if (seekFlash < 0) 50 else 0, bottomEndPercent = if (seekFlash < 0) 50 else 0))
                    .background(Color.White.copy(alpha = 0.12f)),
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(if (seekFlash > 0) Icons.Rounded.Forward10 else Icons.Rounded.Replay10, null, tint = Color.White, modifier = Modifier.size(34.dp))
                    Text(if (seekFlash > 0) "+10s" else "-10s", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                }
            }
        }

        // Brightness / volume HUD
        hud?.let { (icon, v) ->
            Row(
                Modifier.align(Alignment.TopCenter).padding(top = 18.dp).background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(20.dp)).padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(icon, null, tint = Color.White, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(10.dp))
                Box(Modifier.width(110.dp).height(4.dp).background(Color.White.copy(alpha = 0.25f), CircleShape)) {
                    Box(Modifier.fillMaxWidth(v).fillMaxHeight().background(neo.accent, CircleShape))
                }
                Spacer(Modifier.width(8.dp))
                Text("${(v * 100).toInt()}", color = Color.White, fontSize = 12.sp)
            }
        }

        if (turbo) {
            Row(
                Modifier.align(Alignment.TopCenter).padding(top = 14.dp).background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(20.dp)).padding(horizontal = 14.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) { Text("2x  ▶▶", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 13.sp) }
        }

        toast?.let {
            Text(it, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.align(Alignment.Center).background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(12.dp)).padding(horizontal = 14.dp, vertical = 8.dp))
        }

        if ((loading || buffering) && error == null) {
            GlowSpinner(Modifier.align(Alignment.Center))
        }

        error?.let { msg ->
            Column(
                Modifier.align(Alignment.Center).padding(20.dp).background(Color.Black.copy(alpha = 0.75f), RoundedCornerShape(16.dp)).padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(msg, color = Color.White, fontSize = 13.sp)
                Spacer(Modifier.height(10.dp))
                Row(
                    Modifier.clip(CircleShape).background(neo.accent).clickable { Playback.retry(ctx) }.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Rounded.Replay, null, tint = Color.White, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Retry", color = Color.White, fontWeight = FontWeight.Bold)
                }
            }
        }

        // Controls
        AnimatedVisibility(controls, enter = fadeIn(tween(180)), exit = fadeOut(tween(260)), modifier = Modifier.fillMaxSize()) {
            if (locked) {
                Box(Modifier.fillMaxSize()) {
                    GlassButton(Icons.Rounded.Lock, "Unlock", Modifier.align(Alignment.CenterStart).padding(start = 18.dp)) {
                        locked = false; poke++; toast = "Unlocked"
                    }
                }
            } else {
                Box(
                    Modifier.fillMaxSize().background(
                        Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.65f), 0.35f to Color.Transparent, 0.6f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.8f))
                    )
                ) {
                    // Top row
                    Row(
                        Modifier.fillMaxWidth().align(Alignment.TopCenter).padding(horizontal = 6.dp, vertical = 4.dp)
                            .then(if (fullscreen) Modifier.padding(horizontal = 24.dp, vertical = 10.dp) else Modifier),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        IconBtn(Icons.Rounded.ExpandMore, "Minimize", onMinimize)
                        if (fullscreen) {
                            Column(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                                Text(item.title, color = Color.White, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(item.channel, color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp, maxLines = 1)
                            }
                        } else Spacer(Modifier.weight(1f))
                        val q = when {
                            audioOnly -> "AUDIO"
                            quality == null -> ""
                            quality!!.height >= 2160 -> "4K"
                            quality!!.height >= 1440 -> "2K"
                            quality!!.height >= 1080 -> "FHD"
                            quality!!.height >= 720 -> "HD"
                            else -> quality!!.label
                        }
                        if (q.isNotEmpty()) {
                            Text(
                                q, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Black,
                                modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(Brush.horizontalGradient(listOf(neo.accent, neo.accent2)))
                                    .clickable(onClick = onSettings).padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        }
                        IconBtn(Icons.Rounded.Tune, "Settings", onSettings)
                    }

                    // Center transport
                    Row(Modifier.align(Alignment.Center), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(if (fullscreen) 44.dp else 26.dp)) {
                        IconBtn(Icons.Rounded.SkipPrevious, "Previous", { Playback.previous(); poke++ }, size = 30.dp)
                        IconBtn(Icons.Rounded.Replay10, "Back 10s", {
                            val p = PlayerHolder.player; p.seekTo((p.currentPosition - 10_000).coerceAtLeast(0)); poke++
                        }, size = 30.dp)
                        Box(
                            Modifier
                                .size(if (fullscreen) 76.dp else 62.dp)
                                .drawBehind { drawCircle(Brush.radialGradient(listOf(neo.accent.copy(alpha = 0.55f), Color.Transparent)), radius = size.minDimension) }
                                .clip(CircleShape)
                                .background(Color.White.copy(alpha = 0.14f))
                                .border(1.5.dp, Color.White.copy(alpha = 0.35f), CircleShape)
                                .clickable { Playback.togglePlay(); poke++ },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, "Play/Pause", tint = Color.White, modifier = Modifier.size(if (fullscreen) 44.dp else 36.dp))
                        }
                        IconBtn(Icons.Rounded.Forward10, "Forward 10s", {
                            val p = PlayerHolder.player; p.seekTo(p.currentPosition + 10_000); poke++
                        }, size = 30.dp)
                        IconBtn(Icons.Rounded.SkipNext, "Next", { Playback.next(); poke++ }, size = 30.dp)
                    }

                    // Bottom: time, tools, seek bar
                    Column(
                        Modifier.fillMaxWidth().align(Alignment.BottomCenter)
                            .then(if (fullscreen) Modifier.padding(horizontal = 28.dp, vertical = 14.dp) else Modifier.padding(horizontal = 10.dp))
                    ) {
                        val prog = rememberProgress(controls)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("${Format.time(prog.pos)} / ${if (item.isLive) "LIVE" else Format.time(prog.dur)}", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                            Spacer(Modifier.weight(1f))
                            IconBtn(Icons.Rounded.AspectRatio, "Resize", { resize = (resize + 1) % 3; toast = RESIZE_MODES[resize]; poke++ }, size = 20.dp)
                            IconBtn(Icons.Rounded.LockOpen, "Lock", { locked = true; toast = "Screen locked" }, size = 20.dp)
                            IconBtn(Icons.Rounded.PictureInPictureAlt, "PiP", onPip, size = 20.dp)
                            IconBtn(if (fullscreen) Icons.Rounded.FullscreenExit else Icons.Rounded.Fullscreen, "Fullscreen", onFullscreen, size = 24.dp)
                        }
                        val chapters by Playback.chapters.collectAsStateWithLifecycle()
                        chapters.lastOrNull { it.startMs <= prog.pos }?.let { ch ->
                            Text("• ${ch.title}", color = Color.White.copy(alpha = 0.85f), fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        PremiumSeekBar(prog, onInteract = { poke++ })
                    }
                }
            }
        }
        // Thin progress line when controls are hidden (portrait only).
        if (!controls && !fullscreen) {
            val prog = rememberProgress(true, 500)
            Box(Modifier.align(Alignment.BottomStart).fillMaxWidth(prog.fraction).height(2.dp).background(neo.accent))
        }
    }
}

@Composable
private fun AudioArt(item: VideoItem) {
    val neo = LocalNeo.current
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val t = rememberInfiniteTransition(label = "vinyl")
    val angle by t.animateFloat(0f, 360f, infiniteRepeatable(tween(9000, easing = LinearEasing)), label = "r")
    Box(Modifier.fillMaxSize().background(neo.bg), contentAlignment = Alignment.Center) {
        AsyncImage(item.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().alpha(0.35f).then(if (Build.VERSION.SDK_INT >= 31) Modifier.blur(40.dp) else Modifier))
        Box(
            Modifier.fillMaxHeight(0.7f).aspectRatio(1f).rotate(if (playing) angle else 0f).clip(CircleShape).border(3.dp, neo.accent, CircleShape)
        ) {
            AsyncImage(item.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            Box(Modifier.size(16.dp).align(Alignment.Center).background(neo.bg, CircleShape).border(2.dp, neo.accent, CircleShape))
        }
        Row(Modifier.align(Alignment.BottomCenter).padding(bottom = 44.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Headphones, null, tint = neo.accent, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(4.dp))
            Text("Audio mode · data bachata hai", color = Color.White.copy(alpha = 0.8f), fontSize = 11.sp)
        }
    }
}

@Composable
private fun GlowSpinner(modifier: Modifier) {
    val neo = LocalNeo.current
    Box(modifier.size(64.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(neo.accent.copy(alpha = 0.4f), Color.Transparent)), CircleShape))
        CircularProgressIndicator(color = neo.accent, strokeWidth = 3.dp, strokeCap = StrokeCap.Round, modifier = Modifier.size(42.dp))
    }
}

@Composable
private fun IconBtn(icon: ImageVector, desc: String, onClick: () -> Unit, size: androidx.compose.ui.unit.Dp = 24.dp) {
    Box(Modifier.clip(CircleShape).clickable(onClick = onClick).padding(8.dp), contentAlignment = Alignment.Center) {
        Icon(icon, desc, tint = Color.White, modifier = Modifier.size(size))
    }
}

@Composable
private fun GlassButton(icon: ImageVector, desc: String, modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier.size(48.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.5f)).border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape).clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) { Icon(icon, desc, tint = Color.White) }
}

/** Glowing gradient seek bar with buffered track and a time bubble while scrubbing. */
@Composable
private fun PremiumSeekBar(prog: Progress, onInteract: () -> Unit) {
    val neo = LocalNeo.current
    var scrub by remember { mutableStateOf<Float?>(null) }
    val thumbR by animateFloatAsState(if (scrub != null) 9f else 6f, label = "t")
    val segs by Playback.segments.collectAsStateWithLifecycle()
    val chaps by Playback.chapters.collectAsStateWithLifecycle()
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth().height(34.dp)) {
        val travel = maxWidth - 56.dp
        scrub?.let { f ->
            Text(
                Format.time((f * prog.dur).toLong()), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .offset(x = travel * f)
                    .background(neo.accent, RoundedCornerShape(8.dp))
                    .padding(horizontal = 8.dp, vertical = 2.dp)
            )
        }
        Box(
            Modifier
                .fillMaxWidth()
                .height(24.dp)
                .align(Alignment.BottomCenter)
                .pointerInput(prog.dur) {
                    detectTapGestures { o ->
                        if (prog.dur > 0) PlayerHolder.player.seekTo((o.x / size.width * prog.dur).toLong())
                        onInteract()
                    }
                }
                .pointerInput(prog.dur) {
                    detectHorizontalDragGestures(
                        onDragStart = { o -> scrub = (o.x / size.width).coerceIn(0f, 1f); onInteract() },
                        onDragEnd = {
                            scrub?.let { f -> if (prog.dur > 0) PlayerHolder.player.seekTo((f * prog.dur).toLong()) }
                            scrub = null
                        },
                        onDragCancel = { scrub = null },
                    ) { change, _ ->
                        change.consume()
                        scrub = (change.position.x / size.width).coerceIn(0f, 1f)
                        onInteract()
                    }
                }
                .drawBehind {
                    val y = size.height / 2
                    val h = (if (scrub != null) 5.dp else 3.dp).toPx()
                    val f = scrub ?: prog.fraction
                    drawLine(Color.White.copy(alpha = 0.2f), Offset(0f, y), Offset(size.width, y), h, StrokeCap.Round)
                    drawLine(Color.White.copy(alpha = 0.4f), Offset(0f, y), Offset(size.width * prog.bufFraction, y), h, StrokeCap.Round)
                    if (prog.dur > 0) {
                        segs.forEach { s ->
                            drawLine(Color(0xFF34D399), Offset(size.width * s.startMs / prog.dur, y), Offset(size.width * s.endMs / prog.dur, y), h)
                        }
                        chaps.drop(1).forEach { c ->
                            val x = size.width * c.startMs / prog.dur
                            drawLine(Color.Black, Offset(x, y - h), Offset(x, y + h), 2.dp.toPx())
                        }
                    }
                    if (f > 0f) drawLine(
                        Brush.horizontalGradient(listOf(neo.accent2, neo.accent), endX = size.width * f),
                        Offset(0f, y), Offset(size.width * f, y), h, StrokeCap.Round
                    )
                    val cx = size.width * f
                    drawCircle(neo.accent.copy(alpha = 0.35f), thumbR.dp.toPx() * 1.9f, Offset(cx, y))
                    drawCircle(Color.White, thumbR.dp.toPx(), Offset(cx, y))
                }
        )
    }
}

@Composable
private fun Details(
    item: VideoItem,
    rs: ResolvedStream?,
    onDownload: () -> Unit,
    onPip: () -> Unit,
    onChannel: (String, String) -> Unit,
    onComments: (String) -> Unit,
    onPlaylist: (String) -> Unit,
    onNeedLogin: () -> Unit,
) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val scope = rememberCoroutineScope()
    val saved by AppPrefs.saved.collectAsStateWithLifecycle()
    val isSaved = saved.any { it.id == item.id }
    val audioOnly by Playback.audioOnly.collectAsStateWithLifecycle()
    val loop by Playback.loop.collectAsStateWithLifecycle()
    val loading by Playback.loading.collectAsStateWithLifecycle()
    val offline by Playback.offline.collectAsStateWithLifecycle()
    val votes by Playback.votes.collectAsStateWithLifecycle()
    val chapters by Playback.chapters.collectAsStateWithLifecycle()
    val user by Account.user.collectAsStateWithLifecycle()
    var expanded by remember { mutableStateOf(false) }
    var autoplay by remember { mutableStateOf(AppPrefs.autoplay) }
    var rating by remember(item.id) { mutableStateOf("none") }
    LaunchedEffect(item.id, user) {
        if (user != null && !offline) rating = runCatching { YouTubeApi.myRating(item.id) }.getOrDefault("none")
    }

    fun rate(r: String) {
        if (user == null) { onNeedLogin(); return }
        val newR = if (rating == r) "none" else r
        val old = rating
        rating = newR
        scope.launch {
            runCatching { YouTubeApi.rate(item.id, newR) }.onFailure {
                rating = old
                android.widget.Toast.makeText(ctx, it.message, android.widget.Toast.LENGTH_SHORT).show()
            }
        }
    }

    val likeCount = rs?.likes?.takeIf { it > 0 } ?: votes?.likes
    LazyColumn(contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 40.dp), modifier = Modifier.navigationBarsPadding()) {
        item {
            Column(Modifier.animateContentSize().clickable { expanded = !expanded }) {
                Text(item.title, style = MaterialTheme.typography.titleMedium, maxLines = if (expanded) 6 else 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(4.dp))
                val meta = listOf(Format.views(item.views), item.published).filter { it.isNotEmpty() }.joinToString(" • ")
                Text(meta + if (rs != null && rs.description.isNotEmpty()) "  ...more" else "", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        item {
            LazyRow(Modifier.padding(vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (!offline) {
                    item { Pill(Icons.Rounded.ThumbUp, likeCount?.let { Format.count(it) } ?: "Like", rating == "like") { rate("like") } }
                    item { Pill(Icons.Rounded.ThumbDown, votes?.dislikes?.let { Format.count(it) } ?: "Dislike", rating == "dislike") { rate("dislike") } }
                    item { Pill(Icons.AutoMirrored.Rounded.Comment, "Comments", false) { onComments(item.id) } }
                    item { Pill(Icons.Rounded.Download, "Download", true, highlight = true, onClick = onDownload) }
                }
                item {
                    Pill(if (isSaved) Icons.Rounded.Bookmark else Icons.Rounded.BookmarkBorder, if (isSaved) "Saved" else "Save", isSaved) { AppPrefs.toggleSaved(item) }
                }
                if (!offline) item {
                    Pill(Icons.AutoMirrored.Rounded.PlaylistAdd, "Playlist", false) { if (user == null) onNeedLogin() else onPlaylist(item.id) }
                }
                item {
                    Pill(Icons.Rounded.CameraAlt, "Screenshot", false) {
                        com.neotube.app.player.FrameGrab.capture(ctx, item.title) { ok ->
                            android.widget.Toast.makeText(ctx, if (ok) "Frame Gallery mein save ✔ (Pictures/NeoTube)" else "Screenshot nahi hua", android.widget.Toast.LENGTH_SHORT).show()
                        }
                    }
                }
                item { Pill(Icons.Rounded.Headphones, "Audio only", audioOnly) { Playback.setAudioOnly(!audioOnly) } }
                item { Pill(Icons.Rounded.PictureInPictureAlt, "Pop-up", false, onClick = onPip) }
                item { Pill(Icons.Rounded.Repeat, "Loop", loop) { Playback.setLoop(!loop) } }
                item {
                    Pill(Icons.Rounded.Share, "Share", false) {
                        ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, item.url), "Share"))
                    }
                }
            }
        }
        item {
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(neo.card.copy(alpha = 0.7f))
                    .clickable(enabled = item.channelId.isNotEmpty()) { onChannel(item.channelId, item.channel) }.padding(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Avatar(item.channelAvatar, 40.dp)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(item.channel, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    if (rs != null && rs.subscribers > 0) Text("${Format.count(rs.subscribers)} subscribers", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (item.channelId.isNotEmpty() && !offline) SubscribeButton(item.channelId, onNeedLogin)
            }
        }
        if (chapters.isNotEmpty()) item {
            Column(Modifier.padding(top = 12.dp)) {
                SectionTitle("Chapters · ${chapters.size}")
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(chapters) { c ->
                        Column(
                            Modifier.width(150.dp).clip(RoundedCornerShape(12.dp)).background(neo.card)
                                .clickable { PlayerHolder.player.seekTo(c.startMs) }.padding(10.dp)
                        ) {
                            Text(Format.time(c.startMs), color = neo.accent, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                            Text(c.title, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
        if (expanded && rs != null && rs.description.isNotEmpty()) item {
            Text(
                rs.description, style = MaterialTheme.typography.bodySmall, color = Color(0xFFD1D1D6),
                modifier = Modifier.padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(neo.card.copy(alpha = 0.6f)).padding(12.dp)
            )
        }
        item {
            SectionTitle("Up next", Modifier.padding(top = 10.dp)) {
                Text("Autoplay", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.width(6.dp))
                Switch(
                    checked = autoplay, onCheckedChange = { autoplay = it; AppPrefs.autoplay = it },
                    colors = SwitchDefaults.colors(checkedTrackColor = neo.accent)
                )
            }
        }
        when {
            rs != null -> items(rs.related, key = { "r" + it.id }) { v -> VideoRow(v, { Playback.play(ctx, v) }) }
            loading -> item { LoadingCards(2) }
            offline -> item { MessageBox("Offline video chal raha hai", icon = Icons.Rounded.Download) }
        }
    }
}

@Composable
private fun Pill(icon: ImageVector, text: String, active: Boolean, highlight: Boolean = false, onClick: () -> Unit) {
    val neo = LocalNeo.current
    val bg = when {
        highlight -> Brush.horizontalGradient(listOf(neo.accent, neo.accent2))
        active -> Brush.horizontalGradient(listOf(neo.accent.copy(alpha = 0.35f), neo.accent.copy(alpha = 0.2f)))
        else -> Brush.horizontalGradient(listOf(neo.card, neo.card))
    }
    Row(
        Modifier.clip(CircleShape).background(bg).border(1.dp, if (active || highlight) neo.accent else Color.White.copy(alpha = 0.08f), CircleShape)
            .clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(17.dp))
        Spacer(Modifier.width(6.dp))
        Text(text, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
    }
}
