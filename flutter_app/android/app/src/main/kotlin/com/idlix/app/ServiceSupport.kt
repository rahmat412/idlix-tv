package com.idlix.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.app.ServiceCompat

internal fun Context.createChannel(id: String, name: Int) {
    getSystemService(NotificationManager::class.java).createNotificationChannel(
        NotificationChannel(id, getString(name), NotificationManager.IMPORTANCE_LOW),
    )
}

internal fun Context.openAppIntent(): PendingIntent = PendingIntent.getActivity(
    this,
    0,
    Intent(this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

internal inline fun <reified T : Service> Context.actionIntent(
    action: String,
    contentId: String = "",
): PendingIntent = PendingIntent.getService(
    this,
    (action + contentId).hashCode(),
    Intent(this, T::class.java).setAction(action).putExtra(EXTRA_CONTENT_ID, contentId),
    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

internal const val EXTRA_CONTENT_ID = "contentId"

/** Android 12+ refuses foreground starts from the background; the work goes on without one. */
internal fun Context.tryStartForeground(intent: Intent) {
    try {
        startForegroundService(intent)
    } catch (e: IllegalStateException) {
        Log.w("Idlix", "Foreground service start refused", e)
    }
}

internal fun Service.promote(id: Int, notification: Notification, type: Int) {
    try {
        ServiceCompat.startForeground(this, id, notification, type)
    } catch (e: IllegalStateException) {
        Log.w("Idlix", "Could not enter foreground", e)
        stopSelf()
    }
}
