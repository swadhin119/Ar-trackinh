package com.neotube.app.player

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.PixelCopy
import android.view.SurfaceView
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.PlayerView
import java.io.File
import java.io.FileOutputStream
import java.lang.ref.WeakReference

/** Saves the current video frame as a full-resolution JPEG into Gallery → Pictures/NeoTube. */
@OptIn(UnstableApi::class)
object FrameGrab {
    var view: WeakReference<PlayerView>? = null

    fun capture(ctx: Context, title: String, done: (Boolean) -> Unit) {
        val sv = view?.get()?.videoSurfaceView as? SurfaceView
        val size = PlayerHolder.player.videoSize
        if (sv == null || size.width <= 0 || size.height <= 0) { done(false); return }
        val bmp = Bitmap.createBitmap(size.width, size.height, Bitmap.Config.ARGB_8888)
        val main = Handler(Looper.getMainLooper())
        PixelCopy.request(sv, bmp, { res ->
            if (res != PixelCopy.SUCCESS) { done(false); return@request }
            Thread {
                val ok = runCatching { save(ctx.applicationContext, bmp, title) }.isSuccess
                bmp.recycle()
                main.post { done(ok) }
            }.start()
        }, main)
    }

    @Suppress("DEPRECATION")
    private fun save(ctx: Context, bmp: Bitmap, title: String) {
        val name = title.replace(Regex("""[\\/:*?"<>|\n]"""), " ").take(60).trim() + " " + System.currentTimeMillis() + ".jpg"
        if (Build.VERSION.SDK_INT >= 29) {
            val v = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, "image/jpeg")
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/NeoTube")
            }
            val uri = ctx.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v)!!
            ctx.contentResolver.openOutputStream(uri)!!.use { bmp.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        } else {
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "NeoTube").apply { mkdirs() }
            val f = File(dir, name)
            FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            android.media.MediaScannerConnection.scanFile(ctx, arrayOf(f.path), arrayOf("image/jpeg"), null)
        }
    }
}
