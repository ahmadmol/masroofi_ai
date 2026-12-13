package com.masroofi.masroofi_ai

import android.app.Application
import android.view.View
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class VoiceWidgetLayoutTest {
    @Test
    @Config(qualifiers = "ar-rSY-ldrtl")
    fun arabicLauncherKeepsTheMicOnTheRight() = checkLayouts(View.LAYOUT_DIRECTION_RTL)

    @Test
    @Config(qualifiers = "en-rUS-ldltr")
    fun englishLauncherKeepsTheMicOnTheRight() = checkLayouts(View.LAYOUT_DIRECTION_LTR)

    private fun checkLayouts(direction: Int) {
        val context = RuntimeEnvironment.getApplication()
        val host = FrameLayout(context).apply { layoutDirection = direction }
        for (layout in listOf(R.layout.widget_voice, R.layout.widget_voice_preview, R.layout.widget_voice_large)) {
            val views = RemoteViews(context.packageName, layout)
            views.setTextViewText(R.id.widget_today_value, "123")
            views.setTextViewText(R.id.widget_remaining_value, "456")
            val widget = views.apply(context, host)
            host.addView(widget)
            val density = context.resources.displayMetrics.density
            val width = (320 * density).toInt()
            val height = ((if (layout == R.layout.widget_voice_large) 180 else 86) * density).toInt()
            host.measure(
                View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
            )
            host.layout(0, 0, width, height)
            val mic = widget.findViewById<View>(R.id.widget_voice_button)
            val today = widget.findViewById<TextView>(R.id.widget_today_value)
            val remaining = widget.findViewById<TextView>(R.id.widget_remaining_value)
            assertEquals("123", today.text.toString())
            assertEquals("456", remaining.text.toString())
            assertTrue(today.width > 0 && remaining.width > 0)
            assertTrue(mic.left > width / 2 && mic.right <= width && mic.width > 0)
            assertEquals(context.getString(R.string.voice_widget_record), mic.contentDescription)
            host.removeView(widget)
        }
    }
}
