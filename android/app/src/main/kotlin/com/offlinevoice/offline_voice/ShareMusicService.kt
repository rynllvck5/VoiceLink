package com.offlinevoice.offline_voice

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/**
 * Foreground service while Share Music is active. Android 14 and newer need
 * a running service with the mediaProjection type before the app can get the
 * MediaProjection that audio capture uses.
 */
class ShareMusicService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Share Music",
            NotificationManager.IMPORTANCE_LOW,
        )
        channel.description = "Shows while phone sound is shared in a call."
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            startForeground(
                NOTIFICATION_ID,
                buildNotification(),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
            )
        } catch (error: Exception) {
            Log.w(TAG, "startForeground failed", error)
            ShareMusicEngine.clearPrepared()
            ShareMusicEngine.notifyFailedToStart()
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent == null) {
            ShareMusicEngine.stopCapture("stopped")
            return START_NOT_STICKY
        }
        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
        val data = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(EXTRA_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(EXTRA_DATA)
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            resultCode != Activity.RESULT_OK ||
            data == null
        ) {
            ShareMusicEngine.clearPrepared()
            ShareMusicEngine.notifyFailedToStart()
            stopSelf()
            return START_NOT_STICKY
        }
        if (!ShareMusicEngine.startCapture(applicationContext, resultCode, data)) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (ShareMusicEngine.isRunning) {
            ShareMusicEngine.stopCapture("stopped")
        }
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pending = PendingIntent.getActivity(
            this,
            0,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("VoiceLink")
            .setContentText("Sharing music in the call")
            .setContentIntent(pending)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
    }

    companion object {
        const val EXTRA_RESULT_CODE = "resultCode"
        const val EXTRA_DATA = "data"
        private const val CHANNEL_ID = "share_music"
        private const val NOTIFICATION_ID = 4211
        private const val TAG = "VoiceLinkShare"
    }
}
