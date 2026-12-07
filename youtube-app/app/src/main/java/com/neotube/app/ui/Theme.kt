package com.neotube.app.ui

import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs

data class Accent(val name: String, val color: Color, val second: Color)

val Accents = listOf(
    Accent("Electric Blue", Color(0xFF0A84FF), Color(0xFF5AC8FA)),
    Accent("Crimson", Color(0xFFFF2D55), Color(0xFFFF6B6B)),
    Accent("Neon Mint", Color(0xFF30D158), Color(0xFF64FFDA)),
    Accent("Violet", Color(0xFFBF5AF2), Color(0xFF7D5BFF)),
    Accent("Sunset", Color(0xFFFF9F0A), Color(0xFFFF375F)),
    Accent("Ice", Color(0xFF64D2FF), Color(0xFFE5E5EA)),
)

data class Backdrop(val name: String, val bg: Color, val surface: Color, val card: Color)

val Backdrops = listOf(
    Backdrop("AMOLED", Color(0xFF000000), Color(0xFF0B0B0F), Color(0xFF121217)),
    Backdrop("Midnight", Color(0xFF070B14), Color(0xFF0E1422), Color(0xFF151D2E)),
    Backdrop("Graphite", Color(0xFF111113), Color(0xFF1A1A1E), Color(0xFF232328)),
)

data class NeoColors(val accent: Color, val accent2: Color, val bg: Color, val surface: Color, val card: Color)

val LocalNeo = staticCompositionLocalOf { NeoColors(Accents[0].color, Accents[0].second, Color.Black, Color(0xFF0B0B0F), Color(0xFF121217)) }

@Composable
fun NeoTheme(content: @Composable () -> Unit) {
    val ai by AppPrefs.accent.collectAsStateWithLifecycle()
    val bi by AppPrefs.background.collectAsStateWithLifecycle()
    val a = Accents[ai.coerceIn(Accents.indices)]
    val b = Backdrops[bi.coerceIn(Backdrops.indices)]
    val neo = NeoColors(a.color, a.second, b.bg, b.surface, b.card)
    val scheme = darkColorScheme(
        primary = a.color,
        onPrimary = Color.White,
        secondary = a.second,
        background = b.bg,
        surface = b.surface,
        surfaceVariant = b.card,
        surfaceContainer = b.surface,
        surfaceContainerHigh = b.card,
        surfaceContainerLow = b.surface,
        onBackground = Color.White,
        onSurface = Color.White,
        onSurfaceVariant = Color(0xFFA1A1AA),
        outline = a.color.copy(alpha = 0.6f),
    )
    val base = Typography()
    val type = base.copy(
        headlineMedium = base.headlineMedium.copy(fontWeight = FontWeight.Black, letterSpacing = (-0.5).sp),
        titleLarge = base.titleLarge.copy(fontWeight = FontWeight.Bold),
        titleMedium = base.titleMedium.copy(fontWeight = FontWeight.SemiBold),
        labelSmall = TextStyle(fontSize = 10.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.3.sp),
    )
    CompositionLocalProvider(LocalNeo provides neo) {
        MaterialTheme(colorScheme = scheme, typography = type) {
            CompositionLocalProvider(LocalContentColor provides Color.White, content = content)
        }
    }
}
