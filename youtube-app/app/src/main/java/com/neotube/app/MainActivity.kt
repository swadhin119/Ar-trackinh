package com.neotube.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.Format
import com.neotube.app.data.VideoItem
import com.neotube.app.player.Playback
import com.neotube.app.player.PlayerHolder
import com.neotube.app.ui.AppRoot
import com.neotube.app.ui.HomeViewModel
import com.neotube.app.ui.NeoTheme
import com.neotube.app.ui.UiBus
import com.neotube.app.ui.enterPip

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        PlayerHolder.init(this)
        handleIntent(intent)

        addOnPictureInPictureModeChangedListener { info ->
            UiBus.pip.value = info.isInPictureInPictureMode
            // PiP window closed with ✕ -> activity stays stopped: pause unless background play is on.
            if (!info.isInPictureInPictureMode && !lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED) && !AppPrefs.backgroundPlay) {
                PlayerHolder.player.pause()
            }
        }

        setContent {
            NeoTheme {
                val vm: HomeViewModel = viewModel()
                AppRoot(vm)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(i: Intent?) {
        if (i == null) return
        if (i.getBooleanExtra("openPlayer", false)) UiBus.openPlayer.value += 1
        if (i.getBooleanExtra("openDownloads", false)) UiBus.openDownloads.value += 1
        val text = when (i.action) {
            Intent.ACTION_SEND -> i.getStringExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_VIEW -> i.dataString
            else -> null
        }
        Format.videoId(text)?.let { UiBus.pendingPlay.value = VideoItem(id = it, title = "Loading…") }
        i.action = null
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (AppPrefs.autoPip && UiBus.playerOpen.value && Playback.isPlaying.value && !Playback.audioOnly.value) {
            enterPip(this)
        }
    }

    override fun onStop() {
        super.onStop()
        if (!AppPrefs.backgroundPlay && !isInPictureInPictureMode && !isChangingConfigurations) {
            PlayerHolder.player.pause()
        }
    }
}
