package com.idlix.app

import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

data class DownloadSnapshot(
    val contentId: String,
    val title: String,
    val text: String,
    val percent: Int,
    val indeterminate: Boolean,
    val pauseLabel: String,
    val cancelLabel: String,
)

/** Keeps the process alive and shows progress; the transfers themselves run in Dart. */
class DownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel(CHANNEL_ID, R.string.download_channel_name)
        running = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        render()
        when (val action = intent?.action) {
            ACTION_PAUSE, ACTION_CANCEL -> notifyDart(
                if (action == ACTION_PAUSE) "pause" else "cancel",
                intent.getStringExtra(EXTRA_CONTENT_ID).orEmpty(),
            )
        }
        if (snapshot == null) finish()
        return START_NOT_STICKY
    }

    /** Android 15 caps data-sync services at six hours a day. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        notifyDart("pauseAll", "")
        finish()
    }

    override fun onDestroy() {
        if (running === this) running = null
        super.onDestroy()
    }

    private fun notifyDart(action: String, contentId: String) {
        NativeBridge.instance?.send(
            "downloadAction",
            mapOf("action" to action, "contentId" to contentId),
        )
    }

    private fun render() =
        promote(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)

    private fun notification(): Notification {
        val s = snapshot
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(s?.title ?: getString(R.string.app_name))
            .setContentText(s?.text)
            .setContentIntent(openAppIntent())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, s?.percent ?: 0, s?.indeterminate ?: true)
        if (s != null) {
            builder.addAction(
                android.R.drawable.ic_media_pause,
                s.pauseLabel,
                actionIntent<DownloadService>(ACTION_PAUSE, s.contentId),
            )
            builder.addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                s.cancelLabel,
                actionIntent<DownloadService>(ACTION_CANCEL, s.contentId),
            )
        }
        return builder.build()
    }

    private fun finish() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    companion object {
        private const val CHANNEL_ID = "offline_downloads"
        private const val NOTIFICATION_ID = 2001
        private const val ACTION_PAUSE = "com.idlix.app.download.PAUSE"
        private const val ACTION_CANCEL = "com.idlix.app.download.CANCEL"

        private var running: DownloadService? = null
        private var snapshot: DownloadSnapshot? = null

        fun update(context: Context, next: DownloadSnapshot) {
            snapshot = next
            running?.render()
                ?: context.tryStartForeground(Intent(context, DownloadService::class.java))
        }

        fun stop() {
            snapshot = null
            running?.finish()
        }
    }
}
