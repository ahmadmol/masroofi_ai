package com.masroofi.masroofi_ai

import android.content.Context
import android.content.Intent
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import androidx.core.net.toUri
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

// UI and periodic workers run in distinct Flutter engines in the same process.
// Only one engine may rotate a refresh token, restore, or upload at a time.
internal class CloudBridge(
    context: Context,
    messenger: BinaryMessenger,
    private val finish: ((Boolean) -> Unit)? = null,
) {
    private val app = context.applicationContext
    private val channel = MethodChannel(
        messenger, "masroofi/cloud", StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )
    private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                val value: Any? = when (call.method) {
                    "available" -> configured
                    "config" -> if (configured) listOf(BuildConfig.CLOUD_URL, BuildConfig.CLOUD_KEY) else null
                    "pending" -> callback.get() != null
                    "callback" -> callback.getAndSet(null)
                    "acquire" -> synchronized(this) {
                        if (closed || !configured || !owner.compareAndSet(null, this)) null
                        else listOf(BuildConfig.CLOUD_URL, BuildConfig.CLOUD_KEY)
                    }
                    "release" -> owner.compareAndSet(this, null)
                    "finish" -> finish?.invoke(call.arguments == true).let { null }
                    else -> {
                        check(owner.get() === this)
                        when (call.method) {
                            "read" -> Vault(app).read()
                            "write" -> Vault(app).write(call.arguments as String).let { null }
                            "schedule" -> schedule(call.arguments as Boolean?).let { null }
                            "google" -> {
                                val uri = (call.arguments as String).toUri()
                                check(uri.scheme == "https" && uri.authority == BuildConfig.CLOUD_URL.toUri().authority &&
                                    uri.path == "/auth/v1/authorize")
                                app.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                                null
                            }
                            else -> error("Unknown operation")
                        }
                    }
                }
                result.success(value)
            } catch (_: Exception) {
                result.error("cloud", "Cloud operation unavailable", null)
            }
        }
    }

    private fun schedule(unmetered: Boolean?) {
        val work = WorkManager.getInstance(app)
        val operation = if (unmetered == null) {
            work.cancelUniqueWork(WORK)
        } else {
            val network = if (unmetered) NetworkType.UNMETERED else NetworkType.CONNECTED
            val request = PeriodicWorkRequestBuilder<CloudBackupWorker>(24, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(network).build())
                .build()
            work.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.UPDATE, request)
        }
        operation.result.get(20, TimeUnit.SECONDS)
    }

    @Synchronized
    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        owner.compareAndSet(this, null)
    }

    companion object {
        private const val WORK = "masroofi.daily.backup"
        private val owner = AtomicReference<CloudBridge?>()
        private val callback = AtomicReference<String?>()
        val configured get() = BuildConfig.CLOUD_URL.isNotEmpty() && BuildConfig.CLOUD_KEY.isNotEmpty()

        fun receive(intent: Intent) {
            if (configured) callbackCode(intent)?.let(callback::set)
        }

        internal fun callbackCode(intent: Intent): String? {
            if (intent.action != Intent.ACTION_VIEW) return null
            val uri = intent.data ?: return null
            if (uri.scheme != "com.masroofi.backup" || uri.authority != "auth.masroofi.app" ||
                uri.path != "/callback" || !uri.fragment.isNullOrEmpty()) return null
            val code = uri.getQueryParameters("code").singleOrNull() ?: return null
            return code.takeIf { it.matches(Regex("[a-zA-Z0-9_-]{20,512}")) }
        }
    }
}

private class Vault(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "cloud-session.v1"))
    private val alias = "masroofi.backup.v1"
    private val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun newKey(): SecretKey {
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    fun read(): String {
        val bytes = try { file.readFully() } catch (_: FileNotFoundException) { return "{}" }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, store.getKey(alias, null), GCMParameterSpec(128, bytes, 0, 12))
        cipher.updateAAD(BuildConfig.CLOUD_URL.toByteArray())
        return String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
    }

    fun write(data: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, store.getKey(alias, null) ?: newKey())
        cipher.updateAAD(BuildConfig.CLOUD_URL.toByteArray())
        check(cipher.iv.size == 12)
        val bytes = cipher.iv + cipher.doFinal(data.toByteArray())
        val out = file.startWrite()
        try {
            out.write(bytes)
            file.finishWrite(out)
        } catch (e: Exception) {
            file.failWrite(out)
            throw e
        }
        check(read() == data)
    }
}
