package io.dupuis.joffre

import org.json.JSONObject
import org.unifiedpush.android.connector.FailedReason
import org.unifiedpush.android.connector.PushService
import org.unifiedpush.android.connector.data.PushEndpoint
import org.unifiedpush.android.connector.data.PushMessage

class AlertService : PushService() {
    override fun onNewEndpoint(endpoint: PushEndpoint, instance: String) = Alerts.keep(this, endpoint)

    override fun onMessage(message: PushMessage, instance: String) {
        if (message.decrypted) Alerts.show(this, JSONObject(message.content.decodeToString()))
    }

    override fun onRegistrationFailed(reason: FailedReason, instance: String) = Alerts.failed()

    override fun onUnregistered(instance: String) = Alerts.forget(this)
}
