package app.circles.talkloc

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder

/**
 * Keeps PinTalk allowed to use the microphone while the screen is off.
 * Android only lets an app record in the background while a foreground
 * service of type "microphone" is running. The notification has a Talk
 * button so you can speak from the lock screen.
 */
class MicService : Service() {

    companion object {
        const val CHANNEL = "pintalk_voice"
        const val NOTIFICATION_ID = 4242
        const val ACTION_TOGGLE = "app.circles.talkloc.TOGGLE"
        const val ACTION_TALKING = "app.circles.talkloc.TALKING"
        const val ACTION_STOP = "app.circles.talkloc.STOP"

        @Volatile
        var onToggle: (() -> Unit)? = null

        @Volatile
        var talking: Boolean = false
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_TOGGLE -> {
                onToggle?.invoke()
                return START_NOT_STICKY
            }
            ACTION_STOP -> {
                stopForeground(true)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_TALKING -> {
                talking = intent.getBooleanExtra("on", false)
            }
        }
        show()
        return START_NOT_STICKY
    }

    private fun show() {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "PinTalk voice", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)

        val toggle = PendingIntent.getService(
            this, 1,
            Intent(this, MicService::class.java).setAction(ACTION_TOGGLE),
            flags
        )
        val open = PendingIntent.getActivity(
            this, 2,
            packageManager.getLaunchIntentForPackage(packageName),
            flags
        )

        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(if (talking) "PinTalk: you are talking" else "PinTalk is on")
            .setContentText(
                if (talking) "Tap Stop when you are done."
                else "Tap Talk to speak. Tap Stop to listen again."
            )
            .setOngoing(true)
            .setContentIntent(open)

        val action = Notification.Action.Builder(
            Icon.createWithResource(this, android.R.drawable.ic_btn_speak_now),
            if (talking) "Stop" else "Talk",
            toggle
        ).build()
        builder.addAction(action)
        return builder.build()
    }
}
