package com.offlinemessenger.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Foreground service that keeps the process (and therefore the active
 * BLE GATT connection) alive while the app is backgrounded or the screen
 * is locked.
 *
 * WHY THIS EXISTS: without a foreground service, Android can suspend or
 * kill a backgrounded app's process within seconds to a few minutes
 * (timing varies a lot by OEM -- Samsung/Xiaomi/etc. are typically more
 * aggressive than stock Android), which silently drops the Bluetooth
 * connection. A foreground service with a visible notification tells the
 * OS "this app is doing something the user cares about right now" and
 * meaningfully extends how long the connection survives in the
 * background. It does not guarantee indefinite background life --
 * Android can still reclaim resources under memory pressure -- but it is
 * the standard, OS-sanctioned way to ask for more runway.
 *
 * This service does not itself touch Bluetooth APIs. It is intentionally
 * "dumb": its only job is to exist as a foreground process with a
 * notification, while the actual BLE connection continues to live in the
 * Dart/Flutter engine running in the same process. Start it when a chat
 * connection becomes active; stop it when the user disconnects or leaves
 * the chat screen.
 */
class BluetoothForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "offline_messenger_connection"
        const val NOTIFICATION_ID = 1001
        const val ACTION_START = "com.offlinemessenger.app.START_FOREGROUND"
        const val ACTION_STOP = "com.offlinemessenger.app.STOP_FOREGROUND"
        const val EXTRA_PEER_NAME = "peer_name"
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
            else -> {
                val peerName = intent?.getStringExtra(EXTRA_PEER_NAME) ?: "a nearby device"
                startForegroundWithNotification(peerName)
            }
        }
        // START_STICKY: if Android still kills the process under memory
        // pressure despite the foreground priority, ask the OS to restart
        // the service (without redelivering the original intent) rather
        // than leaving it dead silently.
        return START_STICKY
    }

    private fun startForegroundWithNotification(peerName: String) {
        createNotificationChannelIfNeeded()

        val openAppIntent = packageManager
            .getLaunchIntentForPackage(packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP }
        val contentPendingIntent = PendingIntent.getActivity(
            this, 0, openAppIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Connected to $peerName")
            .setContentText("Offline Messenger is keeping your chat connection alive.")
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setOngoing(true)
            .setContentIntent(contentPendingIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // Android 14+ requires declaring the foreground service type
            // explicitly at call time as well as in the manifest.
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannelIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val existing = manager.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Active Bluetooth connection",
                    NotificationManager.IMPORTANCE_LOW // low = no sound/heads-up, just persistent
                ).apply {
                    description = "Shown while Offline Messenger is connected to a nearby device"
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
