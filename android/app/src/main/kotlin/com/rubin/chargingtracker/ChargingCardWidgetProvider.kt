package com.rubin.chargingtracker

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

/**
 * Shows the card image drawn by the app; a tap opens the log charge sheet.
 *
 * The progress fill depends on today's date, so it is painted here and refreshed
 * just after every midnight, without the app having to be opened.
 */
class ChargingCardWidgetProvider : HomeWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_DAILY_REFRESH,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, ChargingCardWidgetProvider::class.java),
                )
                if (ids.isNotEmpty()) onUpdate(context, manager, ids)
            }
            else -> super.onReceive(context, intent)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        // Every update sets the next one. Android also sends an update after a
        // reboot, which is when alarms are lost.
        scheduleDailyRefresh(context)

        val card = loadCard(widgetData)
        val logCharge = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse(LOG_CHARGE_URI),
        )

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.charging_card_widget).apply {
                setOnClickPendingIntent(R.id.widget_root, logCharge)
                if (card != null) {
                    setImageViewBitmap(R.id.widget_card, card)
                    setViewVisibility(R.id.widget_card, View.VISIBLE)
                    setViewVisibility(R.id.widget_placeholder, View.GONE)
                }
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    /** The last widget was removed. */
    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(refreshIntent(context))
    }

    private fun loadCard(widgetData: SharedPreferences): Bitmap? {
        val path = widgetData.getString(IMAGE_KEY, null) ?: return null
        val options = BitmapFactory.Options().apply { inMutable = true }
        val card = BitmapFactory.decodeFile(path, options) ?: return null
        widgetData.getString(PROGRESS_KEY, null)?.let { drawProgress(card, JSONObject(it)) }
        return card
    }

    /** Fills the empty track in the image up to today. */
    private fun drawProgress(card: Bitmap, progress: JSONObject) {
        val lastChargeDay = progress.getLong("lastChargeDay")
        val nextChargeDay = progress.getLong("nextChargeDay")
        val today = today()
        val isDue = today >= nextChargeDay
        val fraction = if (isDue) {
            1f
        } else {
            ((today - lastChargeDay).toFloat() / (nextChargeDay - lastChargeDay)).coerceIn(0f, 1f)
        }

        val track = RectF(
            progress.getDouble("left").toFloat(),
            progress.getDouble("top").toFloat(),
            progress.getDouble("right").toFloat(),
            progress.getDouble("bottom").toFloat(),
        )
        val radius = track.height() / 2
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = progress.getLong("color").toInt()
            alpha = if (isDue) DUE_ALPHA else FILL_ALPHA
        }

        Canvas(card).apply {
            clipPath(Path().apply { addRoundRect(track, radius, radius, Path.Direction.CW) })
            drawRect(track.left, track.top, track.left + track.width() * fraction, track.bottom, fill)
        }
    }

    /** Today's local date as days since 1970, matching what the app saves. */
    private fun today(): Long {
        val now = System.currentTimeMillis()
        return Math.floorDiv(now + TimeZone.getDefault().getOffset(now), AlarmManager.INTERVAL_DAY)
    }

    /**
     * Inexact and without waking the device: a sleeping phone refreshes the
     * widget when it is next in use. This needs no alarm permission.
     */
    private fun scheduleDailyRefresh(context: Context) {
        val midnight = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        context.getSystemService(AlarmManager::class.java).setWindow(
            AlarmManager.RTC,
            midnight.timeInMillis,
            AlarmManager.INTERVAL_FIFTEEN_MINUTES,
            refreshIntent(context),
        )
    }

    private fun refreshIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, ChargingCardWidgetProvider::class.java).setAction(ACTION_DAILY_REFRESH),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private companion object {
        const val IMAGE_KEY = "charging_card"
        const val PROGRESS_KEY = "charging_progress"
        const val LOG_CHARGE_URI = "chargingtracker://log"
        const val ACTION_DAILY_REFRESH = "com.rubin.chargingtracker.DAILY_REFRESH"
        const val FILL_ALPHA = 115
        const val DUE_ALPHA = 166
    }
}
