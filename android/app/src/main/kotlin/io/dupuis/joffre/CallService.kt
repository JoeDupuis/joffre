package io.dupuis.joffre

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.IconCompat
import org.json.JSONObject

class CallService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == HANG_UP) hangUp?.invoke()

        val call = current
        if (call == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (running) return START_NOT_STICKY

        running = try {
            ServiceCompat.startForeground(this, ID, notification(this, call), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            true
        } catch (_: IllegalStateException) {
            false
        } catch (_: SecurityException) {
            false
        }
        if (!running) stopSelf()
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        current = null
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    private data class Call(val title: String, val body: String, val startedAt: Long, val silent: Boolean)

    companion object {
        private const val CHANNEL = "calls"
        private const val HANG_UP = "hang up"
        private const val ID = 1
        private var current: Call? = null
        private var running = false
        var hangUp: (() -> Unit)? = null

        fun nameChannel(context: Context, name: String) {
            val channel = NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_DEFAULT)
            NotificationManagerCompat.from(context).createNotificationChannel(channel)
        }

        fun show(context: Context, alert: JSONObject, silent: Boolean) {
            val startedAt = current?.startedAt ?: System.currentTimeMillis()
            current = Call(alert.getString("title"), alert.optString("body"), startedAt, silent)
            refresh(context)
        }

        @SuppressLint("MissingPermission")
        fun refresh(context: Context) {
            val call = current ?: return
            if (running) NotificationManagerCompat.from(context).notify(ID, notification(context, call)) else start(context)
        }

        fun start(context: Context) {
            if (current == null || running) return

            try {
                context.startService(Intent(context, CallService::class.java))
            } catch (_: IllegalStateException) {
                return
            }
        }

        fun stop(context: Context) {
            if (current == null) return

            current = null
            running = false
            context.stopService(Intent(context, CallService::class.java))
        }

        private fun notification(context: Context, call: Call): Notification {
            val open = Intent(context, MainActivity::class.java)
            val end = Intent(context, CallService::class.java).setAction(HANG_UP)
            val caller = Person.Builder()
                .setName(call.title)
                .setIcon(IconCompat.createWithResource(context, R.mipmap.ic_launcher))
                .setImportant(true)
                .build()
            return NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.alert)
                .setColor(ContextCompat.getColor(context, R.color.teal))
                .setContentTitle(call.title)
                .setContentText(call.body)
                .setStyle(NotificationCompat.CallStyle.forOngoingCall(caller, PendingIntent.getService(context, 0, end, PendingIntent.FLAG_IMMUTABLE)))
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .setWhen(call.startedAt)
                .setUsesChronometer(true)
                .setOngoing(true)
                .setSilent(call.silent)
                .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
                .build()
        }
    }
}
