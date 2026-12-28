package com.idlix.app

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.roundToInt

/**
 * Dart side: lib/platform/native_bridge.dart. Lives as long as the engine, so
 * downloads keep reporting while no activity is attached.
 */
class NativeBridge(private val context: Context, private val channel: MethodChannel) :
    MethodChannel.MethodCallHandler {

    var activity: MainActivity? = null
    private val main = Handler(Looper.getMainLooper())
    private var pendingInstall: String? = null
    private val boost = VolumeBoost {
        FlutterEngineCache.getInstance().get(MainActivity.ENGINE_ID)
    }

    init {
        channel.setMethodCallHandler(this)
        instance = this
    }

    fun send(method: String, args: Any?) {
        main.post { channel.invokeMethod(method, args) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "enterPip" -> result.success(activity?.enterPip() ?: false)
            "setPipEligible" -> {
                activity?.setPipEligible(call.arguments as Boolean)
                result.success(null)
            }
            "getVolume" -> result.success(volume())
            "setVolume" -> {
                setVolume((call.arguments as Number).toDouble())
                result.success(null)
            }
            "setVolumeBoost" -> result.success(
                boost.set(
                    call.argument<Number>("playerId")!!.toLong(),
                    call.argument<Int>("percent")!!,
                ),
            )
            "getBrightness" -> result.success(activity?.brightness())
            "setBrightness" -> {
                activity?.setBrightness((call.arguments as Number?)?.toFloat())
                result.success(null)
            }
            "setRefreshRate" -> {
                activity?.setRefreshRate((call.arguments as Number?)?.toFloat())
                result.success(null)
            }
            "supportedRefreshRates" -> result.success(activity?.refreshRates() ?: emptyList<Double>())
            "requestNotificationPermission" -> {
                activity?.requestNotificationPermission()
                result.success(null)
            }
            "updatePlayback" -> {
                PlaybackService.update(
                    context,
                    PlaybackSnapshot(
                        title = call.argument<String>("title").orEmpty(),
                        playing = call.argument<Boolean>("playing") ?: false,
                        positionMs = call.argument<Number>("positionMs")?.toLong() ?: 0,
                        durationMs = call.argument<Number>("durationMs")?.toLong() ?: 0,
                        speed = call.argument<Number>("speed")?.toFloat() ?: 1f,
                        hasNext = call.argument<Boolean>("hasNext") ?: false,
                    ),
                )
                result.success(null)
            }
            "stopPlayback" -> {
                PlaybackService.stop()
                result.success(null)
            }
            "updateDownloads" -> {
                DownloadService.update(
                    context,
                    DownloadSnapshot(
                        contentId = call.argument<String>("contentId").orEmpty(),
                        title = call.argument<String>("title").orEmpty(),
                        text = call.argument<String>("text").orEmpty(),
                        percent = call.argument<Int>("percent") ?: 0,
                        indeterminate = call.argument<Boolean>("indeterminate") ?: false,
                        pauseLabel = call.argument<String>("pauseLabel").orEmpty(),
                        cancelLabel = call.argument<String>("cancelLabel").orEmpty(),
                    ),
                )
                result.success(null)
            }
            "stopDownloads" -> {
                DownloadService.stop()
                result.success(null)
            }
            "isValidApk" -> result.success(isValidApk(call.arguments as String))
            "installApk" -> result.success(installApk(call.arguments as String))
            else -> result.notImplemented()
        }
    }

    private val audio get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private fun volume(): Double {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        return audio.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    }

    private fun setVolume(value: Double) {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val index = (value.coerceIn(0.0, 1.0) * max).roundToInt()
        try {
            audio.setStreamVolume(AudioManager.STREAM_MUSIC, index, 0)
        } catch (_: SecurityException) {
            // Do Not Disturb forbids changing the volume.
        }
    }

    /** The file must parse as an APK of this very app. */
    private fun isValidApk(path: String): Boolean {
        val file = File(path)
        if (!file.isFile || file.length() < MIN_APK_BYTES) return false
        val info = context.packageManager.getPackageArchiveInfo(path, 0) ?: return false
        return info.packageName == context.packageName
    }

    private fun installApk(path: String): Boolean {
        val host = activity ?: return false
        if (!isValidApk(path)) return false
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !context.packageManager.canRequestPackageInstalls()
            ) {
                pendingInstall = path
                host.startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${context.packageName}"),
                    ),
                )
                return true
            }
            pendingInstall = null
            val uri = FileProvider.getUriForFile(
                context, "${context.packageName}.fileprovider", File(path),
            )
            host.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: IllegalArgumentException) {
            false
        }
    }

    /** Continues an install once the viewer has allowed this source. */
    fun resumePendingInstall() {
        val path = pendingInstall ?: return
        pendingInstall = null
        if (context.packageManager.canRequestPackageInstalls()) installApk(path)
    }

    fun hasPermission(name: String) =
        context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED

    companion object {
        private const val MIN_APK_BYTES = 100_000L

        var instance: NativeBridge? = null
            private set
    }
}
