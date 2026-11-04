package com.philip.roomtv

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.AudioManager
import android.media.tv.TvContract
import android.media.tv.TvInputInfo
import android.media.tv.TvInputManager
import android.net.Uri
import android.provider.Settings
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap

/**
 * The only place that talks to the TV. Everything here opens, launches or reads: nothing changes a TV setting
 * except the volume, which the remote's volume keys change anyway.
 */
class TvSystem(private val ctx: Context) {
    private val pm = ctx.packageManager
    private val audio = ctx.getSystemService(AudioManager::class.java)
    private val inputs = ctx.getSystemService(TvInputManager::class.java)
    private val banners = mutableMapOf<String, ImageBitmap?>()

    /** Every app with a TV launcher entry, as package to label. Read-only. */
    fun launcherApps(): Map<String, String> = runCatching {
        pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER), 0)
            .associate { it.activityInfo.packageName to it.loadLabel(pm).toString() }
    }.getOrDefault(emptyMap())

    fun isInstalled(pkg: String): Boolean = runCatching { pm.getApplicationInfo(pkg, 0); true }.getOrDefault(false)

    private fun launchIntent(pkg: String): Intent? = pm.getLeanbackLaunchIntentForPackage(pkg) ?: pm.getLaunchIntentForPackage(pkg)

    /** Opens an app. Returns false when it isn't installed. */
    fun launch(pkg: String): Boolean {
        val intent = launchIntent(pkg) ?: return false
        return start(intent)
    }

    fun openGoogleHome(): Boolean = start(
        Intent(Intent.ACTION_MAIN).setClassName(
            "com.google.android.apps.tv.launcherx",
            "com.google.android.apps.tv.launcherx.home.HomeActivity"
        )
    ) || launch("com.google.android.apps.tv.launcherx")

    /** Opens one of Android's or the TV's own settings pages, falling back to the main settings page. */
    fun openSettings(action: String): Boolean = start(Intent(action)) || start(Intent(Settings.ACTION_SETTINGS))

    /** Opens an app's Play Store page, or its web page if the Store can't be opened. */
    fun openStore(pkg: String): Boolean =
        start(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg")).setPackage("com.android.vending")) ||
            start(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg")))

    fun openAppDetails(pkg: String): Boolean =
        start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", pkg, null)))

    /** The app's own banner, as Android TV shows it. Never redrawn. */
    fun banner(pkg: String): ImageBitmap? = banners.getOrPut(pkg) {
        runCatching {
            val d = pm.getApplicationBanner(pkg) ?: launchIntent(pkg)?.let { pm.getActivityBanner(it) } ?: return@runCatching null
            val bmp = Bitmap.createBitmap(320, 180, Bitmap.Config.ARGB_8888)
            d.setBounds(0, 0, 320, 180)
            d.draw(Canvas(bmp))
            bmp.asImageBitmap()
        }.getOrNull()
    }

    // ---- Inputs -------------------------------------------------------------------------------------------------

    /** HDMI ports in order. Labels like "HDMI 1" win; otherwise the hardware ids are sorted. To verify on the TV. */
    private fun hdmiInputs(): List<TvInputInfo> {
        val all = runCatching { inputs?.tvInputList.orEmpty() }.getOrDefault(emptyList())
            .filter { it.type == TvInputInfo.TYPE_HDMI && it.parentId == null }
        val byLabel = all.associateBy { Regex("""HDMI\s*(\d)""", RegexOption.IGNORE_CASE).find(it.loadLabel(ctx).toString())?.groupValues?.get(1)?.toInt() }
        if ((1..4).all { byLabel[it] != null }) return (1..4).map { byLabel.getValue(it) }
        return all.sortedBy { it.id }
    }

    private fun hdmi(port: Int): TvInputInfo? = hdmiInputs().getOrNull(port - 1)

    /** -1 when the TV doesn't say; otherwise TvInputManager.INPUT_STATE_*. */
    fun hdmiState(port: Int): Int {
        val info = hdmi(port) ?: return -1
        return runCatching { inputs!!.getInputState(info.id) }.getOrDefault(-1)
    }

    fun switchToHdmi(port: Int): Boolean {
        val info = hdmi(port) ?: return false
        return start(Intent(Intent.ACTION_VIEW, TvContract.buildChannelUriForPassthroughInput(info.id)))
    }

    fun openLiveTv(): Boolean = launch(TV_CENTRE_PKG) || start(Intent(Intent.ACTION_VIEW, TvContract.Channels.CONTENT_URI))

    fun openUsb(): Boolean = launch(USB_PLAYER_PKG)

    // ---- Volume -------------------------------------------------------------------------------------------------

    fun volumePercent(): Int {
        val a = audio ?: return 14
        val max = a.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        return a.getStreamVolume(AudioManager.STREAM_MUSIC) * 100 / max
    }

    fun setVolumePercent(percent: Int) {
        val a = audio ?: return
        val max = a.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        runCatching { a.setStreamVolume(AudioManager.STREAM_MUSIC, (percent * max + 50) / 100, 0) }
    }

    private fun start(intent: Intent): Boolean = try {
        ctx.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }
}
