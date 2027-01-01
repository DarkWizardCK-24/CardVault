package com.cardvaultt.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import java.text.NumberFormat
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Locale

/**
 * "Upcoming" home-screen widget: the next few due dates, EMIs, renewals and statement days.
 * Data is written by the app (HomeWidgetSync) only when the user turns the widget on, and never
 * includes card numbers. Days-left is computed here so the widget stays correct while locked.
 */
class UpcomingWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val enabled = widgetData.getBoolean("cv_enabled", false)
        val items = try {
            JSONArray(widgetData.getString("cv_items", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        val today = LocalDate.now()
        val money = NumberFormat.getCurrencyInstance(Locale("en", "IN")).apply { maximumFractionDigits = 0 }

        val rows = listOf(
            Triple(R.id.row1, R.id.title1, R.id.when1),
            Triple(R.id.row2, R.id.title2, R.id.when2),
            Triple(R.id.row3, R.id.title3, R.id.when3),
        )

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_upcoming)
            val launch = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            )

            var shown = 0
            if (enabled) {
                for (i in 0 until items.length()) {
                    if (shown >= rows.size) break
                    val o = items.getJSONObject(i)
                    val date = try { LocalDate.parse(o.getString("date")) } catch (_: Exception) { continue }
                    val days = ChronoUnit.DAYS.between(today, date)
                    if (days < 0) continue
                    val (row, title, whenView) = rows[shown]
                    val amount = if (o.has("amount")) " · " + money.format(o.getLong("amount")) else ""
                    views.setViewVisibility(row, View.VISIBLE)
                    views.setTextViewText(title, o.optString("title"))
                    views.setTextViewText(
                        whenView,
                        when (days) {
                            0L -> "Today"
                            1L -> "Tomorrow"
                            else -> "In $days days"
                        } + amount
                    )
                    views.setTextColor(whenView, if (days <= 2) 0xFFF2B36B.toInt() else 0xFFB9BCC6.toInt())
                    shown++
                }
            }
            for (k in shown until rows.size) views.setViewVisibility(rows[k].first, View.GONE)
            views.setViewVisibility(R.id.empty, if (shown == 0) View.VISIBLE else View.GONE)
            views.setTextViewText(
                R.id.empty,
                if (enabled) "Nothing due in the next few weeks" else "Turn on the widget in CardVault › More › Home widget"
            )
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
