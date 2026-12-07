package com.neotube.app.ui

import android.graphics.drawable.BitmapDrawable
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.palette.graphics.Palette
import coil.imageLoader
import coil.request.ImageRequest
import coil.request.SuccessResult

/** Two colours picked from the artwork (Material-You style), animated when the song changes. */
data class ArtColors(val main: Color, val dark: Color)

@Composable
fun rememberArtColors(url: String?, fallback: Color): ArtColors {
    val ctx = LocalContext.current
    var main by remember { mutableStateOf(fallback) }
    var dark by remember { mutableStateOf(Color(0xFF0B0B10)) }
    LaunchedEffect(url) {
        if (url.isNullOrEmpty()) return@LaunchedEffect
        val r = ctx.imageLoader.execute(ImageRequest.Builder(ctx).data(url).allowHardware(false).size(160).build())
        val bmp = ((r as? SuccessResult)?.drawable as? BitmapDrawable)?.bitmap ?: return@LaunchedEffect
        val p = Palette.from(bmp).maximumColorCount(16).generate()
        val m = p.vibrantSwatch ?: p.lightVibrantSwatch ?: p.dominantSwatch
        val d = p.darkMutedSwatch ?: p.darkVibrantSwatch ?: p.mutedSwatch
        m?.let { main = Color(it.rgb) }
        d?.let { dark = Color(it.rgb) }
    }
    val a by animateColorAsState(main, tween(700), label = "main")
    val b by animateColorAsState(dark, tween(700), label = "dark")
    return ArtColors(a, b)
}
