package app.askyaway.android.moments

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import app.askyaway.android.MainActivity
import app.askyaway.android.PlaceFiles
import app.askyaway.android.R
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.ui.day.androidDayText
import app.askyaway.core.reminders.LocalNotice
import app.askyaway.core.reminders.LocalNotices
import app.askyaway.core.settings.AppSettings
import java.time.Instant
import java.time.ZoneId

/**
 * Important-day, awake and time-difference reminders (REQ-DAY-005, REQ-DAY-006, REQ-DAY-007) as
 * alarms that post a local notification. The whole plan is replaced on every refresh, settings change,
 * reboot and time-zone change. Inexact alarms (`setAndAllowWhileIdle`) need no exact-alarm permission;
 * a reminder may arrive a few minutes late. Posting needs the notification permission, which the
 * activity asks for when the first reminder is planned (REQ-MOM-004).
 */
class Reminders(context: Context) {
    private val app = context.applicationContext
    private val alarms = app.getSystemService(AlarmManager::class.java)
    private val scheduled = app.getSharedPreferences("reminders", Context.MODE_PRIVATE)

    /** Replaces the scheduled alarms with the current plan and returns it. */
    fun schedule(now: Instant = Instant.now()): List<LocalNotice> {
        val files = PlaceFiles(app)
        val settings = AppSettings(app.filesDir).load()
        val places = files.store.places()
        val cached = places.map { it.city.id }.distinct().mapNotNull { id -> files.cache.load(id)?.place?.let { id to it } }.toMap()
        val home = settings.homeCity?.let { ZoneId.of(it.tz) } ?: ZoneId.systemDefault()
        val plan = LocalNotices.plan(places, cached, settings, home, now, androidDayText(app))

        for (id in scheduled.getStringSet(KEY_IDS, emptySet()).orEmpty()) {
            alarm(id, null, PendingIntent.FLAG_NO_CREATE)?.let { alarms.cancel(it); it.cancel() }
        }
        for (notice in plan) {
            alarm(notice.id, notice, PendingIntent.FLAG_UPDATE_CURRENT)?.let {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, notice.fireAt.toEpochMilli(), it)
            }
        }
        scheduled.edit().putStringSet(KEY_IDS, plan.map { it.id }.toSet()).apply()
        return plan
    }

    private fun alarm(id: String, notice: LocalNotice?, flag: Int): PendingIntent? {
        val intent = Intent(app, ReminderReceiver::class.java)
            .setAction(ACTION_FIRE)
            .setData(Uri.fromParts("askyaway-notice", id, null))
        notice?.let {
            intent.putExtra(Moments.EXTRA_PLACE, it.placeId).putExtra(EXTRA_TITLE, it.title).putExtra(EXTRA_BODY, it.body)
        }
        return PendingIntent.getBroadcast(app, 0, intent, flag or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Posts a fired reminder; tapping it opens Their day for the place. Nothing without permission. */
    fun post(id: String, placeId: String, title: String, body: String) {
        if (!Moments(app).canNotify()) return
        val manager = NotificationManagerCompat.from(app)
        manager.createNotificationChannel(
            NotificationChannel(Moments.CHANNEL, app.catalogueOrNull("set.notifications") ?: Moments.CHANNEL, NotificationManager.IMPORTANCE_DEFAULT),
        )
        val open = Intent(app, MainActivity::class.java)
            .setAction(id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(Moments.EXTRA_PLACE, placeId)
        val notification = NotificationCompat.Builder(app, Moments.CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(app, id.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .build()
        try {
            manager.notify(id, 0, notification)
        } catch (_: SecurityException) {
            // permission withdrawn in the meantime
        }
    }

    companion object {
        const val ACTION_FIRE = "app.askyaway.android.REMINDER"
        const val EXTRA_TITLE = "app.askyaway.title"
        const val EXTRA_BODY = "app.askyaway.body"
        private const val KEY_IDS = "ids"
    }
}

/** Fires a reminder, or replans after a reboot, an app update or a clock or time-zone change. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = Reminders(context)
        if (intent.action == Reminders.ACTION_FIRE) {
            val id = intent.data?.schemeSpecificPart ?: return
            val place = intent.getStringExtra(Moments.EXTRA_PLACE) ?: return
            reminders.post(id, place, intent.getStringExtra(Reminders.EXTRA_TITLE).orEmpty(), intent.getStringExtra(Reminders.EXTRA_BODY).orEmpty())
        } else {
            reminders.schedule()
        }
    }
}
