package com.neotube.app.ui

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.collectIsDraggedAsState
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.neotube.app.data.StreamResolver
import com.neotube.app.data.VideoItem
import kotlinx.coroutines.delay
import kotlin.math.absoluteValue

/** Auto-sliding 3D carousel of the top videos. */
@Composable
fun HeroSlider(items: List<VideoItem>, onPlay: (VideoItem) -> Unit, modifier: Modifier = Modifier) {
    if (items.isEmpty()) return
    val neo = LocalNeo.current
    val pager = rememberPagerState { items.size }
    val dragged by pager.interactionSource.collectIsDraggedAsState()
    // Warm up the first video so tapping it starts fast.
    LaunchedEffect(items.first().id) { delay(1500); StreamResolver.prefetch(items.first().id) }
    LaunchedEffect(dragged, items.size) {
        if (dragged) return@LaunchedEffect
        while (true) {
            delay(4500)
            pager.animateScrollToPage((pager.currentPage + 1) % items.size)
        }
    }
    Column(modifier.fillMaxWidth().padding(bottom = 14.dp)) {
        HorizontalPager(
            pager,
            contentPadding = PaddingValues(horizontal = 26.dp),
            pageSpacing = 10.dp,
            key = { items[it].id },
        ) { page ->
            val v = items[page]
            val off = ((pager.currentPage - page) + pager.currentPageOffsetFraction)
            val a = off.absoluteValue.coerceAtMost(1f)
            Box(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(16f / 10f)
                    .graphicsLayer {
                        val s = 1f - 0.12f * a
                        scaleX = s; scaleY = s
                        alpha = 1f - 0.45f * a
                        rotationY = off * 10f
                        cameraDistance = 14f * density
                    }
                    .shadow(22.dp, RoundedCornerShape(26.dp), ambientColor = neo.accent, spotColor = neo.accent)
                    .clip(RoundedCornerShape(26.dp))
                    .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(26.dp))
                    .clickable { onPlay(v) }
            ) {
                AsyncImage(
                    v.thumb, null, contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().graphicsLayer { translationX = off * 60f; scaleX = 1.12f; scaleY = 1.12f }
                )
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.35f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.92f))))
                Row(Modifier.align(Alignment.TopStart).padding(12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        if (v.isLive) "● LIVE" else "#${page + 1} TRENDING", fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp,
                        modifier = Modifier.background(if (v.isLive) Color(0xFFFF3B30) else neo.accent, RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                    if (v.duration.isNotEmpty()) Text(
                        v.duration, fontSize = 10.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }
                Row(Modifier.align(Alignment.BottomStart).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(v.title, fontWeight = FontWeight.Black, fontSize = 17.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, lineHeight = 21.sp)
                        Spacer(Modifier.height(2.dp))
                        Text(v.channel, fontSize = 12.sp, color = Color.White.copy(alpha = 0.75f), maxLines = 1)
                    }
                    Spacer(Modifier.width(10.dp))
                    Box(
                        Modifier.size(46.dp).background(Color.White.copy(alpha = 0.2f), CircleShape).border(1.dp, Color.White.copy(alpha = 0.5f), CircleShape),
                        contentAlignment = Alignment.Center
                    ) { Icon(Icons.Rounded.PlayArrow, "Play", tint = Color.White, modifier = Modifier.size(28.dp)) }
                }
            }
        }
        Spacer(Modifier.height(10.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
            repeat(items.size) { i ->
                val w by animateDpAsState(if (i == pager.currentPage) 22.dp else 6.dp, label = "dot")
                Box(
                    Modifier.padding(horizontal = 3.dp).height(6.dp).width(w)
                        .background(if (i == pager.currentPage) neo.accent else Color.White.copy(alpha = 0.3f), CircleShape)
                )
            }
        }
    }
}
