package com.masroofi.masroofi_ai

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.media.MediaPlayer
import android.provider.Settings
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private var cloud: CloudBridge? = null
    private var diagnosticPlayer: MediaPlayer? = null
    private val documents = DocumentsChannel(this)
    private val homeEntry = HomeEntryChannel(this)
    private val fingerprint = FingerprintChannel(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        // قبل super.onCreate حتى يكون الإجراء المعلّق جاهزًا عند تهيئة المحرّك.
        if (savedInstanceState == null) CloudBridge.receive(intent)
        homeEntry.onCreate(savedInstanceState, intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        CloudBridge.receive(intent)
        super.onNewIntent(intent)
        setIntent(intent)
        homeEntry.onNewIntent(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        homeEntry.onSaveInstanceState(outState)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        cloud?.close()
        cloud = null
        homeEntry.unregister()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        cloud = CloudBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        documents.register(flutterEngine.dartExecutor.binaryMessenger)
        homeEntry.register(flutterEngine.dartExecutor.binaryMessenger)
        fingerprint.register(flutterEngine.dartExecutor.binaryMessenger)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            ComposeNavigationFactory.viewType,
            ComposeNavigationFactory(flutterEngine.dartExecutor.binaryMessenger),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "masroofi/app_info")
            .setMethodCallHandler { call, result ->
                if (call.method == "installedVersion") {
                    result.success(installedVersion())
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "masroofi/fcm_clipboard")
            .setMethodCallHandler { call, result ->
                if (call.method != "copyToken") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val token = call.arguments as? String
                if (token.isNullOrEmpty()) {
                    result.error("EMPTY_TOKEN", null, null)
                    return@setMethodCallHandler
                }
                val clip = ClipData.newPlainText("FCM", token)
                clip.description.extras = PersistableBundle().apply {
                    putBoolean("android.content.extra.IS_SENSITIVE", true)
                }
                getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "masroofi/audio_diagnostics")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playOriginal" -> {
                        try {
                            val requested = File(call.argument<String>("path") ?: "")
                                .canonicalFileUnder(File(filesDir, "voice_temp"))
                            if (requested == null || requested.name != "recording.wav") {
                                result.error("INVALID_AUDIO_PATH", "ملف التسجيل غير صالح", null)
                            } else {
                                stopPlayback()
                                diagnosticPlayer = MediaPlayer().apply {
                                    setDataSource(requested.path)
                                    setOnCompletionListener { stopPlayback() }
                                    prepare()
                                    start()
                                }
                                result.success(null)
                            }
                        } catch (_: Exception) {
                            stopPlayback()
                            result.error("PLAYBACK_FAILED", "تعذر تشغيل التسجيل الأصلي", null)
                        }
                    }
                    "stopPlayback" -> { stopPlayback(); result.success(null) }
                    "environment" -> result.success(
                        installedVersion() + ("airplaneMode" to
                            (Settings.Global.getInt(contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0) == 1))
                    )
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun installedVersion(): Map<String, Any?> {
        val info = packageManager.getPackageInfo(packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            info.versionCode.toLong()
        }
        return mapOf(
            "applicationId" to packageName,
            "versionName" to info.versionName,
            "versionCode" to code,
            "lastUpdateTime" to info.lastUpdateTime
        )
    }
    private fun stopPlayback() {
        diagnosticPlayer?.release()
        diagnosticPlayer = null
    }
    override fun onPause() {
        fingerprint.cancel()
        stopPlayback()
        super.onPause()
    }
    override fun onDestroy() { stopPlayback(); super.onDestroy() }
}
