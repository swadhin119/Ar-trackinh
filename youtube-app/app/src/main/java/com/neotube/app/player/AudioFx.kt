package com.neotube.app.player

import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.Virtualizer
import com.neotube.app.data.MusicLib
import kotlinx.coroutines.flow.MutableStateFlow

data class FxState(
    val available: Boolean = false,
    val enabled: Boolean = false,
    val presets: List<String> = emptyList(),
    val preset: Int = -1,
    val bandFreqs: List<Int> = emptyList(),
    val bandLevels: List<Int> = emptyList(),
    val range: IntRange = -1500..1500,
    val bass: Int = 0,
    val virt: Int = 0,
)

/** Equalizer + bass boost + 3D surround on the player's audio session. */
object AudioFx {
    private var eq: Equalizer? = null
    private var bb: BassBoost? = null
    private var vz: Virtualizer? = null
    val state = MutableStateFlow(FxState())

    fun attach(sessionId: Int) {
        release()
        if (sessionId <= 0) return
        runCatching {
            eq = Equalizer(0, sessionId)
            bb = runCatching { BassBoost(0, sessionId) }.getOrNull()
            vz = runCatching { Virtualizer(0, sessionId) }.getOrNull()
            val e = eq!!
            val saved = MusicLib.eqBands.split(',').mapNotNull { it.toIntOrNull() }
            if (MusicLib.eqPreset >= 0 && MusicLib.eqPreset < e.numberOfPresets) e.usePreset(MusicLib.eqPreset.toShort())
            else if (saved.size == e.numberOfBands.toInt()) saved.forEachIndexed { i, l -> e.setBandLevel(i.toShort(), l.toShort()) }
            bb?.takeIf { it.strengthSupported }?.setStrength(MusicLib.bass.toShort())
            vz?.takeIf { it.strengthSupported }?.setStrength(MusicLib.virtualizer.toShort())
            setEnabled(MusicLib.fxEnabled)
        }.onFailure { state.value = FxState(available = false) }
    }

    private fun release() {
        runCatching { eq?.release() }; runCatching { bb?.release() }; runCatching { vz?.release() }
        eq = null; bb = null; vz = null
    }

    private fun publish() {
        val e = eq ?: return
        runCatching {
            val r = e.bandLevelRange
            state.value = FxState(
                available = true,
                enabled = e.enabled,
                presets = List(e.numberOfPresets.toInt()) { e.getPresetName(it.toShort()) },
                preset = MusicLib.eqPreset,
                bandFreqs = List(e.numberOfBands.toInt()) { e.getCenterFreq(it.toShort()) / 1000 },
                bandLevels = List(e.numberOfBands.toInt()) { e.getBandLevel(it.toShort()).toInt() },
                range = r[0].toInt()..r[1].toInt(),
                bass = MusicLib.bass,
                virt = MusicLib.virtualizer,
            )
        }
    }

    fun setEnabled(on: Boolean) {
        MusicLib.fxEnabled = on
        runCatching { eq?.enabled = on; bb?.enabled = on; vz?.enabled = on }
        publish()
    }

    fun usePreset(i: Int) {
        val e = eq ?: return
        runCatching { e.usePreset(i.toShort()) }
        MusicLib.eqPreset = i
        MusicLib.eqBands = List(e.numberOfBands.toInt()) { e.getBandLevel(it.toShort()) }.joinToString(",")
        if (!e.enabled) setEnabled(true) else publish()
    }

    fun setBand(band: Int, level: Int) {
        val e = eq ?: return
        runCatching { e.setBandLevel(band.toShort(), level.toShort()) }
        MusicLib.eqPreset = -1
        MusicLib.eqBands = List(e.numberOfBands.toInt()) { e.getBandLevel(it.toShort()) }.joinToString(",")
        publish()
    }

    fun setBass(v: Int) { MusicLib.bass = v; runCatching { bb?.setStrength(v.toShort()) }; publish() }
    fun setVirt(v: Int) { MusicLib.virtualizer = v; runCatching { vz?.setStrength(v.toShort()) }; publish() }
}
