package com.masroofi.masroofi_ai

import android.app.Application
import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class FcmStartupTest {
    @Test
    fun legacyAutoInitDoesNotSurviveApplicationStartup() {
        val context = RuntimeEnvironment.getApplication()
        val preferences = context.getSharedPreferences("com.google.firebase.messaging", Context.MODE_PRIVATE)
        preferences.edit().putBoolean("auto_init", true).commit()

        // Re-run the production pre-provider hook with a legacy installation.
        ReflectionHelpers.callInstanceMethod<Void>(
            MasroofiApplication(),
            "attachBaseContext",
            ReflectionHelpers.ClassParameter.from(Context::class.java, context),
        )

        checkNotNull(FirebaseApp.initializeApp(context))
        val messaging = FirebaseMessaging.getInstance()
        assertFalse(messaging.isAutoInitEnabled)
        // Clean-state revocation uses the real Android SDK and never requests a token.
        @Suppress("DEPRECATION")
        val deletion = messaging.deleteToken()
        assertTrue(deletion.isSuccessful)
        assertFalse(messaging.isAutoInitEnabled)
    }
}
