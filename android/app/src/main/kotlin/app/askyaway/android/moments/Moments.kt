package app.askyaway.android.moments

import app.askyaway.android.billing.Store
import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import app.askyaway.android.MainActivity
import app.askyaway.android.PlaceFiles
import app.askyaway.android.R
import app.askyaway.android.catalogueOrNull
import app.askyaway.core.moments.MomentCandidate
import app.askyaway.core.moments.MomentLedgerFile
import app.askyaway.core.moments.MomentPolicy
import app.askyaway.core.moments.MomentRecord
import app.askyaway.core.moments.PlaceFileMoments
import app.askyaway.core.moments.SkyCardModel
import app.askyaway.core.panel.clock
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.push.PushPayload
import app.askyaway.core.settings.AppSettings
import java.time.Instant
import java.time.ZoneId

/**
 * Moments from the cached place files (REQ-MOM-003): decided by the policy, notified with text built
 * on the device (REQ-MOM-002), kept in the ledger for Their day. They arrive by FCM push (PushService)
 * and are also found when the files refresh, in case a push was missed. The notification permission
 * is asked only when a moment is ready (REQ-MOM-004), by the activity.
 */
class Moments(context: Context) {
    private val app = context.applicationContext
    private val files = PlaceFiles(app)
    private val settings = AppSettings(app.filesDir)
    private val ledgerFile = MomentLedgerFile(app.filesDir)
    private val lookup: (String, Map<String, String>) -> String? = { key, args -> app.catalogueOrNull(key, args) }

    private fun file(cityId: String): PlaceFile? = files.cache.load(cityId)?.place

    /** Runs the policy over the place files and returns the moments ready to notify. */
    fun process(now: Instant = Instant.now()): List<MomentCandidate> {
        val current = settings.load()
        val places = files.store.places()
        val cached = places.map { it.city.id }.distinct().mapNotNull { id -> file(id)?.let { id to it } }.toMap()
        val home = current.homeCity?.let { ZoneId.of(it.tz) } ?: ZoneId.systemDefault()
        val (ledger, ready) = PlaceFileMoments.process(
            ledgerFile.load(), PlaceFileMoments.candidates(places, cached, now), current::notifies,
            premium = Store.premium(app), policy = MomentPolicy(home), now = now,
        )
        ledgerFile.save(ledger)
        return ready
    }

    /** A push (push-payload.v1) for a city: the policy decides per place, like moments from files. */
    fun process(push: PushPayload, now: Instant = Instant.now()): List<MomentCandidate> {
        val current = settings.load()
        val home = current.homeCity?.let { ZoneId.of(it.tz) } ?: ZoneId.systemDefault()
        val candidates = PlaceFileMoments.pushCandidates(push, files.store.places(), file(push.cityId), now)
        if (candidates.isEmpty()) return emptyList()
        val (ledger, ready) = PlaceFileMoments.process(
            ledgerFile.load(), candidates, current::notifies, premium = Store.premium(app), policy = MomentPolicy(home), now = now,
        )
        ledgerFile.save(ledger)
        return ready
    }

    fun canNotify(): Boolean =
        (Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(app, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
            NotificationManagerCompat.from(app).areNotificationsEnabled()

    /** Posts one notification per moment; tapping it opens the sky card. Does nothing without permission. */
    fun post(ready: List<MomentCandidate>) {
        if (ready.isEmpty() || !canNotify()) return
        val manager = NotificationManagerCompat.from(app)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, lookup("set.notifications", emptyMap()) ?: CHANNEL, NotificationManager.IMPORTANCE_DEFAULT),
        )
        val places = files.store.places()
        for (candidate in ready) {
            val place = places.firstOrNull { it.id == candidate.placeId } ?: continue
            val text = PlaceFileMoments.text(candidate, place, file(place.city.id), lookup) ?: continue
            val tag = "moment.${candidate.placeId}.${candidate.momentId}"
            val open = Intent(app, MainActivity::class.java)
                .setAction(tag)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(EXTRA_PLACE, candidate.placeId)
                .putExtra(EXTRA_MOMENT, candidate.momentId)
            val notification = NotificationCompat.Builder(app, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(text.title)
                .setContentText(text.body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text.body))
                .setAutoCancel(true)
                .setContentIntent(PendingIntent.getActivity(app, tag.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                .build()
            try {
                manager.notify(tag, 0, notification)
            } catch (_: SecurityException) {
                return // permission withdrawn in the meantime
            }
        }
    }

    /** Lines for moments that did not notify, newest first (REQ-MOM-003). */
    fun quiet(placeId: String, now: Instant = Instant.now()): List<QuietMoment> {
        val place = files.store.places().firstOrNull { it.id == placeId } ?: return emptyList()
        val zone = ZoneId.of(place.city.tz)
        return PlaceFileMoments.quiet(ledgerFile.load(), placeId, now).mapNotNull { record ->
            val text = PlaceFileMoments.text(record.candidate(), place, file(place.city.id), lookup) ?: return@mapNotNull null
            QuietMoment(record.momentId, text.title, clock(record.at, zone))
        }
    }

    /** The card for a moment of a place, from the place file or else the ledger. */
    fun card(placeId: String, momentId: String, now: Instant = Instant.now()): SkyCardModel? {
        val place = files.store.places().firstOrNull { it.id == placeId } ?: return null
        val file = file(place.city.id)
        val type = file?.moments?.firstOrNull { it.id == momentId }?.type
            ?: ledgerFile.load().records.firstOrNull { it.momentId == momentId && it.placeId == placeId }?.type
            ?: return null
        return SkyCardModel.make(type, place, file, now, settings.load().temperatureUnit, lookup)
    }

    /** Send this sky (REQ-DAY-008): the place's current sky without a moment. */
    fun skyNow(placeId: String, now: Instant = Instant.now()): SkyCardModel? {
        val place = files.store.places().firstOrNull { it.id == placeId } ?: return null
        return SkyCardModel.now(place, file(place.city.id), now, settings.load().temperatureUnit, lookup)
    }

    /** Forget a deleted place's moments. */
    fun forget(placeId: String) {
        ledgerFile.save(ledgerFile.load().removing(placeId))
        NotificationManagerCompat.from(app).activeNotifications
            .filter { it.tag?.startsWith("moment.$placeId.") == true }
            .forEach { NotificationManagerCompat.from(app).cancel(it.tag, it.id) }
    }

    companion object {
        const val CHANNEL = "moments"
        const val EXTRA_PLACE = "app.askyaway.place"
        const val EXTRA_MOMENT = "app.askyaway.moment"
    }
}

data class QuietMoment(val momentId: String, val line: String, val time: String)

private fun MomentRecord.candidate() = MomentCandidate(placeId, cityId, momentId, type, severity, at)
