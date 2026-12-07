package com.neotube.app.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AcUnit
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Slideshow
import androidx.compose.material.icons.rounded.VideoLibrary
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.player.Playback
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random

private fun RailTab.menuIcon(): ImageVector = when (this) {
    RailTab.HOME -> Icons.Rounded.Home
    RailTab.SHORTS -> Icons.Rounded.Slideshow
    RailTab.MUSIC -> Icons.Rounded.LibraryMusic
    RailTab.LIBRARY -> Icons.Rounded.VideoLibrary
}

/** The single floating button: tap it and the side + bottom menus slide in. */
@Composable
fun MenuOrb(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    val playing by Playback.isPlaying.collectAsStateWithLifecycle()
    val t = rememberInfiniteTransition(label = "orb")
    val spin by t.animateFloat(0f, 360f, infiniteRepeatable(tween(4200, easing = LinearEasing)), label = "spin")
    val pulse by t.animateFloat(0.92f, 1.06f, infiniteRepeatable(tween(1400), RepeatMode.Reverse), label = "pulse")
    Box(modifier.size(70.dp), contentAlignment = Alignment.Center) {
        // soft glow
        Box(Modifier.size(70.dp).scale(pulse).background(Brush.radialGradient(listOf(neo.accent.copy(alpha = 0.55f), Color.Transparent)), CircleShape))
        // rotating gradient ring
        Box(
            Modifier.size(60.dp).rotate(spin).drawBehind {
                drawCircle(
                    Brush.sweepGradient(listOf(neo.accent, neo.accent2, Color.White, neo.accent)),
                    radius = size.minDimension / 2 - 1.5.dp.toPx(), style = Stroke(2.5.dp.toPx())
                )
            }
        )
        Box(
            Modifier.size(52.dp).shadow(16.dp, CircleShape, ambientColor = neo.accent, spotColor = neo.accent)
                .background(Brush.linearGradient(listOf(neo.accent, neo.accent2)), CircleShape)
                .clickable(onClick = onClick),
            contentAlignment = Alignment.Center
        ) {
            if (playing) Equalizer(true, Color.White) else Icon(Icons.Rounded.Apps, "Menu", tint = Color.White, modifier = Modifier.size(26.dp))
        }
    }
}

/** The four circles from the sketch, now as a floating glass panel + snow switch. */
@Composable
fun FloatingRail(selected: RailTab, onSelect: (RailTab) -> Unit, modifier: Modifier = Modifier) {
    val neo = LocalNeo.current
    val snow by AppPrefs.snowFlow.collectAsStateWithLifecycle()
    Column(
        modifier
            .statusBarsPadding()
            .padding(start = 10.dp, top = 18.dp)
            .shadow(24.dp, RoundedCornerShape(40.dp), ambientColor = neo.accent, spotColor = neo.accent)
            .background(Brush.verticalGradient(listOf(neo.surface.copy(alpha = 0.95f), neo.bg.copy(alpha = 0.95f))), RoundedCornerShape(40.dp))
            .border(1.dp, neo.accent.copy(alpha = 0.6f), RoundedCornerShape(40.dp))
            .padding(horizontal = 12.dp, vertical = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        RailTab.entries.forEach { tab -> RailItem(tab.menuIcon(), tab.title, tab == selected) { onSelect(tab) } }
        Box(Modifier.width(36.dp).height(1.dp).background(neo.accent.copy(alpha = 0.4f)))
        RailItem(Icons.Rounded.AcUnit, if (snow) "Snow on" else "Snow off", snow) { AppPrefs.snow = !snow }
    }
}

@Composable
private fun RailItem(icon: ImageVector, label: String, sel: Boolean, onClick: () -> Unit) {
    val neo = LocalNeo.current
    val scale by animateFloatAsState(if (sel) 1.08f else 1f, spring(dampingRatio = 0.45f), label = "s")
    val fill by animateColorAsState(if (sel) neo.accent else Color.Transparent, label = "f")
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            Modifier.scale(scale).size(54.dp)
                .background(Brush.linearGradient(listOf(fill, if (sel) neo.accent2 else Color.Transparent)), CircleShape)
                .border(1.4.dp, if (sel) neo.accent2 else neo.accent, CircleShape)
                .clickable(remember { MutableInteractionSource() }, null, onClick = onClick),
            contentAlignment = Alignment.Center
        ) { Icon(icon, label, tint = if (sel) Color.White else neo.accent, modifier = Modifier.size(24.dp)) }
        Spacer(Modifier.height(2.dp))
        Text(label, style = MaterialTheme.typography.labelSmall, fontSize = 10.sp, color = if (sel) Color.White else Color(0xFF8E8E93))
    }
}

private class Flake(var x: Float, var y: Float, val r: Float, val speed: Float, val sway: Float, val phase: Float, val alpha: Float)

/** Gentle falling snow drawn over the app; it never blocks touches. */
@Composable
fun SnowOverlay(modifier: Modifier = Modifier, count: Int = 70) {
    val flakes = remember {
        val rnd = Random(7)
        List(count) {
            val depth = rnd.nextFloat()
            Flake(
                x = rnd.nextFloat(), y = rnd.nextFloat(),
                r = 1.2f + depth * 3.2f,
                speed = 0.025f + depth * 0.06f,
                sway = 6f + rnd.nextFloat() * 18f,
                phase = rnd.nextFloat() * 2f * PI.toFloat(),
                alpha = 0.35f + depth * 0.55f,
            )
        }
    }
    val time = remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        var last = withFrameMillis { it }
        while (true) {
            withFrameMillis { now ->
                val dt = ((now - last).coerceIn(0, 50)) / 1000f
                last = now
                flakes.forEach { f ->
                    f.y += f.speed * dt * 2.2f
                    if (f.y > 1.03f) { f.y = -0.03f; f.x = Random.nextFloat() }
                }
                time.longValue = now
            }
        }
    }
    Canvas(modifier.fillMaxSize()) {
        val t = time.longValue / 1000f
        flakes.forEach { f ->
            val cx = f.x * size.width + sin(t * 0.8f + f.phase) * f.sway
            val cy = f.y * size.height
            val r = f.r.dp.toPx()
            if (f.r > 3.4f) drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = f.alpha * 0.5f), Color.Transparent), Offset(cx, cy), r * 2.5f), r * 2.5f, Offset(cx, cy))
            drawCircle(Color.White.copy(alpha = f.alpha), r, Offset(cx, cy))
        }
    }
}
