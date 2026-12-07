package com.neotube.app.ui

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Comment
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.ThumbDown
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Format
import com.neotube.app.data.VideoItem
import com.neotube.app.player.Playback

/** Full-screen vertical slider: swipe up/down to the next/previous short. */
@Composable
fun ShortsScreen(
    vm: HomeViewModel,
    bottomPad: Dp,
    onBack: () -> Unit,
    onComments: (VideoItem) -> Unit,
    onDownload: (VideoItem) -> Unit,
    onOpenFull: () -> Unit,
    onChannel: (String, String) -> Unit,
    onNeedKey: () -> Unit,
) {
    val ctx = LocalContext.current
    val apiKey by AppPrefs.apiKeyFlow.collectAsStateWithLifecycle()
    val src = Source.Shorts
    val feed = vm.feed(src)
    LaunchedEffect(apiKey, feed.loaded) { if (!vm.feed(src).loaded) vm.load(src) }
    BackHandler(onBack = onBack)
    DisposableEffect(Unit) { onDispose { if (Playback.shorts.value) Playback.pause() } }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (feed.items.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                when {
                    feed.error == "NO_KEY" -> MessageBox("Shorts ke liye API key chahiye", action = "API key daalo", onAction = onNeedKey)
                    feed.error != null -> MessageBox(feed.error, action = "Retry", onAction = { vm.load(src, refresh = true) })
                    else -> CircularProgressIndicator(color = LocalNeo.current.accent)
                }
            }
        } else {
            val items = feed.items
            val pager = rememberPagerState { items.size }
            LaunchedEffect(pager.settledPage, items.size) {
                val it = items.getOrNull(pager.settledPage) ?: return@LaunchedEffect
                if (Playback.current.value?.id != it.id || !Playback.shorts.value) Playback.play(ctx, it, addToBack = false, shortsMode = true)
                if (pager.settledPage >= items.size - 4 && feed.canLoadMore) vm.load(src)
            }
            VerticalPager(pager, Modifier.fillMaxSize(), key = { items[it].id }, beyondViewportPageCount = 1) { page ->
                ShortPage(items[page], active = page == pager.settledPage, bottomPad, onComments, onDownload, onOpenFull, onChannel)
            }
        }
        Row(Modifier.statusBarsPadding().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.clip(CircleShape).clickable(onClick = onBack).padding(8.dp)) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back", tint = Color.White) }
            Text("Shorts", fontWeight = FontWeight.Black, fontSize = 20.sp)
            Spacer(Modifier.width(8.dp))
            Text("↕ swipe", color = LocalNeo.current.accent, fontSize = 12.sp)
        }
    }
}

@Composable
private fun ShortPage(
    item: VideoItem,
    active: Boolean,
    bottomPad: Dp,
    onComments: (VideoItem) -> Unit,
    onDownload: (VideoItem) -> Unit,
    onOpenFull: () -> Unit,
    onChannel: (String, String) -> Unit,
) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val current by Playback.current.collectAsStateWithLifecycle()
    val loading by Playback.loading.collectAsStateWithLifecycle()
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val votes by Playback.votes.collectAsStateWithLifecycle()
    val mine = active && current?.id == item.id

    Box(Modifier.fillMaxSize().pointerInput(mine) { detectTapGestures(onTap = { if (mine) Playback.togglePlay() }) }) {
        AsyncImage(item.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        if (mine && !loading) VideoSurface(Modifier.fillMaxSize())
        if (mine && loading) CircularProgressIndicator(color = neo.accent, modifier = Modifier.align(Alignment.Center))
        if (mine && !loading && !playing) Icon(Icons.Rounded.PlayArrow, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.align(Alignment.Center).size(72.dp))

        Box(Modifier.fillMaxWidth().height(320.dp).align(Alignment.BottomCenter).background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.85f)))))

        Column(Modifier.align(Alignment.BottomStart).padding(start = 14.dp, end = 86.dp, bottom = bottomPad + 8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clickable { if (item.channelId.isNotEmpty()) onChannel(item.channelId, item.channel) }) {
                Avatar(item.channelAvatar, 32.dp)
                Spacer(Modifier.width(8.dp))
                Text("@" + item.channel, fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
            Spacer(Modifier.height(6.dp))
            Text(item.title, fontSize = 14.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
            if (item.views >= 0) Text(Format.views(item.views), fontSize = 12.sp, color = Color.White.copy(alpha = 0.7f))
        }
        Column(
            Modifier.align(Alignment.BottomEnd).padding(end = 8.dp, bottom = bottomPad + 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            val v = if (mine) votes else null
            SideAction(Icons.Rounded.ThumbUp, v?.let { Format.count(it.likes) } ?: "Like") {}
            SideAction(Icons.Rounded.ThumbDown, v?.let { Format.count(it.dislikes) } ?: "Dislike") {}
            SideAction(Icons.AutoMirrored.Rounded.Comment, "Comments") { onComments(item) }
            SideAction(Icons.Rounded.Download, "Save") { onDownload(item) }
            SideAction(Icons.Rounded.Share, "Share") {
                ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://youtube.com/shorts/${item.id}"), "Share"))
            }
            SideAction(Icons.Rounded.OpenInFull, "Player") { if (mine) onOpenFull() }
        }
    }
}

@Composable
private fun SideAction(icon: ImageVector, label: String, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clip(CircleShape).clickable(onClick = onClick)) {
        Box(Modifier.size(46.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
            Icon(icon, label, tint = Color.White, modifier = Modifier.size(24.dp))
        }
        Text(label, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
    }
}
