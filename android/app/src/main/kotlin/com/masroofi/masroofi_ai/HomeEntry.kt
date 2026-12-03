package com.masroofi.masroofi_ai

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.os.Build

/**
 * نقاط الإدخال الصوتي من خارج التطبيق: الويدجت، بلاطة الإعدادات السريعة، واختصار المشغّل.
 * كلها تفتح [MainActivity] بالإجراء [ACTION_VOICE_ENTRY].
 */
internal object HomeEntry {
    const val ACTION_VOICE_ENTRY = "com.masroofi.action.VOICE_ENTRY"
    const val ACTION_VALUE_VOICE = "voice"

    const val PREFS = "masroofi_widget"
    const val KEY_TODAY_SPENT = "today_spent"
    const val KEY_REMAINING = "remaining"
    const val KEY_UPDATED_AT = "updated_at"

    private const val SHORTCUT_ID = "voice_entry"

    /** نيّة فتح شاشة التسجيل الصوتي؛ صريحة على الصنف فتعمل مع النكهتين (prod و qa). */
    fun voiceIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java)
            .setAction(ACTION_VOICE_ENTRY)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)

    /** نيّة فتح التطبيق بشكل عادي (كما يفعل المشغّل). */
    fun launchIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)

    fun isVoiceIntent(intent: Intent?): Boolean = intent?.action == ACTION_VOICE_ENTRY

    private fun components(context: Context) = listOf(
        ComponentName(context, VoiceWidgetProvider::class.java),
        ComponentName(context, VoiceTileService::class.java),
    )

    fun areEnabled(context: Context): Boolean {
        val state = context.packageManager.getComponentEnabledSetting(
            ComponentName(context, VoiceWidgetProvider::class.java)
        )
        // الحالة الافتراضية تعني قيمة الـ manifest (android:enabled="true").
        return state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT ||
            state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        for (component in components(context)) {
            context.packageManager.setComponentEnabledSetting(
                component, state, PackageManager.DONT_KILL_APP
            )
        }
        if (enabled) {
            publishShortcut(context)
            VoiceWidgetProvider.updateAll(context)
        } else {
            removeShortcut(context)
        }
    }

    /** يضيف (أو يحدّث) الاختصار الديناميكي "تسجيل صوتي" عند الضغط المطوّل على الأيقونة. */
    fun publishShortcut(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return
        try {
            val shortcut = ShortcutInfo.Builder(context, SHORTCUT_ID)
                .setShortLabel(context.getString(R.string.voice_shortcut_short))
                .setLongLabel(context.getString(R.string.voice_shortcut_long))
                .setIcon(Icon.createWithResource(context, R.drawable.ic_shortcut_voice))
                .setIntent(voiceIntent(context))
                .build()
            manager.enableShortcuts(listOf(SHORTCUT_ID))
            manager.addDynamicShortcuts(listOf(shortcut))
        } catch (_: RuntimeException) {
            // حدّ المعدّل أو مستخدم مقفل: نتجاهل بهدوء ونعيد المحاولة في الإقلاع التالي.
        }
    }

    fun removeShortcut(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return
        try {
            manager.removeDynamicShortcuts(listOf(SHORTCUT_ID))
            // الاختصارات المثبّتة لا تُحذف؛ نعطّلها حتى لا تفتح ميزة معطّلة.
            manager.disableShortcuts(listOf(SHORTCUT_ID))
        } catch (_: RuntimeException) {
        }
    }
}
