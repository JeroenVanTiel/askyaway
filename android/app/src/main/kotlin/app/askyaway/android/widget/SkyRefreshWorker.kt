package app.askyaway.android.widget

import android.content.Context
import androidx.glance.appwidget.updateAll
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import app.askyaway.android.PlaceFiles
import app.askyaway.android.moments.Moments
import app.askyaway.android.moments.PushTopics
import app.askyaway.android.moments.Reminders
import app.askyaway.core.placefile.FetchTrigger
import java.util.concurrent.TimeUnit

/**
 * Every 15 minutes while a widget is on the home screen (REQ-SKY-003, NFR-006): refetch place files
 * older than 3 hours (FetchPolicy, Scheduled trigger), then redraw the widgets from the cache. Without
 * network the fetch fails quietly and the sky still moves on from the cached forecast. New moments
 * in the refreshed files notify from here too.
 */
class SkyRefreshWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        PlaceFiles(applicationContext).refresh(FetchTrigger.Scheduled)
        // Moments need the permission; without it they wait for the app, which asks (REQ-MOM-004).
        val moments = Moments(applicationContext)
        if (moments.canNotify()) moments.post(moments.process())
        Reminders(applicationContext).schedule()
        PushTopics(applicationContext).sync()
        SkyWidget().updateAll(applicationContext)
        return Result.success()
    }

    companion object {
        private const val NAME = "sky-widget-refresh"

        fun schedule(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                NAME, ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SkyRefreshWorker>(15, TimeUnit.MINUTES).build(),
            )
        }

        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(NAME)
        }
    }
}
