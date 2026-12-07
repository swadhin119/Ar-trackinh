package com.neotube.app.data

import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

object Http {
    const val UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

    private const val IOS_UA = "com.google.ios.youtube/20.03.02 (iPhone16,2; U; CPU iOS 18_2_1 like Mac OS X;)"
    private const val ANDROID_UA = "com.google.android.youtube/19.28.35 (Linux; U; Android 15; GB) gzip"
    private const val VR_UA = "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"

    /**
     * googlevideo.com links are signed for the client that requested them (c=IOS, c=ANDROID...).
     * Using a matching User-Agent avoids 403 errors while streaming and downloading.
     */
    fun uaFor(url: String): String {
        val c = Regex("""[?&]c=([A-Z_]+)""").find(url)?.groupValues?.get(1) ?: return UA
        return when {
            c == "IOS" -> IOS_UA
            c == "ANDROID_VR" -> VR_UA
            c.startsWith("ANDROID") -> ANDROID_UA
            else -> UA
        }
    }

    val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(20, TimeUnit.SECONDS)
            .readTimeout(40, TimeUnit.SECONDS)
            .retryOnConnectionFailure(true)
            .build()
    }
}
