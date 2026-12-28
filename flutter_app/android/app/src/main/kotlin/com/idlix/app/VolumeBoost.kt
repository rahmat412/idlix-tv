package com.idlix.app

import android.media.audiofx.LoudnessEnhancer
import android.util.Log
import android.util.LongSparseArray
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.videoplayer.VideoPlayerPlugin
import kotlin.math.log10
import kotlin.math.roundToInt

/** Makes one player louder. The system effect also limits peaks, so loud scenes do not distort. */
class VolumeBoost(private val engine: () -> FlutterEngine?) {
    private var effect: LoudnessEnhancer? = null

    fun set(playerId: Long, percent: Int): Boolean {
        effect?.release()
        effect = null
        if (percent <= 100) return true
        return try {
            effect = LoudnessEnhancer(audioSession(playerId)).apply {
                setTargetGain((2000 * log10(percent / 100.0)).roundToInt())
                enabled = true
            }
            true
        } catch (e: Exception) {
            Log.w("VolumeBoost", "This device cannot boost the sound", e)
            false
        }
    }

    /** The plugin keeps its players private; proguard-rules.pro keeps these names. */
    private fun audioSession(playerId: Long): Int {
        val plugin = checkNotNull(engine()?.plugins?.get(VideoPlayerPlugin::class.java))
        val players = VideoPlayerPlugin::class.java.getDeclaredField("videoPlayers")
            .apply { isAccessible = true }
            .get(plugin) as LongSparseArray<*>
        val player = checkNotNull(players.get(playerId))
        val exoPlayer = player.javaClass.getMethod("getExoPlayer").invoke(player)
        val session = Class.forName("androidx.media3.exoplayer.ExoPlayer")
            .getMethod("getAudioSessionId")
            .invoke(exoPlayer) as Int
        check(session > 0) { "The player has no audio session" }
        return session
    }
}
