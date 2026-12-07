package com.neotube.app.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.VideoLibrary
import androidx.compose.material.icons.rounded.Whatshot
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.VideoItem
import com.neotube.app.download.DownloadEntry
import com.neotube.app.download.Downloads

private fun RailTab.icon(): ImageVector = when (this) {
    RailTab.TRENDING -> Icons.Rounded.Whatshot
    RailTab.MUSIC -> Icons.Rounded.MusicNote
    RailTab.GAMING -> Icons.Rounded.SportsEsports
    RailTab.LIBRARY -> Icons.Rounded.VideoLibrary
}

/** The four outlined circles on the left edge of the sketch. */
@Composable
fun LeftRail(selected: RailTab, onSelect: (RailTab) -> Unit, modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    Column(
        modifier.width(78.dp).fillMaxHeight().statusBarsPadding().padding(top = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(26.dp)
    ) {
        RailTab.entries.forEach { tab ->
            val sel = tab == selected
            val scale by animateFloatAsState(if (sel) 1.08f else 1f, spring(dampingRatio = 0.45f), label = "s")
            val fill by animateColorAsState(if (sel) neo.accent else Color.Transparent, label = "f")
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Box(contentAlignment = Alignment.Center) {
                    if (sel) Box(Modifier.size(78.dp).background(Brush.radialGradient(listOf(neo.accent.copy(alpha = 0.45f), Color.Transparent)), CircleShape))
                    Box(
                        Modifier
                            .scale(scale)
                            .size(56.dp)
                            .background(Brush.linearGradient(listOf(fill, if (sel) neo.accent2 else Color.Transparent)), CircleShape)
                            .border(1.4.dp, if (sel) neo.accent2 else neo.accent, CircleShape)
                            .clickable(remember { MutableInteractionSource() }, null) { onSelect(tab) },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(tab.icon(), tab.title, tint = if (sel) Color.White else neo.accent, modifier = Modifier.size(24.dp))
                    }
                }
                Spacer(Modifier.height(2.dp))
                Text(tab.title, style = MaterialTheme.typography.labelSmall, color = if (sel) Color.White else Color(0xFF8E8E93))
            }
        }
    }
}

@Composable
fun Brand(modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    Text(
        buildAnnotatedString {
            withStyle(SpanStyle(color = Color.White)) { append("Neo") }
            withStyle(SpanStyle(color = neo.accent)) { append("Tube") }
        },
        fontWeight = FontWeight.Black, fontSize = 22.sp, letterSpacing = (-0.5).sp, modifier = modifier
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    vm: HomeViewModel,
    tab: RailTab,
    onTab: (RailTab) -> Unit,
    bottomPad: Dp,
    onPlay: (VideoItem) -> Unit,
    onPlayLocal: (DownloadEntry) -> Unit,
    onNeedKey: () -> Unit,
    listState: LazyListState,
) {
    val apiKey by AppPrefs.apiKeyFlow.collectAsStateWithLifecycle()
    Row(Modifier.fillMaxSize()) {
        LeftRail(tab, onTab)
        Box(Modifier.weight(1f).fillMaxHeight()) {
            if (tab == RailTab.LIBRARY) {
                LibraryPane(bottomPad, onPlay, onPlayLocal)
            } else {
                val feed = vm.feed(tab)
                LaunchedEffect(tab, apiKey, feed.loaded) { if (!vm.feed(tab).loaded) vm.load(tab) }
                val nearEnd by remember(listState) {
                    derivedStateOf {
                        val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
                        last >= listState.layoutInfo.totalItemsCount - 4
                    }
                }
                LaunchedEffect(nearEnd, feed.canLoadMore) { if (nearEnd && feed.canLoadMore) vm.load(tab) }

                PullToRefreshBox(isRefreshing = feed.loading && feed.items.isNotEmpty(), onRefresh = { vm.load(tab, refresh = true) }) {
                    LazyColumn(
                        state = listState,
                        contentPadding = PaddingValues(start = 6.dp, end = 14.dp, bottom = bottomPad),
                        modifier = Modifier.fillMaxSize().statusBarsPadding()
                    ) {
                        item(key = "hdr") {
                            Column(Modifier.padding(top = 18.dp, bottom = 14.dp)) {
                                Brand()
                                Text(tab.title, style = MaterialTheme.typography.headlineMedium)
                            }
                        }
                        when {
                            feed.error == "NO_KEY" -> item {
                                MessageBox(
                                    "YouTube Data API v3 key chahiye.\nGoogle Cloud Console → APIs → \"YouTube Data API v3\" enable karo → Credentials → API key banao, phir yahan daalo.",
                                    icon = Icons.Rounded.Key, action = "API key daalo", onAction = onNeedKey
                                )
                            }
                            feed.items.isEmpty() && feed.error != null -> item {
                                MessageBox(feed.error, action = "Retry", onAction = { vm.load(tab, refresh = true) })
                            }
                            feed.items.isEmpty() -> item { LoadingCards() }
                        }
                        items(feed.items, key = { it.id }) { v -> VideoCard(v, onClick = { onPlay(v) }) }
                        if (feed.items.isNotEmpty() && feed.loading) item {
                            Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator(color = LocalNeo.current.accent, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LibraryPane(bottomPad: Dp, onPlay: (VideoItem) -> Unit, onPlayLocal: (DownloadEntry) -> Unit) {
    val history by AppPrefs.history.collectAsStateWithLifecycle()
    val saved by AppPrefs.saved.collectAsStateWithLifecycle()
    val downloads by Downloads.done.collectAsStateWithLifecycle()
    LazyColumn(
        contentPadding = PaddingValues(start = 6.dp, end = 14.dp, bottom = bottomPad),
        modifier = Modifier.fillMaxSize().statusBarsPadding()
    ) {
        item {
            Column(Modifier.padding(top = 18.dp, bottom = 8.dp)) {
                Brand()
                Text("Library", style = MaterialTheme.typography.headlineMedium)
            }
        }
        if (history.isEmpty() && saved.isEmpty() && downloads.isEmpty()) item {
            MessageBox("Abhi kuch nahi hai. Videos dekho, save karo ya download karo, sab yahan dikhega.", icon = Icons.Rounded.VideoLibrary)
        }
        if (saved.isNotEmpty()) {
            item { SectionTitle("Saved · ${saved.size}") }
            items(saved.take(30), key = { "s" + it.id }) { VideoRow(it, { onPlay(it) }) }
        }
        if (downloads.isNotEmpty()) {
            item { SectionTitle("Offline · ${downloads.size}") }
            items(downloads.take(10), key = { "d" + it.uri }) { d ->
                VideoRow(
                    VideoItem(d.videoId, d.title, d.channel, thumb = d.thumb, duration = d.label),
                    { onPlayLocal(d) },
                    trailing = { Icon(Icons.Rounded.DownloadDone, null, tint = LocalNeo.current.accent, modifier = Modifier.padding(4.dp).size(18.dp)) }
                )
            }
        }
        if (history.isNotEmpty()) {
            item {
                SectionTitle("History", trailing = { TextButton(onClick = { AppPrefs.clearHistory() }) { Text("Clear") } })
            }
            items(history.take(60), key = { "h" + it.id }) { VideoRow(it, { onPlay(it) }) }
        }
        item { Spacer(Modifier.height(8.dp)) }
        item {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(8.dp)) {
                Icon(Icons.Rounded.History, null, tint = Color.Gray, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Icon(Icons.Rounded.Bookmark, null, tint = Color.Gray, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(6.dp))
                Text("Sab kuch sirf aapke phone mein save hota hai", style = MaterialTheme.typography.labelSmall, color = Color.Gray)
            }
        }
    }
}
