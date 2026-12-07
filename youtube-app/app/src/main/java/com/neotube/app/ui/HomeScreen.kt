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
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistPlay
import androidx.compose.material.icons.rounded.DownloadDone
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Login
import androidx.compose.material.icons.rounded.Slideshow
import androidx.compose.material.icons.rounded.Subscriptions
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.material.icons.rounded.VideoLibrary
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.Account
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.CATEGORIES
import com.neotube.app.data.Channel
import com.neotube.app.data.VideoItem
import com.neotube.app.download.DownloadEntry
import com.neotube.app.download.Downloads
import kotlinx.coroutines.launch

private fun RailTab.icon(): ImageVector = when (this) {
    RailTab.HOME -> Icons.Rounded.Home
    RailTab.SHORTS -> Icons.Rounded.Slideshow
    RailTab.MUSIC -> Icons.Rounded.LibraryMusic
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

/** Brand + title + account avatar (tap = account sheet). */
@Composable
fun ScreenHeader(title: String, onAccount: () -> Unit) {
    val user by Account.user.collectAsStateWithLifecycle()
    val neo = LocalNeo.current
    Row(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Brand()
            Text(title, style = MaterialTheme.typography.headlineMedium)
        }
        Box(Modifier.clip(CircleShape).clickable(onClick = onAccount)) {
            if (user != null) Avatar(user!!.avatar, 40.dp)
            else Box(Modifier.size(40.dp).border(1.4.dp, neo.accent, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Login, "Login", tint = neo.accent, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** Shared feed rendering: errors, shimmer, cards, paging. */
fun LazyListScope.feedItems(feed: FeedUi, onPlay: (VideoItem) -> Unit, onRetry: () -> Unit, onNeedKey: () -> Unit, onChannel: ((String, String) -> Unit)? = null, hero: Boolean = false) {
    when {
        feed.error == "NO_KEY" -> item {
            MessageBox(
                "YouTube Data API v3 key chahiye.\nGoogle Cloud Console → APIs → \"YouTube Data API v3\" enable karo → Credentials → API key banao, phir yahan daalo.",
                icon = Icons.Rounded.Key, action = "API key daalo", onAction = onNeedKey
            )
        }
        feed.error == "LOGIN" -> item { MessageBox("Iske liye Google account se login karo", icon = Icons.Rounded.Login, action = "Login", onAction = onNeedKey) }
        feed.items.isEmpty() && feed.error != null -> item { MessageBox(feed.error, action = "Retry", onAction = onRetry) }
        feed.items.isEmpty() && !feed.loaded -> item { LoadingCards() }
        feed.items.isEmpty() -> item { MessageBox("Kuch nahi mila", icon = Icons.Rounded.VideoLibrary) }
    }
    val useHero = hero && feed.items.size >= 8
    if (useHero) item(key = "hero") { HeroSlider(feed.items.take(6), onPlay, Modifier.padding(horizontal = 0.dp)) }
    items(if (useHero) feed.items.drop(6) else feed.items, key = { it.id }) { v ->
        VideoCard(v, onClick = { onPlay(v) }, onChannel = onChannel?.let { cb -> { cb(v.channelId, v.channel) } })
    }
    if (feed.items.isNotEmpty() && feed.loading) item {
        Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = LocalNeo.current.accent, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
        }
    }
}

@Composable
fun rememberLoadMore(state: LazyListState, canLoad: Boolean, load: () -> Unit) {
    val nearEnd by remember(state) {
        derivedStateOf { (state.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0) >= state.layoutInfo.totalItemsCount - 4 }
    }
    LaunchedEffect(nearEnd, canLoad) { if (nearEnd && canLoad) load() }
}

class HomeActions(
    val onPlay: (VideoItem) -> Unit,
    val onPlayLocal: (DownloadEntry) -> Unit,
    val onNeedKey: () -> Unit,
    val onAccount: () -> Unit,
    val onChannel: (String, String) -> Unit,
    val onCollection: (String, Source) -> Unit,
    val onSubs: () -> Unit = {},
)

@Composable
fun HomeScreen(vm: HomeViewModel, tab: RailTab, onTab: (RailTab) -> Unit, bottomPad: Dp, a: HomeActions, scrollTopSignal: Int) {
    // The side menu now floats over the content (see FloatingRail), so pages use the full width.
    Row(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f).fillMaxHeight()) {
            when (tab) {
                RailTab.LIBRARY -> LibraryPane(vm, bottomPad, a)
                RailTab.MUSIC -> MusicScreen(vm, bottomPad, a.onAccount, a.onNeedKey)
                else -> HomePane(vm, bottomPad, a, scrollTopSignal)
            }
        }
    }
}

/** Category chips + horizontal pager: slide left/right between categories. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HomePane(vm: HomeViewModel, bottomPad: Dp, a: HomeActions, scrollTopSignal: Int) {
    val apiKey by AppPrefs.apiKeyFlow.collectAsStateWithLifecycle()
    val pager = rememberPagerState { CATEGORIES.size }
    val scope = rememberCoroutineScope()
    val chips = rememberLazyListState()
    val states = remember { mutableMapOf<Int, LazyListState>() }
    LaunchedEffect(pager.currentPage) { chips.animateScrollToItem((pager.currentPage - 1).coerceAtLeast(0)) }
    LaunchedEffect(scrollTopSignal) { if (scrollTopSignal > 0) states[pager.currentPage]?.animateScrollToItem(0) }

    Column(Modifier.fillMaxSize().statusBarsPadding().padding(end = 14.dp, start = 14.dp)) {
        ScreenHeader(CATEGORIES[pager.currentPage].title.let { if (it == "All") "Trending" else it }, a.onAccount)
        LazyRow(state = chips, horizontalArrangement = Arrangement.spacedBy(8.dp), contentPadding = PaddingValues(bottom = 10.dp)) {
            itemsIndexed(CATEGORIES) { i, c ->
                Chip(c.title, pager.currentPage == i) { scope.launch { pager.animateScrollToPage(i) } }
            }
        }
        HorizontalPager(pager, Modifier.fillMaxSize(), beyondViewportPageCount = 0, key = { it }) { page ->
            val src = Source.Category(CATEGORIES[page].id)
            val feed = vm.feed(src)
            val list = rememberLazyListState()
            androidx.compose.runtime.SideEffect { states[page] = list }
            LaunchedEffect(src.key, apiKey, feed.loaded) { if (!vm.feed(src).loaded) vm.load(src) }
            rememberLoadMore(list, feed.canLoadMore) { vm.load(src) }
            PullToRefreshBox(isRefreshing = feed.loading && feed.items.isNotEmpty(), onRefresh = { vm.load(src, refresh = true) }) {
                LazyColumn(state = list, contentPadding = PaddingValues(bottom = bottomPad), modifier = Modifier.fillMaxSize()) {
                    feedItems(feed, a.onPlay, { vm.load(src, refresh = true) }, a.onNeedKey, a.onChannel, hero = true)
                }
            }
        }
    }
}

/** Subscriptions page, opened from Library. */
@Composable
fun SubsScreen(vm: HomeViewModel, bottomPad: Dp, a: HomeActions, onBack: () -> Unit) {
    androidx.activity.compose.BackHandler(onBack = onBack)
    Box(Modifier.fillMaxSize().background(LocalNeo.current.bg)) { SubsPane(vm, bottomPad, a) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SubsPane(vm: HomeViewModel, bottomPad: Dp, a: HomeActions) {
    val user by Account.user.collectAsStateWithLifecycle()
    val list = rememberLazyListState()
    LaunchedEffect(user) { if (user != null) vm.loadSubs() }
    val feed = vm.subsFeed
    PullToRefreshBox(isRefreshing = feed.loading && feed.loaded, onRefresh = { vm.loadSubs(refresh = true) }) {
        LazyColumn(state = list, contentPadding = PaddingValues(start = 14.dp, end = 14.dp, bottom = bottomPad), modifier = Modifier.fillMaxSize().statusBarsPadding()) {
            item { ScreenHeader("Subscriptions", a.onAccount) }
            if (user == null) {
                item {
                    MessageBox(
                        "Apne YouTube subscriptions, liked videos aur playlists dekhne ke liye Google account se login karo.",
                        icon = Icons.Rounded.Subscriptions, action = "Login", onAction = a.onAccount
                    )
                }
                return@LazyColumn
            }
            if (vm.subs.isNotEmpty()) item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp), contentPadding = PaddingValues(vertical = 6.dp)) {
                    items(vm.subs, key = { it.id }) { ch -> ChannelBubble(ch) { a.onChannel(ch.id, ch.title) } }
                }
                Spacer(Modifier.height(10.dp))
            }
            if (feed.loading && feed.items.isEmpty()) item { LoadingCards() }
            else feedItems(feed, a.onPlay, { vm.loadSubs(refresh = true) }, a.onAccount, a.onChannel)
        }
    }
}

@Composable
private fun ChannelBubble(ch: Channel, onClick: () -> Unit) {
    Column(Modifier.width(64.dp).clip(RoundedCornerShape(10.dp)).clickable(onClick = onClick), horizontalAlignment = Alignment.CenterHorizontally) {
        Avatar(ch.avatar, 54.dp)
        Spacer(Modifier.height(4.dp))
        Text(ch.title, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, color = Color(0xFFD1D1D6))
    }
}

@Composable
private fun LibraryPane(vm: HomeViewModel, bottomPad: Dp, a: HomeActions) {
    val history by AppPrefs.history.collectAsStateWithLifecycle()
    val saved by AppPrefs.saved.collectAsStateWithLifecycle()
    val downloads by Downloads.done.collectAsStateWithLifecycle()
    val user by Account.user.collectAsStateWithLifecycle()
    val neo = LocalNeo.current
    LaunchedEffect(user) { if (user != null && vm.playlists.isEmpty()) vm.loadPlaylists() }
    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, bottom = bottomPad),
        modifier = Modifier.fillMaxSize().statusBarsPadding()
    ) {
        item { ScreenHeader("Library", a.onAccount) }
        if (user != null) {
            item { SectionTitle("Your YouTube") }
            item { LibraryRow(Icons.Rounded.Subscriptions, "Subscriptions", "Channels aur naye videos") { a.onSubs() } }
            item { LibraryRow(Icons.Rounded.ThumbUp, "Liked videos", "YouTube account se") { a.onCollection("Liked videos", Source.Liked) } }
            items(vm.playlists, key = { "p" + it.id }) { p ->
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(RoundedCornerShape(12.dp)).clickable { a.onCollection(p.title, Source.PlaylistSrc(p.id)) }.padding(4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(Modifier.size(width = 96.dp, height = 54.dp).clip(RoundedCornerShape(8.dp)).background(neo.card)) {
                        AsyncImage(p.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                        Box(Modifier.fillMaxHeight().width(34.dp).align(Alignment.CenterEnd).background(Color.Black.copy(alpha = 0.65f)), contentAlignment = Alignment.Center) {
                            Text("${p.count}", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Spacer(Modifier.width(10.dp))
                    Text(p.title, fontWeight = FontWeight.SemiBold, maxLines = 2, modifier = Modifier.weight(1f))
                }
            }
        }
        if (history.isEmpty() && saved.isEmpty() && downloads.isEmpty() && user == null) item {
            MessageBox("Abhi kuch nahi hai. Videos dekho, save karo ya download karo, sab yahan dikhega.", icon = Icons.Rounded.VideoLibrary)
        }
        if (saved.isNotEmpty()) {
            item { SectionTitle("Saved · ${saved.size}") }
            items(saved.take(30), key = { "s" + it.id }) { VideoRow(it, { a.onPlay(it) }) }
        }
        if (downloads.isNotEmpty()) {
            item { SectionTitle("Offline · ${downloads.size}") }
            items(downloads.take(10), key = { "d" + it.uri }) { d ->
                VideoRow(
                    VideoItem(d.videoId, d.title, d.channel, thumb = d.thumb, duration = d.label),
                    { a.onPlayLocal(d) },
                    trailing = { Icon(Icons.Rounded.DownloadDone, null, tint = neo.accent, modifier = Modifier.padding(4.dp).size(18.dp)) }
                )
            }
        }
        if (history.isNotEmpty()) {
            item { SectionTitle("History", trailing = { TextButton(onClick = { AppPrefs.clearHistory() }) { Text("Clear") } }) }
            items(history.take(60), key = { "h" + it.id }) { VideoRow(it, { a.onPlay(it) }) }
        }
    }
}

@Composable
private fun LibraryRow(icon: ImageVector, title: String, sub: String, onClick: () -> Unit) {
    val neo = LocalNeo.current
    Row(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(RoundedCornerShape(12.dp)).background(neo.card).clickable(onClick = onClick).padding(12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(40.dp).clip(CircleShape).background(neo.accent.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) { Icon(icon, null, tint = neo.accent) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontWeight = FontWeight.SemiBold)
            Text(sub, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Icon(Icons.AutoMirrored.Rounded.PlaylistPlay, null, tint = Color.Gray)
    }
}
