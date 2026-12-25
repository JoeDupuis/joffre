package io.dupuis.joffre

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import androidx.core.net.toUri
import org.json.JSONObject
import org.unifiedpush.android.connector.UnifiedPush
import org.unifiedpush.android.connector.data.PushEndpoint

object Alerts {
    private const val CHANNEL = "turns"
    private const val KEY = "key"
    private const val SUBSCRIPTION = "subscription"
    private const val PATIENCE = 20_000L

    private val main = Handler(Looper.getMainLooper())
    private var waiting: ((JSONObject?) -> Unit)? = null
    private val giveUp = Runnable { settle(null) }
    var moved: (() -> Unit)? = null

    fun subscription(context: Context) = saved(context).getString(SUBSCRIPTION, null)?.let(::JSONObject)

    fun enable(context: Context, key: String, done: (JSONObject?) -> Unit) {
        settle(null)
        waiting = done
        main.postDelayed(giveUp, PATIENCE)
        saved(context).edit { putString(KEY, key) }
        register(context, key)
    }

    fun disable(context: Context) {
        settle(null)
        saved(context).edit { clear() }
        UnifiedPush.unregister(context)
    }

    fun renew(context: Context) {
        if (subscription(context) != null) saved(context).getString(KEY, null)?.let { register(context, it) }
    }

    fun keep(context: Context, endpoint: PushEndpoint) {
        val keys = endpoint.pubKeySet
        if (keys == null || saved(context).getString(KEY, null) == null) return failed()

        val subscription = JSONObject().put("endpoint", endpoint.url).put("p256dh_key", keys.pubKey).put("auth_key", keys.auth)
        val changed = saved(context).getString(SUBSCRIPTION, null) != subscription.toString()
        saved(context).edit { putString(SUBSCRIPTION, subscription.toString()) }
        main.post {
            if (waiting != null) settle(subscription) else if (changed) moved?.invoke()
        }
    }

    fun failed() {
        main.post { settle(null) }
    }

    fun forget(context: Context) {
        saved(context).edit { remove(SUBSCRIPTION) }
    }

    fun nameChannel(context: Context, name: String) {
        val channel = NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_HIGH)
        NotificationManagerCompat.from(context).createNotificationChannel(channel)
    }

    fun silenced(context: Context) =
        NotificationManagerCompat.from(context).getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE

    fun show(context: Context, message: JSONObject) {
        val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (!allowed) return

        val options = message.getJSONObject("options")
        val body = options.getString("body")
        val page = (BuildConfig.SITE + options.getJSONObject("data").getString("path")).toUri()
        val open = Intent(Intent.ACTION_VIEW, page, context, MainActivity::class.java)
        val alert = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.alert)
            .setColor(ContextCompat.getColor(context, R.color.teal))
            .setContentTitle(message.getString("title"))
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .build()
        NotificationManagerCompat.from(context).notify(options.getString("tag"), 0, alert)
    }

    fun clear(context: Context, tag: String) = NotificationManagerCompat.from(context).cancel(tag, 0)

    private fun register(context: Context, key: String) {
        try {
            UnifiedPush.saveDistributor(context, context.packageName)
            UnifiedPush.register(context, vapid = key)
        } catch (_: UnifiedPush.VapidNotValidException) {
            failed()
        }
    }

    private fun settle(subscription: JSONObject?) {
        main.removeCallbacks(giveUp)
        val done = waiting
        waiting = null
        done?.invoke(subscription)
    }

    private fun saved(context: Context) = context.getSharedPreferences("alerts", Context.MODE_PRIVATE)
}
