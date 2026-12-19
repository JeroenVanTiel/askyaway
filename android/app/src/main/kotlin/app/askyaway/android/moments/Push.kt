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
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * FCM topics follow the places' cities: one topic `city_<id>` per distinct city, nothing else
 * (REQ-MOM-001), and only while notifications are allowed (privacy policy, "Notifications"). Until
 * then Firebase does not register at all: auto-init is off in the manifest and is turned on with the
 * first subscription. When notifications are turned off, the next sync unsubscribes every topic and
 * turns auto-init off again. Only topics whose call succeeded are remembered, so a failed call is
 * made again on the next sync; the SDK itself queues topic calls until it has a registration token.
 * Syncs run one at a time, so overlapping ones do not repeat the same call. Without the owner's
 * google-services.json Firebase is not set up and this does nothing.
 */
class PushTopics(context: Context) {
    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("push", Context.MODE_PRIVATE)

    private val enabled get() = FirebaseApp.getApps(app).isNotEmpty()

    suspend fun sync() = lock.withLock {
        if (!enabled) return@withLock
        val allowed = Moments(app).canNotify()
        val desired = if (allowed) PlaceFiles(app).store.places().map { PushPayload.topic(it.city.id) }.distinct() else emptyList()
        val current = prefs.getStringSet(KEY, emptySet()).orEmpty().toMutableSet()
        if (desired.isEmpty() && current.isEmpty()) return@withLock
        val messaging = FirebaseMessaging.getInstance()
        if (allowed) messaging.isAutoInitEnabled = true
        for (topic in desired - current) if (messaging.subscribeToTopic(topic).succeeded()) current += topic
        for (topic in (current - desired.toSet()).sorted()) if (messaging.unsubscribeFromTopic(topic).succeeded()) current -= topic
        if (!allowed && current.isEmpty()) messaging.isAutoInitEnabled = false
        prefs.edit().putStringSet(KEY, current).apply()
    }

    private suspend fun Task<Void>.succeeded(): Boolean = suspendCancellableCoroutine { done ->
        addOnCompleteListener { done.resume(it.isSuccessful) }
    }

    private companion object {
        const val KEY = "topics"
        /** One lock for the whole process: the activity and the refresh worker both sync. */
        val lock = Mutex()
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
