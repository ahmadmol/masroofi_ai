package com.masroofi.masroofi_ai

import android.app.AlertDialog
import android.hardware.fingerprint.FingerprintManager
import android.os.CancellationSignal
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

// FingerprintManager restricts this check to fingerprints on devices
// that also provide face authentication.
@Suppress("DEPRECATION")
internal class FingerprintChannel(private val activity: MainActivity) {
    private var dialog: AlertDialog? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "masroofi/fingerprint").setMethodCallHandler { call, result ->
            if (call.method == "authenticate") authenticate(result) else result.notImplemented()
        }
    }

    private fun authenticate(result: MethodChannel.Result) {
        if (dialog != null) {
            result.success("cancelled")
            return
        }
        val sensor = activity.getSystemService(FingerprintManager::class.java)
        if (sensor == null || !sensor.isHardwareDetected || !sensor.hasEnrolledFingerprints()) {
            result.success("unavailable")
            return
        }

        val signal = CancellationSignal()
        var outcome = "cancelled"
        val prompt = AlertDialog.Builder(activity, android.R.style.Theme_DeviceDefault_Dialog_Alert)
            .setTitle("عرض الأرقام")
            .setMessage("المس مستشعر بصمة الإصبع.")
            .setNegativeButton("إلغاء", null)
            .create()
        prompt.setOnDismissListener {
            dialog = null
            signal.cancel()
            result.success(outcome)
        }
        dialog = prompt
        prompt.show()
        try {
            sensor.authenticate(null, signal, 0, object : FingerprintManager.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authentication: FingerprintManager.AuthenticationResult) {
                    if (dialog !== prompt) return
                    outcome = "verified"
                    prompt.dismiss()
                }

                override fun onAuthenticationFailed() {
                    if (dialog === prompt) prompt.setMessage("البصمة غير مطابقة. حاول مرة أخرى.")
                }

                override fun onAuthenticationError(code: Int, message: CharSequence) {
                    if (dialog !== prompt) return
                    outcome = "failed"
                    prompt.dismiss()
                }
            }, null)
        } catch (_: RuntimeException) {
            outcome = "failed"
            prompt.dismiss()
        }
    }

    fun cancel() {
        dialog?.dismiss()
    }
}
