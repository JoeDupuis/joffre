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
        intent?.action?.let { tellPage?.invoke(it) }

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
        ask(this, 0)
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    private data class Call(val title: String, val body: String, val question: Question?)
    private data class Question(val title: String, val body: String, val stay: String, val hangUp: String)

    companion object {
        private const val CHANNEL = "calls"
        private const val QUESTIONS = "call questions"
        private const val HANG_UP = "hang-up"
        private const val STAY = "stay"
        private const val ID = 1
        private const val QUESTION_ID = 2
        private var current: Call? = null
        private var running = false
        private var rings = 0
        var tellPage: ((String) -> Unit)? = null

        fun nameChannels(context: Context, calls: String, questions: String) {
            val channel = NotificationChannel(CHANNEL, calls, NotificationManager.IMPORTANCE_DEFAULT)
            val loud = NotificationChannel(QUESTIONS, questions, NotificationManager.IMPORTANCE_HIGH)
            loud.enableVibration(true)
            loud.vibrationPattern = longArrayOf(0, 400, 200, 400, 200, 400)
            NotificationManagerCompat.from(context).createNotificationChannels(listOf(channel, loud))
        }

        fun canAsk(context: Context): Boolean {
            val manager = NotificationManagerCompat.from(context)
            return manager.areNotificationsEnabled() && manager.getNotificationChannel(QUESTIONS)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        fun show(context: Context, alert: JSONObject, watching: Boolean) {
            val title = alert.getString("title")
            val body = alert.optString("body")
            val question = if (alert.optBoolean("question") && alert.has("stay")) Question(title, body, alert.getString("stay"), alert.getString("hangUp")) else null
            current = current?.takeIf { question != null }?.copy(question = question) ?: Call(title, body, question)
            refresh(context)
            ask(context, if (watching) 0 else alert.optInt("rings"))
        }

        @SuppressLint("MissingPermission")
        private fun ask(context: Context, wanted: Int) {
            val manager = NotificationManagerCompat.from(context)
            val question = current?.question
            if (wanted == rings && wanted > 0) return

            rings = wanted
            if (question == null || wanted == 0) manager.cancel(QUESTION_ID) else manager.notify(QUESTION_ID, notification(context, question))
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
            ask(context, 0)
            if (current == null) return

            current = null
            running = false
            context.stopService(Intent(context, CallService::class.java))
        }

        private fun notification(context: Context, call: Call): Notification {
            val open = Intent(context, MainActivity::class.java)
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
                .setStyle(NotificationCompat.CallStyle.forOngoingCall(caller, answer(context, HANG_UP)))
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .setShowWhen(false)
                .setOngoing(true)
                .setSilent(true)
                .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
                .build()
        }

        private fun notification(context: Context, question: Question): Notification {
            val open = Intent(context, MainActivity::class.java)
            return NotificationCompat.Builder(context, QUESTIONS)
                .setSmallIcon(R.drawable.alert)
                .setColor(ContextCompat.getColor(context, R.color.teal))
                .setContentTitle(question.title)
                .setContentText(question.body)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .addAction(0, question.stay, answer(context, STAY))
                .addAction(0, question.hangUp, answer(context, HANG_UP))
                .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
                .build()
        }

        private fun answer(context: Context, action: String) =
            PendingIntent.getService(context, 0, Intent(context, CallService::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE)
    }
}
