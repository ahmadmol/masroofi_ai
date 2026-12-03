package com.masroofi.masroofi_ai

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.text.DateFormat
import java.util.Date

/**
 * قناة `masroofi/home_entry` بين Dart والويدجت/البلاطة/الاختصار.
 *
 * Dart→native: consumeInitialAction, updateWidget, setEntryPointsEnabled,
 * areEntryPointsEnabled, requestPinWidget.
 * native→Dart: onAction("voice") عند وصول نيّة صوتية إلى نشاط قائم.
 */
internal class HomeEntryChannel(private val activity: Activity) {
    private var channel: MethodChannel? = null

    /** إجراء لم يستهلكه Dart بعد (يُحفظ عبر إعادة إنشاء النشاط). */
    private var pendingAction: String? = null

    fun onCreate(savedInstanceState: Bundle?, intent: Intent?) {
        pendingAction = when {
            savedInstanceState != null -> savedInstanceState.getString(KEY_PENDING)
            intent != null && HomeEntry.isVoiceIntent(intent) &&
                (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0 ->
                HomeEntry.ACTION_VALUE_VOICE
            else -> null
        }
        if (HomeEntry.areEnabled(activity)) HomeEntry.publishShortcut(activity)
    }

    fun onSaveInstanceState(outState: Bundle) {
        outState.putString(KEY_PENDING, pendingAction)
    }

    fun onNewIntent(intent: Intent) {
        if (!HomeEntry.isVoiceIntent(intent)) return
        pendingAction = HomeEntry.ACTION_VALUE_VOICE
        val current = channel ?: return
        current.invokeMethod(
            "onAction",
            HomeEntry.ACTION_VALUE_VOICE,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    pendingAction = null
                }

                // إن لم يكن معالج Dart جاهزًا بعد، يبقى الإجراء معلّقًا لـ consumeInitialAction.
                override fun error(code: String, message: String?, details: Any?) {}
                override fun notImplemented() {}
            }
        )
    }

    fun register(messenger: BinaryMessenger) {
        val created = MethodChannel(messenger, CHANNEL)
        channel = created
        created.setMethodCallHandler { call, result ->
            val context: Context = activity.applicationContext
            when (call.method) {
                "consumeInitialAction" -> {
                    val action = pendingAction
                    pendingAction = null
                    result.success(action)
                }
                "updateWidget" -> {
                    val today = call.argument<String>("todaySpent")
                    val remaining = call.argument<String>("remaining")
                    if (today == null || remaining == null) {
                        result.error("INVALID_ARGS", "todaySpent و remaining مطلوبان", null)
                        return@setMethodCallHandler
                    }
                    context.getSharedPreferences(HomeEntry.PREFS, Context.MODE_PRIVATE)
                        .edit()
                        .putString(HomeEntry.KEY_TODAY_SPENT, today)
                        .putString(HomeEntry.KEY_REMAINING, remaining)
                        .putString(
                            HomeEntry.KEY_UPDATED_AT,
                            DateFormat.getTimeInstance(DateFormat.SHORT).format(Date())
                        )
                        .apply()
                    VoiceWidgetProvider.updateAll(context)
                    result.success(null)
                }
                "setEntryPointsEnabled" -> {
                    val enabled = call.arguments as? Boolean
                    if (enabled == null) {
                        result.error("INVALID_ARGS", "قيمة منطقية مطلوبة", null)
                        return@setMethodCallHandler
                    }
                    HomeEntry.setEnabled(context, enabled)
                    result.success(null)
                }
                "areEntryPointsEnabled" -> result.success(HomeEntry.areEnabled(context))
                "requestPinWidget" -> result.success(requestPinWidget(context))
                else -> result.notImplemented()
            }
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun requestPinWidget(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        if (!HomeEntry.areEnabled(context)) return false
        val manager = context.getSystemService(AppWidgetManager::class.java) ?: return false
        if (!manager.isRequestPinAppWidgetSupported) return false
        return try {
            manager.requestPinAppWidget(
                ComponentName(context, VoiceWidgetProvider::class.java), null, null
            )
        } catch (_: RuntimeException) {
            false
        }
    }

    companion object {
        const val CHANNEL = "masroofi/home_entry"
        private const val KEY_PENDING = "masroofi.home_entry.pending"
    }
}
