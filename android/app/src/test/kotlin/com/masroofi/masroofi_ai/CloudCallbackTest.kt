package com.masroofi.masroofi_ai

import android.app.Application
import android.content.Intent
import android.net.Uri
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class CloudCallbackTest {
    private val base = "com.masroofi.backup://auth.masroofi.app/callback"
    private val code = "92a26672-155a-4926-936d-570ea54a562f"
    private fun parse(link: String) = CloudBridge.callbackCode(Intent(Intent.ACTION_VIEW, Uri.parse(link)))

    @Test fun exactCallbackAcceptsOneCode() {
        assertEquals(code, parse("$base?code=$code"))
        assertNull(parse("$base?code=$code&code=$code"))
        assertNull(parse("$base?code=short"))
        assertNull(parse("$base?code=$code#access_token=unsupported"))
    }

    @Test fun unrelatedIntentsAreIgnored() {
        assertNull(parse("$base/other?code=$code"))
        assertNull(parse("com.masroofi.backup://different.test/callback?code=$code"))
        assertNull(CloudBridge.callbackCode(Intent(Intent.ACTION_MAIN, Uri.parse("$base?code=$code"))))
    }

    @Test fun qaCannotUseProductionCredentials() {
        if (BuildConfig.FLAVOR == "qa") {
            assertFalse(CloudBridge.configured)
            assertEquals("", BuildConfig.CLOUD_KEY)
            assertEquals("", BuildConfig.CLOUD_URL)
        }
    }
}
