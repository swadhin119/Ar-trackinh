package com.neotube.app

import android.app.Application
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.NeoDownloader
import com.neotube.app.download.Downloads
import org.schabi.newpipe.extractor.NewPipe

class NeoTubeApp : Application() {
    override fun onCreate() {
        super.onCreate()
        AppPrefs.init(this)
        Downloads.init(this)
        com.neotube.app.data.Account.init(this)
        com.neotube.app.data.MusicLib.init(this)
        NewPipe.init(NeoDownloader())
    }
}
