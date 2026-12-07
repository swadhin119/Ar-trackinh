package com.neotube.app.ui

import android.Manifest
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Audiotrack
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.HighQuality
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Videocam
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.DlKind
import com.neotube.app.data.DownloadOption
import com.neotube.app.data.Format
import com.neotube.app.data.ResolvedStream
import com.neotube.app.data.StreamResolver
import com.neotube.app.data.VideoItem
import com.neotube.app.download.DownloadService
import com.neotube.app.player.Playback

@Composable
private fun SheetTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(bottom = 12.dp))
}

@Composable
fun Chip(text: String, selected: Boolean, onClick: () -> Unit) {
    val neo = LocalNeo.current
    Text(
        text, color = Color.White, fontSize = 13.sp, fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) neo.accent else neo.card)
            .border(1.dp, if (selected) neo.accent2 else Color.White.copy(alpha = 0.08f), CircleShape)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 7.dp)
    )
}

@Composable
private fun ToggleRow(title: String, sub: String, value: Boolean, onChange: (Boolean) -> Unit) {
    val neo = LocalNeo.current
    Row(Modifier.fillMaxWidth().clickable { onChange(!value) }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, fontWeight = FontWeight.SemiBold)
            Text(sub, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Switch(value, onChange, colors = SwitchDefaults.colors(checkedTrackColor = neo.accent))
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun PlayerSettingsSheet(rs: ResolvedStream?, onDismiss: () -> Unit) {
    val neo = LocalNeo.current
    val quality by Playback.quality.collectAsStateWithLifecycle()
    val speed by Playback.speed.collectAsStateWithLifecycle()
    val audioOnly by Playback.audioOnly.collectAsStateWithLifecycle()
    val loop by Playback.loop.collectAsStateWithLifecycle()
    val sleepAt by Playback.sleepAt.collectAsStateWithLifecycle()
    var bg by remember { mutableStateOf(AppPrefs.backgroundPlay) }
    var pip by remember { mutableStateOf(AppPrefs.autoPip) }
    var sb by remember { mutableStateOf(AppPrefs.sponsorBlock) }
    val boost by Playback.boost.collectAsStateWithLifecycle()
    val abA by Playback.abA.collectAsStateWithLifecycle()
    val abB by Playback.abB.collectAsStateWithLifecycle()
    val segs by Playback.segments.collectAsStateWithLifecycle()

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).verticalScroll(rememberScrollState()).navigationBarsPadding().padding(bottom = 16.dp)) {
            SheetTitle("Player settings")
            Text("Volume boost", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(100, 125, 150, 175, 200).forEach { p -> Chip(if (p == 100) "Normal" else "$p%", boost == p) { Playback.setBoost(p) } }
            }
            Spacer(Modifier.height(16.dp))
            Text("A-B repeat", fontWeight = FontWeight.SemiBold)
            Text("Video ka ek hissa baar-baar chalao (gaana seekhne / dance practice ke liye)", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Chip(abA?.let { "A ${Format.time(it)}" } ?: "Set A", abA != null) { Playback.setAB() }
                Chip(abB?.let { "B ${Format.time(it)}" } ?: "Set B", abB != null) { if (abA != null) Playback.setAB() }
                if (abA != null) Chip("Clear", false) { Playback.clearAB() }
            }
            Spacer(Modifier.height(16.dp))
            if (rs != null && rs.qualities.isNotEmpty()) {
                Text("Quality", fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    rs.qualities.forEach { q -> Chip(q.label, !audioOnly && quality == q) { Playback.setQuality(q); Playback.setAudioOnly(false) } }
                }
                Spacer(Modifier.height(16.dp))
            }
            Text("Speed", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(0.25f, 0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f).forEach { s ->
                    Chip(if (s == 1f) "Normal" else "${s}x".replace(".0x", "x"), speed == s) { Playback.setSpeed(s) }
                }
            }
            Spacer(Modifier.height(16.dp))
            Text("Sleep timer", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Chip("Off", sleepAt == null) { Playback.setSleep(0) }
                listOf(15, 30, 45, 60).forEach { m -> Chip("$m min", false) { Playback.setSleep(m) } }
                Chip("Video end", sleepAt == -1L) { Playback.setSleep(-1) }
            }
            sleepAt?.takeIf { it > 0 }?.let {
                Text("Band hoga: ${java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(it))}", color = neo.accent, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
            }
            Spacer(Modifier.height(10.dp))
            HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
            ToggleRow("Audio only", "Sirf audio stream, data aur battery bachata hai", audioOnly) { Playback.setAudioOnly(it) }
            ToggleRow("Background play", "App band/screen off hone par bhi chalta rahe", bg) { bg = it; AppPrefs.backgroundPlay = it }
            ToggleRow("Auto pop-up (PiP)", "Home dabane par chhoti floating window", pip) { pip = it; AppPrefs.autoPip = it }
            ToggleRow("Loop", "Ye video baar-baar chalega", loop) { Playback.setLoop(it) }
            ToggleRow(
                "SponsorBlock",
                if (segs.isEmpty()) "Sponsor / intro / outro apne aap skip" else "Is video mein ${segs.size} segment skip honge (seek bar pe hare)",
                sb
            ) { sb = it; AppPrefs.sponsorBlock = it }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ThemeSheet(onDismiss: () -> Unit, onKeyChanged: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val accent by AppPrefs.accent.collectAsStateWithLifecycle()
    val background by AppPrefs.background.collectAsStateWithLifecycle()
    var key by remember { mutableStateOf(AppPrefs.apiKey) }
    var showKey by remember { mutableStateOf(false) }
    var region by remember { mutableStateOf(AppPrefs.region) }
    var bg by remember { mutableStateOf(AppPrefs.backgroundPlay) }
    var pip by remember { mutableStateOf(AppPrefs.autoPip) }
    var auto by remember { mutableStateOf(AppPrefs.autoplay) }
    var q by remember { mutableStateOf(AppPrefs.quality) }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).verticalScroll(rememberScrollState()).navigationBarsPadding().padding(bottom = 20.dp)) {
            SheetTitle("Theme")
            Text("Accent", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(10.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Accents.forEachIndexed { i, a ->
                    Box(
                        Modifier.size(42.dp).clip(CircleShape).background(Brush.linearGradient(listOf(a.color, a.second)))
                            .border(if (i == accent) 3.dp else 0.dp, Color.White, CircleShape).clickable { AppPrefs.setAccent(i) },
                        contentAlignment = Alignment.Center
                    ) { if (i == accent) Icon(Icons.Rounded.Check, null, tint = Color.White) }
                }
            }
            Text(Accents[accent.coerceIn(Accents.indices)].name, color = neo.accent, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
            Spacer(Modifier.height(14.dp))
            Text("Background", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Backdrops.forEachIndexed { i, b -> Chip(b.name, i == background) { AppPrefs.setBackground(i) } }
            }

            Spacer(Modifier.height(22.dp))
            SheetTitle("Settings")
            Text("Default quality", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(360 to "360p", 480 to "480p", 720 to "720p", 1080 to "1080p", 1440 to "1440p", 0 to "Best").forEach { (h, l) ->
                    Chip(l, q == h) { q = h; AppPrefs.quality = h }
                }
            }
            Spacer(Modifier.height(6.dp))
            ToggleRow("Background play", "Screen off / dusra app kholne par bhi chalta rahe", bg) { bg = it; AppPrefs.backgroundPlay = it }
            ToggleRow("Auto pop-up (PiP)", "Video chalte waqt Home dabao → floating window", pip) { pip = it; AppPrefs.autoPip = it }
            ToggleRow("Autoplay next", "Video khatam hone par agla related video", auto) { auto = it; AppPrefs.autoplay = it }
            val snowOn by AppPrefs.snowFlow.collectAsStateWithLifecycle()
            ToggleRow("Snow effect ❄", "Screen par girti hui baraf", snowOn) { AppPrefs.snow = it }
            var inc by remember { mutableStateOf(AppPrefs.incognito) }
            var sb by remember { mutableStateOf(AppPrefs.sponsorBlock) }
            var dis by remember { mutableStateOf(AppPrefs.dislikes) }
            ToggleRow("Incognito mode 🕶", "History aur searches save nahi honge", inc) { inc = it; AppPrefs.incognito = it }
            ToggleRow("SponsorBlock", "Videos ke sponsor ads, intro, outro apne aap skip", sb) { sb = it; AppPrefs.sponsorBlock = it }
            ToggleRow("Dislike count", "Return YouTube Dislike se dislikes dikhao", dis) { dis = it; AppPrefs.dislikes = it }

            Spacer(Modifier.height(10.dp))
            Text("YouTube Data API v3 key", fontWeight = FontWeight.SemiBold)
            Text("console.cloud.google.com → YouTube Data API v3 enable → Credentials → API key", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(
                value = key, onValueChange = { key = it }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                placeholder = { Text("AIza...") },
                visualTransformation = if (showKey) VisualTransformation.None else PasswordVisualTransformation(),
                trailingIcon = { Text(if (showKey) "Hide" else "Show", color = neo.accent, fontSize = 12.sp, modifier = Modifier.clickable { showKey = !showKey }.padding(8.dp)) },
                colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent, cursorColor = neo.accent),
                shape = RoundedCornerShape(12.dp),
            )
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(
                value = region, onValueChange = { region = it.take(2).uppercase() }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                label = { Text("Region (IN, US, GB...)") },
                colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent, cursorColor = neo.accent),
                shape = RoundedCornerShape(12.dp),
            )
            Spacer(Modifier.height(10.dp))
            Button(
                onClick = {
                    AppPrefs.apiKey = key
                    AppPrefs.region = region
                    onKeyChanged()
                    Toast.makeText(ctx, "Saved ✔", Toast.LENGTH_SHORT).show()
                },
                colors = ButtonDefaults.buttonColors(containerColor = neo.accent),
                modifier = Modifier.fillMaxWidth()
            ) { Text("Save") }
        }
    }
}

/** The "↑" segment: paste / share any YouTube link and play or download it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LinkSheet(onDismiss: () -> Unit, onPlay: (VideoItem) -> Unit, onDownload: (VideoItem) -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    var text by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = runCatching { cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString() }.getOrNull()
        if (Format.videoId(clip) != null && clip != null) text = clip
    }
    val id = Format.videoId(text)
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 20.dp)) {
            SheetTitle("Open link")
            Text("YouTube ka koi bhi link paste karo (video, shorts, youtu.be)", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(10.dp))
            OutlinedTextField(
                value = text, onValueChange = { text = it }, modifier = Modifier.fillMaxWidth(), singleLine = true,
                placeholder = { Text("https://youtu.be/...") },
                trailingIcon = {
                    Icon(Icons.Rounded.ContentPaste, "Paste", tint = neo.accent, modifier = Modifier.clickable {
                        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        text = cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString().orEmpty()
                    })
                },
                colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent, cursorColor = neo.accent),
                shape = RoundedCornerShape(12.dp),
            )
            Spacer(Modifier.height(14.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Button(
                    onClick = { id?.let { onPlay(VideoItem(id = it, title = "Loading…")) } }, enabled = id != null,
                    colors = ButtonDefaults.buttonColors(containerColor = neo.accent), modifier = Modifier.weight(1f)
                ) { Icon(Icons.Rounded.PlayArrow, null); Spacer(Modifier.width(6.dp)); Text("Play") }
                OutlinedButton(onClick = { id?.let { onDownload(VideoItem(id = it, title = "Video")) } }, enabled = id != null, modifier = Modifier.weight(1f)) {
                    Icon(Icons.Rounded.Download, null, tint = neo.accent); Spacer(Modifier.width(6.dp)); Text("Download", color = Color.White)
                }
            }
        }
    }
}

/** Pick a quality and save into the Gallery. Resolves the stream itself when needed. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DownloadSheet(item: VideoItem, known: ResolvedStream?, onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    var rs by remember { mutableStateOf(known) }
    var err by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(item.id) {
        if (rs == null) runCatching { StreamResolver.resolve(item.id) }.onSuccess { rs = it }.onFailure { err = Playback.friendly(it) }
    }
    val needsLegacyPerm = Build.VERSION.SDK_INT < 29 &&
        ctx.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = neo.surface) {
        Column(Modifier.padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 20.dp)) {
            SheetTitle("Download")
            val title = rs?.item?.title ?: item.title
            Text(title, maxLines = 2, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
            Spacer(Modifier.height(12.dp))
            when {
                err != null -> Text(err!!, color = Color(0xFFFF6B6B))
                rs == null -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = neo.accent) }
                rs!!.isLive -> Text("Live stream download nahi ho sakta", color = Color(0xFFFF6B6B))
                rs!!.downloads.isEmpty() -> Text("Koi downloadable format nahi mila", color = Color(0xFFFF6B6B))
                else -> Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    rs!!.downloads.forEach { opt ->
                        DownloadOptionRow(opt) {
                            if (needsLegacyPerm) {
                                (ctx.findActivity())?.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 9)
                                Toast.makeText(ctx, "Storage permission do, phir dobara tap karo", Toast.LENGTH_SHORT).show()
                                return@DownloadOptionRow
                            }
                            if (Build.VERSION.SDK_INT >= 33 && ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                ctx.findActivity()?.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 10)
                            }
                            DownloadService.start(ctx, rs!!.item.copy(thumb = item.thumb.takeIf { item.title != "Video" } ?: rs!!.item.thumb), opt)
                            Toast.makeText(ctx, "Download shuru: ${opt.label}", Toast.LENGTH_SHORT).show()
                            onDismiss()
                        }
                    }
                    Text("Video → Gallery (Movies/NeoTube) · Audio → Music/NeoTube", style = MaterialTheme.typography.labelSmall, color = Color.Gray, modifier = Modifier.padding(top = 4.dp))
                }
            }
        }
    }
}

@Composable
private fun DownloadOptionRow(opt: DownloadOption, onClick: () -> Unit) {
    val neo = LocalNeo.current
    val icon: ImageVector = when (opt.kind) {
        DlKind.AUDIO -> Icons.Rounded.Audiotrack
        DlKind.MERGE -> if (opt.height >= 720) Icons.Rounded.HighQuality else Icons.Rounded.Videocam
        DlKind.MUXED -> Icons.Rounded.Videocam
    }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(neo.card).border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(14.dp))
            .clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(38.dp).clip(CircleShape).background(neo.accent.copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = neo.accent)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(opt.label, fontWeight = FontWeight.Bold)
            Text(opt.detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Icon(Icons.Rounded.Download, null, tint = Color.White)
    }
}
