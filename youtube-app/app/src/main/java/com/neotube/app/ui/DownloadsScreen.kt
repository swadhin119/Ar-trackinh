package com.neotube.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Audiotrack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.PhotoLibrary
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil.compose.AsyncImage
import com.neotube.app.data.Format
import com.neotube.app.download.DownloadEntry
import com.neotube.app.download.DownloadService
import com.neotube.app.download.Downloads

@Composable
fun DownloadsScreen(bottomPad: Dp, onPlayLocal: (DownloadEntry) -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    val active by Downloads.active.collectAsStateWithLifecycle()
    val done by Downloads.done.collectAsStateWithLifecycle()

    LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(start = 14.dp, end = 14.dp, bottom = bottomPad)) {
        item {
            Column(Modifier.padding(top = 18.dp, bottom = 10.dp)) {
                Brand()
                Text("Downloads", style = MaterialTheme.typography.headlineMedium)
            }
        }
        if (active.isEmpty() && done.isEmpty()) item {
            MessageBox("Koi download nahi hai.\nVideo kholo → Download → quality chuno. File seedha Gallery mein save hogi.", icon = Icons.Rounded.Download)
        }
        if (active.isNotEmpty()) {
            item { SectionTitle("Downloading") }
            items(active, key = { it.key }) { t ->
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 6.dp).clip(RoundedCornerShape(14.dp)).background(neo.card).padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    AsyncImage(t.item.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.size(width = 86.dp, height = 48.dp).clip(RoundedCornerShape(8.dp)))
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(t.item.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold)
                        Text("${t.option.label} · ${t.status}", style = MaterialTheme.typography.bodySmall, color = if (t.failed) Color(0xFFFF6B6B) else MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2)
                        Spacer(Modifier.height(6.dp))
                        LinearProgressIndicator(
                            progress = { t.progress }, color = neo.accent, trackColor = Color.White.copy(alpha = 0.1f),
                            modifier = Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp))
                        )
                    }
                    IconButton(onClick = { if (t.failed) Downloads.drop(t.key) else DownloadService.cancel(ctx, t.key) }) {
                        Icon(Icons.Rounded.Close, "Cancel")
                    }
                }
            }
        }
        if (done.isNotEmpty()) {
            item { SectionTitle("Saved in Gallery · ${done.size}") }
            items(done, key = { it.uri }) { d -> DoneRow(d, onPlayLocal) }
        }
    }
}

@Composable
private fun DoneRow(d: DownloadEntry, onPlayLocal: (DownloadEntry) -> Unit) {
    val ctx = LocalContext.current
    val neo = LocalNeo.current
    var menu by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().padding(vertical = 5.dp).clip(RoundedCornerShape(14.dp)).clickable { onPlayLocal(d) }.padding(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box {
            AsyncImage(d.thumb, null, contentScale = ContentScale.Crop, modifier = Modifier.size(width = 128.dp, height = 72.dp).clip(RoundedCornerShape(10.dp)))
            if (d.isAudio) Icon(
                Icons.Rounded.Audiotrack, null, tint = Color.White,
                modifier = Modifier.align(Alignment.Center).background(neo.accent, RoundedCornerShape(50)).padding(4.dp).size(16.dp)
            )
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(d.title, maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium)
            Text(listOf(d.label, Format.bytes(d.size), d.channel).filter { it.isNotEmpty() }.joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
        }
        Box {
            IconButton(onClick = { menu = true }) { Icon(Icons.Rounded.MoreVert, "More") }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                DropdownMenuItem(text = { Text(if (d.isAudio) "Music app mein kholo" else "Gallery mein kholo") }, leadingIcon = { Icon(Icons.Rounded.PhotoLibrary, null) }, onClick = {
                    menu = false
                    runCatching {
                        ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(d.uri), d.mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                    }
                })
                DropdownMenuItem(text = { Text("Share") }, leadingIcon = { Icon(Icons.Rounded.Share, null) }, onClick = {
                    menu = false
                    runCatching {
                        ctx.startActivity(Intent.createChooser(
                            Intent(Intent.ACTION_SEND).setType(d.mime).putExtra(Intent.EXTRA_STREAM, Uri.parse(d.uri)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), "Share"))
                    }
                })
                DropdownMenuItem(text = { Text("Delete") }, leadingIcon = { Icon(Icons.Rounded.Delete, null) }, onClick = {
                    menu = false
                    Downloads.remove(ctx, d)
                })
            }
        }
    }
}
