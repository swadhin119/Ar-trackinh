package com.neotube.app.download

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer

/**
 * YouTube serves HD video and audio as separate files. This joins them into one normal MP4
 * (no re-encoding, so it is fast and keeps full quality). Also used to "clean" audio-only files.
 */
object Muxer {
    fun mux(inputs: List<File>, out: File) {
        val muxer = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val extractors = mutableListOf<MediaExtractor>()
        try {
            val tracks = mutableListOf<Pair<MediaExtractor, Int>>()
            var maxSize = 1 shl 20
            for (f in inputs) {
                val ex = MediaExtractor()
                ex.setDataSource(f.path)
                extractors += ex
                for (t in 0 until ex.trackCount) {
                    val fmt = ex.getTrackFormat(t)
                    val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                    if (!mime.startsWith("video/") && !mime.startsWith("audio/")) continue
                    ex.selectTrack(t)
                    if (fmt.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                        maxSize = maxOf(maxSize, fmt.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
                    }
                    tracks += ex to muxer.addTrack(fmt)
                    break
                }
            }
            require(tracks.isNotEmpty()) { "No tracks to mux" }
            muxer.start()
            val buf = ByteBuffer.allocateDirect(maxOf(maxSize, 8 shl 20))
            val info = MediaCodec.BufferInfo()
            for ((ex, idx) in tracks) {
                while (true) {
                    buf.clear()
                    val size = ex.readSampleData(buf, 0)
                    if (size < 0) break
                    info.offset = 0
                    info.size = size
                    info.presentationTimeUs = ex.sampleTime
                    info.flags = if (ex.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0
                    muxer.writeSampleData(idx, buf, info)
                    ex.advance()
                }
            }
            muxer.stop()
        } finally {
            runCatching { muxer.release() }
            extractors.forEach { runCatching { it.release() } }
        }
    }
}
