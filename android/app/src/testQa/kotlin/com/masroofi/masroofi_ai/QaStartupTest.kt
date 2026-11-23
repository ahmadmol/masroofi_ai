package com.masroofi.masroofi_ai

import android.content.ComponentName
import android.content.pm.PackageManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class QaStartupTest {
    @Test
    fun qaHasAnIndependentPackageWithoutFirebaseStartup() {
        val application = RuntimeEnvironment.getApplication()
        val packageName = application.packageName
        assertEquals("com.masroofi.masroofi_ai.qa", packageName)
        assertEquals(0, application.resources.getIdentifier("google_app_id", "string", packageName))
        assertThrows(PackageManager.NameNotFoundException::class.java) {
            application.packageManager.getProviderInfo(
                ComponentName(packageName, "com.google.firebase.provider.FirebaseInitProvider"),
                0
            )
        }
    }
}
