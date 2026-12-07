package com.neotube.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Logout
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Login
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.Account
import com.neotube.app.data.Comment
import com.neotube.app.data.Format
import com.neotube.app.data.SignInStep
import com.neotube.app.data.VideoItem
import com.neotube.app.data.YouTubeApi
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccountSheet(onDismiss: () -> Unit, onChanged: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val user by Account.user.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    fun handle(step: SignInStep, launch: (IntentSenderRequest) -> Unit) {
        when (step) {
            is SignInStep.NeedsUi -> launch(IntentSenderRequest.Builder(step.intent).build())
            SignInStep.Done -> { busy = false; error = null; onChanged(); Toast.makeText(ctx, "Login ho gaya ✔", Toast.LENGTH_SHORT).show() }
            is SignInStep.Failed -> { busy = false; error = step.message }
        }
    }

    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r ->
        scope.launch { handle(Account.complete(ctx, r.data)) { } }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).verticalScroll(rememberScrollState()).navigationBarsPadding().padding(bottom = 20.dp)) {
            Text("Account", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(bottom = 14.dp))
            if (user != null) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(user!!.avatar, 56.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(user!!.name, fontWeight = FontWeight.Bold, fontSize = 18.sp)
                        Text("YouTube se connected", color = neo.accent, fontSize = 12.sp)
                    }
                }
                Spacer(Modifier.height(14.dp))
                Text("• Subs tab: aapke subscriptions ki nayi videos\n• Library: liked videos aur playlists\n• Player: Like / Dislike / Subscribe / playlist mein add", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
                Spacer(Modifier.height(16.dp))
                OutlinedButton(onClick = { scope.launch { Account.signOut(); onChanged() } }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.AutoMirrored.Rounded.Logout, null, tint = Color.White); Spacer(Modifier.width(8.dp)); Text("Logout", color = Color.White)
                }
            } else {
                Text("Google account se login karo: subscriptions, liked videos, playlists, like aur subscribe sab app mein.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(14.dp))
                Button(
                    onClick = { busy = true; error = null; scope.launch { handle(Account.begin(ctx)) { launcher.launch(it) } } },
                    enabled = !busy, colors = ButtonDefaults.buttonColors(containerColor = neo.accent), modifier = Modifier.fillMaxWidth().height(48.dp)
                ) {
                    if (busy) CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                    else { Icon(Icons.Rounded.Login, null); Spacer(Modifier.width(8.dp)); Text("Google se login karo", fontWeight = FontWeight.Bold) }
                }
                error?.let { Text(it, color = Color(0xFFFF6B6B), fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp)) }
                Spacer(Modifier.height(18.dp))
                Text("Ek baar ka setup (Google Cloud Console)", fontWeight = FontWeight.Bold)
                Text(
                    "1. Wahi project kholo jisme API key banayi thi\n" +
                        "2. APIs & Services → OAuth consent screen → External → app ka naam daalo → Test users mein apna Gmail add karo\n" +
                        "3. Credentials → Create credentials → OAuth client ID → type: Android\n" +
                        "4. Neeche ka package name aur SHA-1 paste karo → Create\n" +
                        "5. 2-3 minute baad yahan login dabao",
                    color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp, modifier = Modifier.padding(top = 6.dp)
                )
                Spacer(Modifier.height(10.dp))
                CopyRow("Package name", ctx.packageName)
                CopyRow("SHA-1", remember { Account.signingSha1(ctx) })
            }
        }
    }
}

@Composable
private fun CopyRow(label: String, value: String) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    Row(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).clip(RoundedCornerShape(10.dp)).background(neo.card).clickable {
            (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText(label, value))
            Toast.makeText(ctx, "$label copy ho gaya", Toast.LENGTH_SHORT).show()
        }.padding(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(label, fontSize = 11.sp, color = neo.accent)
            Text(value, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
        }
        Icon(Icons.Rounded.ContentCopy, "Copy", tint = Color.Gray, modifier = Modifier.size(18.dp))
    }
}

/** Subscribe / Subscribed toggle (needs login). */
@Composable
fun SubscribeButton(channelId: String, onNeedLogin: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val user by Account.user.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var subId by remember(channelId) { mutableStateOf<String?>(null) }
    var busy by remember(channelId) { mutableStateOf(false) }
    LaunchedEffect(channelId, user) {
        if (user != null && channelId.isNotEmpty()) subId = runCatching { YouTubeApi.subscriptionId(channelId) }.getOrNull()
    }
    val subscribed = subId != null
    Row(
        Modifier.clip(CircleShape)
            .background(if (subscribed) Brush.horizontalGradient(listOf(neo.card, neo.card)) else Brush.horizontalGradient(listOf(neo.accent, neo.accent2)))
            .clickable(enabled = !busy) {
                if (user == null) { onNeedLogin(); return@clickable }
                busy = true
                scope.launch {
                    runCatching {
                        if (subscribed) { YouTubeApi.unsubscribe(subId!!); subId = null }
                        else subId = YouTubeApi.subscribe(channelId) ?: "?"
                    }.onFailure { Toast.makeText(ctx, it.message, Toast.LENGTH_SHORT).show() }
                    busy = false
                }
            }
            .padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (subscribed) { Icon(Icons.Rounded.NotificationsActive, null, modifier = Modifier.size(16.dp)); Spacer(Modifier.width(4.dp)) }
        Text(if (subscribed) "Subscribed" else "Subscribe", fontWeight = FontWeight.Bold, fontSize = 13.sp)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CommentsSheet(videoId: String, onDismiss: () -> Unit) {
    val neo = LocalNeo.current
    var order by remember { mutableStateOf("relevance") }
    var list by remember { mutableStateOf<List<Comment>>(emptyList()) }
    var next by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(videoId, order) {
        loading = true; error = null; list = emptyList()
        runCatching { YouTubeApi.comments(videoId, order, null) }
            .onSuccess { list = it.first; next = it.second }.onFailure { error = it.message }
        loading = false
    }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = neo.surface) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding()) {
            Row(Modifier.padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Comments", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                Chip("Top", order == "relevance") { order = "relevance" }
                Spacer(Modifier.width(6.dp))
                Chip("Newest", order == "time") { order = "time" }
            }
            LazyColumn(Modifier.fillMaxWidth().height(520.dp), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)) {
                if (error != null) item { MessageBox(error!!) }
                items(list) { c ->
                    Row(Modifier.padding(vertical = 8.dp)) {
                        Avatar(c.avatar, 34.dp)
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text("${c.author} · ${c.ago}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(c.text, fontSize = 14.sp)
                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                                Icon(Icons.Rounded.ThumbUp, null, tint = Color.Gray, modifier = Modifier.size(13.dp))
                                Spacer(Modifier.width(4.dp))
                                Text(if (c.likes > 0) Format.count(c.likes) else "", fontSize = 12.sp, color = Color.Gray)
                                if (c.replies > 0) Text("   ${c.replies} replies", fontSize = 12.sp, color = neo.accent)
                            }
                        }
                    }
                }
                if (loading) item { Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = neo.accent) } }
                else if (next != null) item {
                    Text("Aur comments", color = neo.accent, fontWeight = FontWeight.Bold, modifier = Modifier.fillMaxWidth().clickable {
                        val token = next
                        loading = true
                        scope.launch {
                            runCatching { YouTubeApi.comments(videoId, order, token) }.onSuccess { list = list + it.first; next = it.second }
                            loading = false
                        }
                    }.padding(16.dp))
                }
            }
        }
    }
}

/** Add the current video to one of the user's playlists. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlaylistPickerSheet(vm: HomeViewModel, videoId: String, onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { if (vm.playlists.isEmpty()) vm.loadPlaylists() }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 16.dp)) {
            Text("Playlist mein add karo", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(bottom = 10.dp))
            if (vm.playlists.isEmpty()) Text("Koi playlist nahi mili (YouTube pe pehle playlist banao)", color = Color.Gray)
            vm.playlists.forEach { p ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).clickable {
                        scope.launch {
                            runCatching { YouTubeApi.addToPlaylist(p.id, videoId) }
                                .onSuccess { Toast.makeText(ctx, "\"${p.title}\" mein add ho gaya", Toast.LENGTH_SHORT).show(); onDismiss() }
                                .onFailure { Toast.makeText(ctx, it.message, Toast.LENGTH_SHORT).show() }
                        }
                    }.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    AsyncImage(p.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.size(width = 64.dp, height = 36.dp).clip(RoundedCornerShape(6.dp)).background(neo.card))
                    Spacer(Modifier.width(10.dp))
                    Text(p.title, modifier = Modifier.weight(1f))
                    Text("${p.count}", color = Color.Gray, fontSize = 12.sp)
                }
            }
        }
    }
}

/** Generic list page: liked videos, a playlist… */
@Composable
fun CollectionScreen(vm: HomeViewModel, title: String, src: Source, bottomPad: Dp, onBack: () -> Unit, onPlay: (VideoItem) -> Unit, onNeedKey: () -> Unit) {
    val neo = LocalNeo.current
    val feed = vm.feed(src)
    val list = rememberLazyListState()
    LaunchedEffect(src.key) { if (!vm.feed(src).loaded) vm.load(src) }
    rememberLoadMore(list, feed.canLoadMore) { vm.load(src) }
    BackHandler(onBack = onBack)
    LazyColumn(state = list, modifier = Modifier.fillMaxSize().background(neo.bg).statusBarsPadding(), contentPadding = PaddingValues(start = 12.dp, end = 12.dp, bottom = bottomPad)) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 10.dp)) {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back") }
                Text(title, style = MaterialTheme.typography.titleLarge)
            }
        }
        feedItems(feed, onPlay, { vm.load(src, refresh = true) }, onNeedKey)
    }
}

/** Channel page: banner, avatar, subscribers, subscribe button and all uploads. */
@Composable
fun ChannelScreen(vm: HomeViewModel, id: String, title: String, bottomPad: Dp, onBack: () -> Unit, onPlay: (VideoItem) -> Unit, onNeedLogin: () -> Unit, onNeedKey: () -> Unit) {
    val neo = LocalNeo.current
    val src = Source.ChannelSrc(id)
    val feed = vm.feed(src)
    val info = vm.channelInfo[id]
    val list = rememberLazyListState()
    LaunchedEffect(id) { vm.loadChannel(id); if (!vm.feed(src).loaded) vm.load(src) }
    rememberLoadMore(list, feed.canLoadMore) { vm.load(src) }
    BackHandler(onBack = onBack)
    LazyColumn(state = list, modifier = Modifier.fillMaxSize().background(neo.bg), contentPadding = PaddingValues(bottom = bottomPad)) {
        item {
            Box {
                Box(Modifier.fillMaxWidth().aspectRatio(3.2f).background(Brush.linearGradient(listOf(neo.accent.copy(alpha = 0.5f), neo.bg)))) {
                    if (info?.banner != null) AsyncImage(info.banner + "=w1280", null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                }
                IconButton(onClick = onBack, modifier = Modifier.statusBarsPadding().padding(4.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.45f))) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back")
                }
            }
            Row(Modifier.padding(horizontal = 16.dp).offset(y = (-22).dp), verticalAlignment = Alignment.Bottom) {
                Avatar(info?.avatar, 76.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(info?.title ?: title, fontWeight = FontWeight.Black, fontSize = 20.sp, maxLines = 1)
                    val meta = listOfNotNull(
                        info?.subscribers?.takeIf { it >= 0 }?.let { "${Format.count(it)} subscribers" },
                        info?.videoCount?.takeIf { it >= 0 }?.let { "$it videos" }
                    ).joinToString(" · ")
                    Text(meta, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                SubscribeButton(id, onNeedLogin)
            }
        }
        item { Column(Modifier.padding(horizontal = 12.dp)) { SectionTitle("Videos") } }
        item { Spacer(Modifier.height(0.dp)) }
        items(feed.items, key = { it.id }) { v -> Box(Modifier.padding(horizontal = 12.dp)) { VideoRow(v, { onPlay(v) }) } }
        if (feed.items.isEmpty()) item { Column(Modifier.padding(horizontal = 12.dp)) { if (feed.error == "NO_KEY") MessageBox("API key chahiye", action = "API key daalo", onAction = onNeedKey) else if (feed.error != null) MessageBox(feed.error, action = "Retry", onAction = { vm.load(src, refresh = true) }) else LoadingCards(2) } }
    }
}
