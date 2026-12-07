package com.neotube.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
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
import com.neotube.app.data.ResolvedStream
import com.neotube.app.data.VideoItem
import com.neotube.app.download.Downloads
import com.neotube.app.player.Playback
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/** Small bus between the Activity (intents, PiP) and Compose. */
object UiBus {
    val pendingPlay = MutableStateFlow<VideoItem?>(null)
    val openPlayer = MutableStateFlow(0)
    val openDownloads = MutableStateFlow(0)
    val playerOpen = MutableStateFlow(false)
    val pip = MutableStateFlow(false)
}

enum class Screen { HOME, SEARCH, DOWNLOADS }

@Composable
fun AppRoot(vm: HomeViewModel) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val pip by UiBus.pip.collectAsStateWithLifecycle()
    val current by Playback.current.collectAsStateWithLifecycle()
    val active by Downloads.active.collectAsStateWithLifecycle()

    var screen by rememberSaveable { mutableStateOf(Screen.HOME) }
    var tab by rememberSaveable { mutableStateOf(RailTab.TRENDING) }
    var playerOpen by rememberSaveable { mutableStateOf(false) }
    var miniVisible by rememberSaveable { mutableStateOf(true) }
    var linkOpen by remember { mutableStateOf(false) }
    var themeOpen by remember { mutableStateOf(false) }
    var downloadTarget by remember { mutableStateOf<Pair<VideoItem, ResolvedStream?>?>(null) }
    val listStates = remember { RailTab.entries.associateWith { LazyListState() } }
    val scope = androidx.compose.runtime.rememberCoroutineScope()

    fun play(v: VideoItem) {
        Playback.play(ctx, v)
        playerOpen = true
        miniVisible = true
    }

    LaunchedEffect(playerOpen) { UiBus.playerOpen.value = playerOpen }
    val pending by UiBus.pendingPlay.collectAsStateWithLifecycle()
    LaunchedEffect(pending) { pending?.let { play(it); UiBus.pendingPlay.value = null } }
    val openSig by UiBus.openPlayer.collectAsStateWithLifecycle()
    LaunchedEffect(openSig) { if (openSig > 0 && Playback.current.value != null) playerOpen = true }
    val dlSig by UiBus.openDownloads.collectAsStateWithLifecycle()
    LaunchedEffect(dlSig) { if (dlSig > 0) { playerOpen = false; screen = Screen.DOWNLOADS } }
    LaunchedEffect(current) { if (current == null) playerOpen = false }

    if (pip) {
        Box(Modifier.fillMaxSize().background(Color.Black)) { VideoSurface(Modifier.fillMaxSize()) }
        return
    }

    BackHandler(enabled = !playerOpen && screen != Screen.HOME) { screen = Screen.HOME }

    val nav = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottomPad = nav + 96.dp + if (miniVisible && current != null) 100.dp else 0.dp

    Box(Modifier.fillMaxSize().background(neo.bg)) {
        when (screen) {
            Screen.HOME -> HomeScreen(
                vm = vm, tab = tab,
                onTab = { t ->
                    if (t == tab) scope.launch { listStates[t]!!.animateScrollToItem(0) }
                    tab = t
                },
                bottomPad = bottomPad,
                onPlay = ::play,
                onPlayLocal = { Playback.playLocal(ctx, it); playerOpen = true },
                onNeedKey = { themeOpen = true },
                listState = listStates[tab]!!,
            )
            Screen.SEARCH -> SearchScreen(vm, bottomPad, onBack = { screen = Screen.HOME }, onPlay = ::play)
            Screen.DOWNLOADS -> DownloadsScreen(bottomPad, onPlayLocal = { Playback.playLocal(ctx, it); playerOpen = true })
        }

        NeoBottomBar(
            miniVisible = miniVisible,
            activeDownloads = active.count { !it.failed },
            onLink = { linkOpen = true },
            onSearch = { screen = if (screen == Screen.SEARCH) Screen.HOME else Screen.SEARCH },
            onMiniToggle = { miniVisible = !miniVisible },
            onOpenPlayer = { playerOpen = true },
            onTheme = { themeOpen = true },
            onDownloads = { screen = if (screen == Screen.DOWNLOADS) Screen.HOME else Screen.DOWNLOADS },
            searchSelected = screen == Screen.SEARCH,
            downloadsSelected = screen == Screen.DOWNLOADS,
            modifier = Modifier.align(Alignment.BottomCenter),
        )

        AnimatedVisibility(
            visible = playerOpen && current != null,
            enter = slideInVertically(tween(320)) { it } + fadeIn(),
            exit = slideOutVertically(tween(260)) { it } + fadeOut(),
        ) {
            PlayerScreen(
                onMinimize = { playerOpen = false },
                onDownload = { item, rs -> downloadTarget = item to rs },
            )
        }

        if (linkOpen) LinkSheet(
            onDismiss = { linkOpen = false },
            onPlay = { linkOpen = false; play(it) },
            onDownload = { linkOpen = false; downloadTarget = it to null },
        )
        if (themeOpen) ThemeSheet(onDismiss = { themeOpen = false }, onKeyChanged = { vm.reset() })
        downloadTarget?.let { (item, rs) -> DownloadSheet(item, rs, onDismiss = { downloadTarget = null }) }
    }
}
