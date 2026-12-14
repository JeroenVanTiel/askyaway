package app.askyaway.android.moments

import android.content.Context
import android.util.Log
import app.askyaway.android.PlaceFiles
import app.askyaway.core.placefile.FetchTrigger
import app.askyaway.core.push.PushPayload
import com.google.android.gms.tasks.Task
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlin.coroutines.resume
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * FCM topics follow the places' cities: one topic `city_<id>` per distinct city, nothing else
 * (REQ-MOM-001). Only topics whose call succeeded are remembered, so a failed call is made again on
 * the next sync; the SDK itself queues topic calls until it has a registration token. Without the owner's google-services.json Firebase is not set up and this does nothing.
 */
class PushTopics(context: Context) {
    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("push", Context.MODE_PRIVATE)

    private val enabled get() = FirebaseApp.getApps(app).isNotEmpty()

    suspend fun sync() {
        if (!enabled) return
        val desired = PlaceFiles(app).store.places().map { PushPayload.topic(it.city.id) }.distinct()
        val current = prefs.getStringSet(KEY, emptySet()).orEmpty().toMutableSet()
        val messaging = FirebaseMessaging.getInstance()
        for (topic in desired - current) if (messaging.subscribeToTopic(topic).succeeded()) current += topic
        for (topic in (current - desired.toSet()).sorted()) if (messaging.unsubscribeFromTopic(topic).succeeded()) current -= topic
        prefs.edit().putStringSet(KEY, current).apply()
    }

    private suspend fun Task<Void>.succeeded(): Boolean = suspendCancellableCoroutine { done ->
        addOnCompleteListener { done.resume(it.isSuccessful) }
    }

    private companion object {
        const val KEY = "topics"
    }
}

/**
 * A data-only moment push (push-payload.v1). An invalid payload or a city without a place is dropped.
 * A valid one refetches that city's place file, then notifies per the moment policy; the text is
 * built on the device (REQ-MOM-002). Without the permission the moment stays a line in Their day.
 */
class PushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val push = runCatching { PushPayload.parse(message.data) }.getOrElse {
            Log.w(TAG, "dropped an invalid push: ${it.message}")
            return
        }
        val files = PlaceFiles(this)
        if (files.store.places().none { it.city.id == push.cityId }) return
        runBlocking { files.refresh(push.cityId, FetchTrigger.Push(push.cityId)) }
        val moments = Moments(this)
        moments.post(moments.process(push))
    }

    private companion object {
        const val TAG = "AskyPush"
    }
}
