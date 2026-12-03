package com.masroofi.masroofi_ai

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews

/** ويدجت الشاشة الرئيسية: زر ميكروفون للتسجيل الصوتي + مصروف اليوم والمتبقي. */
class VoiceWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) render(context, manager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        render(context, manager, appWidgetId)
    }

    companion object {
        private const val REQUEST_VOICE = 4101
        private const val REQUEST_OPEN = 4102

        /** يعيد رسم كل نسخ الويدجت المثبّتة. */
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(
                ComponentName(context, VoiceWidgetProvider::class.java)
            )
            for (id in ids) render(context, manager, id)
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Android 12+: يختار النظام التخطيط المناسب للحجم الفعلي.
                RemoteViews(
                    mapOf(
                        SizeF(100f, 40f) to build(context, R.layout.widget_voice),
                        SizeF(200f, 110f) to build(context, R.layout.widget_voice_large),
                    )
                )
            } else {
                // في الوضع العمودي: العرض = MIN_WIDTH والارتفاع = MAX_HEIGHT.
                val options = manager.getAppWidgetOptions(id)
                val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
                val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                val layout = if (height >= 110 && width >= 200) {
                    R.layout.widget_voice_large
                } else {
                    R.layout.widget_voice
                }
                build(context, layout)
            }
            manager.updateAppWidget(id, views)
        }

        private fun build(context: Context, layout: Int): RemoteViews {
            val prefs = context.getSharedPreferences(HomeEntry.PREFS, Context.MODE_PRIVATE)
            val empty = context.getString(R.string.voice_widget_empty)
            val today = prefs.getString(HomeEntry.KEY_TODAY_SPENT, null).orEmpty().ifBlank { empty }
            val remaining = prefs.getString(HomeEntry.KEY_REMAINING, null).orEmpty().ifBlank { empty }
            val updatedAt = prefs.getString(HomeEntry.KEY_UPDATED_AT, null).orEmpty()

            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val voice = PendingIntent.getActivity(
                context, REQUEST_VOICE, HomeEntry.voiceIntent(context), flags
            )
            val open = PendingIntent.getActivity(
                context, REQUEST_OPEN, HomeEntry.launchIntent(context), flags
            )

            return RemoteViews(context.packageName, layout).apply {
                setTextViewText(R.id.widget_today_value, today)
                setTextViewText(R.id.widget_remaining_value, remaining)
                if (layout == R.layout.widget_voice_large) {
                    setTextViewText(
                        R.id.widget_updated_at,
                        if (updatedAt.isBlank()) {
                            context.getString(R.string.voice_widget_open_hint)
                        } else {
                            context.getString(R.string.voice_widget_updated, updatedAt)
                        }
                    )
                }
                setOnClickPendingIntent(android.R.id.background, open)
                setOnClickPendingIntent(R.id.widget_voice_button, voice)
            }
        }
    }
}
