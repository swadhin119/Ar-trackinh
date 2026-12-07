package com.neotube.app.data

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.Scope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import okhttp3.FormBody
import okhttp3.Request
import java.security.MessageDigest

data class UserProfile(val name: String, val avatar: String?, val channelId: String)

sealed interface SignInStep {
    data class NeedsUi(val intent: PendingIntent) : SignInStep
    data object Done : SignInStep
    data class Failed(val message: String) : SignInStep
}

/**
 * Google account login (YouTube scope) using Google Identity Services.
 * Needs an "Android" OAuth client in the same Google Cloud project as the API key
 * (package com.neotube.app + the SHA-1 shown in the Account sheet).
 */
object Account {
    private const val YT_SCOPE = "https://www.googleapis.com/auth/youtube"
    private lateinit var app: Context
    private lateinit var sp: SharedPreferences
    private var token: String? = null
    private var tokenAt = 0L

    private val _user = MutableStateFlow<UserProfile?>(null)
    val user: StateFlow<UserProfile?> = _user

    val signedIn get() = sp.getBoolean("signedIn", false)

    fun init(ctx: Context) {
        app = ctx.applicationContext
        sp = ctx.getSharedPreferences("account", Context.MODE_PRIVATE)
        if (signedIn) _user.value = UserProfile(
            sp.getString("name", "") ?: "", sp.getString("avatar", null), sp.getString("channel", "") ?: ""
        )
    }

    private fun request() = AuthorizationRequest.builder().setRequestedScopes(listOf(Scope(YT_SCOPE))).build()

    /** Step 1: asks Google. If consent/account picker is needed, returns a PendingIntent to launch. */
    suspend fun begin(ctx: Context): SignInStep = try {
        val r = Identity.getAuthorizationClient(ctx).authorize(request()).await()
        if (r.hasResolution() && r.pendingIntent != null) SignInStep.NeedsUi(r.pendingIntent!!)
        else finish(r)
    } catch (e: Exception) {
        SignInStep.Failed(explain(e))
    }

    /** Step 2: result from the Google consent screen. */
    suspend fun complete(ctx: Context, data: Intent?): SignInStep = try {
        finish(Identity.getAuthorizationClient(ctx).getAuthorizationResultFromIntent(data))
    } catch (e: Exception) {
        SignInStep.Failed(explain(e))
    }

    private suspend fun finish(r: AuthorizationResult): SignInStep {
        val t = r.accessToken ?: return SignInStep.Failed("Token nahi mila")
        token = t
        tokenAt = System.currentTimeMillis()
        sp.edit().putBoolean("signedIn", true).apply()
        return runCatching { loadProfile(); SignInStep.Done }.getOrElse { SignInStep.Failed(it.message ?: "Profile load nahi hua") }
    }

    private suspend fun loadProfile() {
        val json = YouTubeApi.authed("channels", mapOf("part" to "snippet", "mine" to "true"))
        val ch = json.optJSONArray("items")?.optJSONObject(0)
        val sn = ch?.optJSONObject("snippet")
        val p = UserProfile(
            sn?.optString("title")?.ifEmpty { null } ?: "Google account",
            sn?.optJSONObject("thumbnails")?.optJSONObject("default")?.optString("url"),
            ch?.optString("id") ?: "",
        )
        _user.value = p
        sp.edit().putString("name", p.name).putString("avatar", p.avatar).putString("channel", p.channelId).apply()
    }

    /** Valid access token or null (silently refreshed; no UI). */
    suspend fun token(): String? {
        if (!signedIn) return null
        val t = token
        if (t != null && System.currentTimeMillis() - tokenAt < 45 * 60_000) return t
        return try {
            val r = Identity.getAuthorizationClient(app).authorize(request()).await()
            if (r.hasResolution()) null else r.accessToken?.also { token = it; tokenAt = System.currentTimeMillis() }
        } catch (_: Exception) {
            null
        }
    }

    fun invalidate() { token = null }

    suspend fun signOut() {
        val t = token
        token = null
        sp.edit().clear().apply()
        _user.value = null
        if (t != null) withContext(Dispatchers.IO) {
            runCatching {
                Http.client.newCall(
                    Request.Builder().url("https://oauth2.googleapis.com/revoke").post(FormBody.Builder().add("token", t).build()).build()
                ).execute().close()
            }
        }
    }

    private fun explain(e: Exception): String {
        val code = (e as? ApiException)?.statusCode
        return when (code) {
            10 -> "Google Cloud mein Android OAuth client set nahi hai (DEVELOPER_ERROR). Neeche diye steps follow karo."
            12501, 16 -> "Login cancel ho gaya"
            7 -> "Internet check karo"
            else -> "Login fail: ${e.message ?: e.javaClass.simpleName}"
        }
    }

    /** SHA-1 of this APK's signing key — what Google Cloud needs for the Android OAuth client. */
    @Suppress("DEPRECATION")
    fun signingSha1(ctx: Context): String = runCatching {
        val pm = ctx.packageManager
        val sig = if (Build.VERSION.SDK_INT >= 28) {
            pm.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNING_CERTIFICATES).signingInfo!!.apkContentsSigners[0]
        } else pm.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNATURES).signatures!![0]
        MessageDigest.getInstance("SHA-1").digest(sig.toByteArray()).joinToString(":") { "%02X".format(it) }
    }.getOrDefault("?")
}

