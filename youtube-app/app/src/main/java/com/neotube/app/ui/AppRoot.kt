package com.neotube.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.ResolvedStream
import com.neotube.app.data.VideoItem
import com.neotube.app.download.Downloads
import com.neotube.app.player.Playback
import kotlinx.coroutines.flow.MutableStateFlow

/** Small bus between the Activity (intents, PiP) and Compose. */
object UiBus {
    val pendingPlay = MutableStateFlow<VideoItem?>(null)
    val openPlayer = MutableStateFlow(0)
    val openDownloads = MutableStateFlow(0)
    val playerOpen = MutableStateFlow(false)
    val pip = MutableStateFlow(false)
}

enum class Screen { HOME, SEARCH, DOWNLOADS }

sealed interface Overlay {
    data class ChannelPage(val id: String, val title: String) : Overlay
    data class Collection(val title: String, val src: Source) : Overlay
    data object LikedSongs : Overlay
    data class LocalPlaylistPage(val id: String) : Overlay
    data object Subs : Overlay
}

@Composable
fun AppRoot(vm: HomeViewModel) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val pip by UiBus.pip.collectAsStateWithLifecycle()
    val current by Playback.current.collectAsStateWithLifecycle()
    val inShorts by Playback.shorts.collectAsStateWithLifecycle()
    val active by Downloads.active.collectAsStateWithLifecycle()

    var screen by rememberSaveable { mutableStateOf(Screen.HOME) }
    var tab by rememberSaveable { mutableStateOf(RailTab.HOME) }
    var playerOpen by rememberSaveable { mutableStateOf(false) }
    var nowPlayingOpen by rememberSaveable { mutableStateOf(false) }
    var addSongTo by remember { mutableStateOf<VideoItem?>(null) }
    val musicMode by Playback.musicMode.collectAsStateWithLifecycle()
    var miniVisible by rememberSaveable { mutableStateOf(true) }
    var navOpen by rememberSaveable { mutableStateOf(false) }
    val snow by AppPrefs.snowFlow.collectAsStateWithLifecycle()
    var linkOpen by remember { mutableStateOf(false) }
    var themeOpen by remember { mutableStateOf(false) }
    var accountOpen by remember { mutableStateOf(false) }
    var commentsFor by remember { mutableStateOf<String?>(null) }
    var playlistFor by remember { mutableStateOf<String?>(null) }
    var downloadTarget by remember { mutableStateOf<Pair<VideoItem, ResolvedStream?>?>(null) }
    val overlays = remember { mutableStateListOf<Overlay>() }
    var scrollTop by remember { mutableIntStateOf(0) }

    fun play(v: VideoItem) {
        Playback.play(ctx, v)
        playerOpen = true
        miniVisible = true
    }
    fun openChannel(id: String, title: String) {
        if (id.isEmpty()) return
        playerOpen = false
        nowPlayingOpen = false
        overlays.add(Overlay.ChannelPage(id, title))
    }
    fun openPlayerUi() { if (Playback.musicMode.value) nowPlayingOpen = true else playerOpen = true }
    val music = remember {
        MusicCallbacks(
            openNowPlaying = { nowPlayingOpen = true; miniVisible = true },
            addToPlaylist = { addSongTo = it },
            download = { downloadTarget = it to null },
            openOverlay = { overlays.add(it) },
            openChannel = { id, t -> openChannel(id, t) },
        )
    }

    LaunchedEffect(playerOpen) { UiBus.playerOpen.value = playerOpen }
    val pending by UiBus.pendingPlay.collectAsStateWithLifecycle()
    LaunchedEffect(pending) { pending?.let { play(it); UiBus.pendingPlay.value = null } }
    val openSig by UiBus.openPlayer.collectAsStateWithLifecycle()
    LaunchedEffect(openSig) { if (openSig > 0 && Playback.current.value != null) openPlayerUi() }
    val dlSig by UiBus.openDownloads.collectAsStateWithLifecycle()
    LaunchedEffect(dlSig) { if (dlSig > 0) { playerOpen = false; screen = Screen.DOWNLOADS } }
    LaunchedEffect(current) { if (current == null) { playerOpen = false; nowPlayingOpen = false } }

    if (pip) {
        Box(Modifier.fillMaxSize().background(Color.Black)) { VideoSurface(Modifier.fillMaxSize()) }
        return
    }

    val shortsTab = screen == Screen.HOME && tab == RailTab.SHORTS && overlays.isEmpty()
    BackHandler(enabled = !playerOpen && !nowPlayingOpen && overlays.isEmpty() && screen != Screen.HOME) { screen = Screen.HOME }

    val nav = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val showMini = miniVisible && current != null && !(shortsTab && inShorts)
    val bottomPad = nav + if (showMini) 130.dp else 90.dp

    val actions = HomeActions(
        onPlay = ::play,
        onPlayLocal = { Playback.playLocal(ctx, it); playerOpen = true },
        onNeedKey = { themeOpen = true },
        onAccount = { accountOpen = true },
        onChannel = ::openChannel,
        onCollection = { t, src -> overlays.add(Overlay.Collection(t, src)) },
        onSubs = { overlays.add(Overlay.Subs) },
    )

    CompositionLocalProvider(LocalMusic provides music) {
    Box(Modifier.fillMaxSize().background(neo.bg)) {
        when {
            shortsTab -> ShortsScreen(
                vm, nav + 90.dp,
                onBack = { tab = RailTab.HOME },
                onComments = { commentsFor = it.id },
                onDownload = { downloadTarget = it to null },
                onOpenFull = { playerOpen = true },
                onChannel = ::openChannel,
                onNeedKey = { themeOpen = true },
            )
            screen == Screen.HOME -> HomeScreen(
                vm, tab,
                onTab = { t -> if (t == tab) scrollTop++; tab = t },
                bottomPad = bottomPad, a = actions, scrollTopSignal = scrollTop,
            )
            screen == Screen.SEARCH -> SearchScreen(vm, bottomPad, onBack = { screen = Screen.HOME }, onPlay = ::play)
            else -> DownloadsScreen(bottomPad, onPlayLocal = { Playback.playLocal(ctx, it); playerOpen = true })
        }

        overlays.lastOrNull()?.let { ov ->
            val back = { overlays.removeAt(overlays.lastIndex); Unit }
            when (ov) {
                is Overlay.ChannelPage -> ChannelScreen(vm, ov.id, ov.title, bottomPad, back, ::play, { accountOpen = true }, { themeOpen = true })
                is Overlay.Collection -> CollectionScreen(vm, ov.title, ov.src, bottomPad, back, ::play, { accountOpen = true })
                Overlay.LikedSongs -> {
                    val liked by com.neotube.app.data.MusicLib.liked.collectAsStateWithLifecycle()
                    SongListScreen("Liked songs", liked, null, bottomPad, back)
                }
                is Overlay.LocalPlaylistPage -> {
                    val pls by com.neotube.app.data.MusicLib.playlists.collectAsStateWithLifecycle()
                    val pl = pls.firstOrNull { it.id == ov.id }
                    if (pl == null) LaunchedEffect(Unit) { back() } else SongListScreen(pl.name, pl.items, pl.id, bottomPad, back)
                }
                Overlay.Subs -> SubsScreen(vm, bottomPad, actions, back)
            }
        }

        // Snow falls over the pages but never over the players, and never blocks touches.
        if (snow && !playerOpen && !nowPlayingOpen) SnowOverlay()

        // Menu open: dim the page, side panel slides in from the left.
        AnimatedVisibility(navOpen, enter = fadeIn(), exit = fadeOut()) {
            Box(
                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.55f))
                    .clickable(remember { MutableInteractionSource() }, null) { navOpen = false }
            )
        }
        AnimatedVisibility(
            navOpen,
            enter = slideInHorizontally { -it } + fadeIn(),
            exit = slideOutHorizontally { -it } + fadeOut(),
        ) {
            FloatingRail(
                selected = tab,
                onSelect = { t ->
                    navOpen = false
                    overlays.clear()
                    screen = Screen.HOME
                    if (t == tab) scrollTop++
                    tab = t
                },
            )
        }

        NeoBottomBar(
            miniVisible = showMini,
            activeDownloads = active.count { !it.failed },
            expanded = navOpen,
            onOrb = { navOpen = true },
            onLink = { navOpen = false; linkOpen = true },
            onSearch = { navOpen = false; overlays.clear(); if (tab == RailTab.SHORTS) tab = RailTab.HOME; screen = if (screen == Screen.SEARCH) Screen.HOME else Screen.SEARCH },
            onMiniToggle = { miniVisible = !miniVisible },
            onOpenPlayer = { openPlayerUi() },
            onTheme = { navOpen = false; themeOpen = true },
            onDownloads = { navOpen = false; overlays.clear(); if (tab == RailTab.SHORTS) tab = RailTab.HOME; screen = if (screen == Screen.DOWNLOADS) Screen.HOME else Screen.DOWNLOADS },
            searchSelected = screen == Screen.SEARCH,
            downloadsSelected = screen == Screen.DOWNLOADS,
            modifier = Modifier.align(Alignment.BottomCenter),
        )

        BackHandler(enabled = navOpen) { navOpen = false }

        AnimatedVisibility(
            visible = playerOpen && current != null,
            enter = slideInVertically(tween(320)) { it } + fadeIn(),
            exit = slideOutVertically(tween(260)) { it } + fadeOut(),
        ) {
            PlayerScreen(
                onMinimize = { playerOpen = false },
                onDownload = { item, rs -> downloadTarget = item to rs },
                onChannel = ::openChannel,
                onComments = { commentsFor = it },
                onPlaylist = { playlistFor = it },
                onNeedLogin = { accountOpen = true },
            )
        }

        AnimatedVisibility(
            visible = nowPlayingOpen && current != null && !playerOpen,
            enter = slideInVertically(tween(340)) { it } + fadeIn(),
            exit = slideOutVertically(tween(260)) { it } + fadeOut(),
        ) {
            NowPlayingScreen(onClose = { nowPlayingOpen = false }, onVideo = { nowPlayingOpen = false; playerOpen = true })
        }

        if (linkOpen) LinkSheet(
            onDismiss = { linkOpen = false },
            onPlay = { linkOpen = false; play(it) },
            onDownload = { linkOpen = false; downloadTarget = it to null },
        )
        if (themeOpen) ThemeSheet(onDismiss = { themeOpen = false }, onKeyChanged = { vm.reset() })
        if (accountOpen) AccountSheet(onDismiss = { accountOpen = false }, onChanged = { vm.reset() })
        commentsFor?.let { CommentsSheet(it, onDismiss = { commentsFor = null }) }
        playlistFor?.let { PlaylistPickerSheet(vm, it, onDismiss = { playlistFor = null }) }
        downloadTarget?.let { (item, rs) -> DownloadSheet(item, rs, onDismiss = { downloadTarget = null }) }
        addSongTo?.let { LocalPlaylistSheet(it) { addSongTo = null } }
    }
    }
}
