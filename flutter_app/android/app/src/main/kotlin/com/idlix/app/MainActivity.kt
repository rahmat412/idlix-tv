package com.idlix.app

import android.Manifest
import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pipEligible = false
    private val bridge get() = NativeBridge.instance

    /**
     * One engine per process: a download service keeps the process alive after
     * the activity is gone, and the Dart download loop has to survive with it.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        return cache.get(ENGINE_ID) ?: FlutterEngine(applicationContext).also {
            NativeBridge(
                applicationContext,
                MethodChannel(it.dartExecutor.binaryMessenger, "idlix/native"),
            )
            cache.put(ENGINE_ID, it)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        bridge?.activity = this
    }

    override fun onResume() {
        super.onResume()
        bridge?.resumePendingInstall()
    }

    override fun onDestroy() {
        if (bridge?.activity === this) bridge?.activity = null
        super.onDestroy()
    }

    private val supportsPip
        get() = packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun pipParams() = PictureInPictureParams.Builder()
        .setAspectRatio(Rational(16, 9))
        .apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setAutoEnterEnabled(pipEligible)
        }
        .build()

    fun enterPip(): Boolean = try {
        supportsPip && enterPictureInPictureMode(pipParams())
    } catch (_: IllegalStateException) {
        false
    }

    fun setPipEligible(eligible: Boolean) {
        pipEligible = eligible
        if (!supportsPip) return
        try {
            setPictureInPictureParams(pipParams())
        } catch (_: IllegalStateException) {
            // This activity was built without PiP support (TV flavor).
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12+ enters by itself through setAutoEnterEnabled.
        if (pipEligible && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enterPip()
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        bridge?.send("pipChanged", inPip)
    }

    fun brightness(): Double {
        val own = window.attributes.screenBrightness
        if (own >= 0) return own.toDouble()
        val system = Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS, 128)
        return (system / 255.0).coerceIn(0.0, 1.0)
    }

    fun setBrightness(value: Float?) {
        window.attributes = window.attributes.apply {
            screenBrightness =
                value?.coerceIn(0.01f, 1f) ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
    }

    @Suppress("DEPRECATION")
    private val currentDisplay
        get() = windowManager.defaultDisplay

    fun refreshRates(): List<Double> =
        currentDisplay.supportedModes.map { it.refreshRate.toDouble() }.distinct()

    fun setRefreshRate(rate: Float?) {
        window.attributes = window.attributes.apply { preferredRefreshRate = rate ?: 0f }
    }

    fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (bridge?.hasPermission(permission) == false) requestPermissions(arrayOf(permission), 0)
    }

    private companion object {
        const val ENGINE_ID = "idlix"
    }
}
