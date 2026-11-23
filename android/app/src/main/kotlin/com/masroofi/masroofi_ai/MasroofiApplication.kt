package com.masroofi.masroofi_ai

import android.app.Application
import android.content.Context

class MasroofiApplication : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        // FirebaseInitProvider runs before Application.onCreate. Firebase
        // Messaging 26.0.x reads this legacy override before manifest metadata.
        // Clear it before the provider can schedule any registration.
        val preferences = base.getSharedPreferences("com.google.firebase.messaging", MODE_PRIVATE)
        if (preferences.contains("auto_init")) {
            preferences.edit().remove("auto_init").apply()
        }
    }
}
