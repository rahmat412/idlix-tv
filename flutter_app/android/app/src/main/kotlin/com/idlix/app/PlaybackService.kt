package com.idlix.app

import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.IBinder
import androidx.core.app.ServiceCompat

data class PlaybackSnapshot(
    val title: String,
    val playing: Boolean,
    val positionMs: Long,
    val durationMs: Long,
    val speed: Float,
    val hasNext: Boolean,
)

/** Media session and notification for the Flutter player, including background audio. */
class PlaybackService : Service() {
    private lateinit var session: MediaSession

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel(CHANNEL_ID, R.string.media_playback_channel)
        session = MediaSession(this, "idlix").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = send("play")
                override fun onPause() = send("pause")
                override fun onStop() = send("pause")
                override fun onSkipToNext() = send("next")
                override fun onSkipToPrevious() = send("previous")
                override fun onSeekTo(pos: Long) = send("seek", pos)
            })
            setSessionActivity(openAppIntent())
            isActive = true
        }
        running = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        render()
        intent?.action?.let { send(it) }
        if (snapshot == null) finish()
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        send("pause")
        finish()
    }

    override fun onDestroy() {
        session.release()
        if (running === this) running = null
        super.onDestroy()
    }

    private fun send(action: String, positionMs: Long = 0) {
        NativeBridge.instance?.send(
            "mediaAction",
            mapOf("action" to action, "positionMs" to positionMs),
        )
    }

    private fun render() {
        val s = snapshot ?: PlaybackSnapshot(getString(R.string.app_name), false, 0, 0, 1f, false)
        session.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, s.title)
                .putLong(MediaMetadata.METADATA_KEY_DURATION, s.durationMs)
                .build(),
        )
        val actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SEEK_TO or
            PlaybackState.ACTION_SKIP_TO_PREVIOUS or
            if (s.hasNext) PlaybackState.ACTION_SKIP_TO_NEXT else 0L
        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(actions)
                .setState(
                    if (s.playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    s.positionMs,
                    if (s.playing) s.speed else 0f,
                )
                .build(),
        )
        promote(
            NOTIFICATION_ID,
            notification(s),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
        )
    }

    private fun action(icon: Int, label: Int, name: String) = Notification.Action.Builder(
        Icon.createWithResource(this, icon),
        getString(label),
        actionIntent<PlaybackService>(name),
    ).build()

    private fun notification(s: PlaybackSnapshot): Notification {
        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(s.title)
            .setContentIntent(openAppIntent())
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(s.playing)
            .addAction(
                action(android.R.drawable.ic_media_previous, R.string.action_previous, "previous"),
            )
            .addAction(
                if (s.playing) {
                    action(android.R.drawable.ic_media_pause, R.string.action_pause, "pause")
                } else {
                    action(android.R.drawable.ic_media_play, R.string.action_play, "play")
                },
            )
        if (s.hasNext) {
            builder.addAction(action(android.R.drawable.ic_media_next, R.string.action_next, "next"))
        }
        return builder.setStyle(
            Notification.MediaStyle()
                .setMediaSession(session.sessionToken)
                .setShowActionsInCompactView(0, 1),
        ).build()
    }

    private fun finish() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    companion object {
        private const val CHANNEL_ID = "idlix_media_playback"
        private const val NOTIFICATION_ID = 1001

        private var running: PlaybackService? = null
        private var snapshot: PlaybackSnapshot? = null

        fun update(context: Context, next: PlaybackSnapshot) {
            snapshot = next
            val service = running
            if (service != null) {
                service.render()
            } else if (next.playing) {
                context.tryStartForeground(Intent(context, PlaybackService::class.java))
            }
        }

        fun stop() {
            snapshot = null
            running?.finish()
        }
    }
}
