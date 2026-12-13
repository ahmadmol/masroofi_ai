package com.masroofi.masroofi_ai

import android.content.Context
import androidx.annotation.Keep
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

@Keep
class CloudBackupWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.Main) {
        if (!CloudBridge.configured) return@withContext Result.success()
        val completed = CompletableDeferred<Boolean>()
        var engine: FlutterEngine? = null
        var bridge: CloudBridge? = null
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
            val background = FlutterEngine(applicationContext)
            engine = background
            bridge = CloudBridge(applicationContext, background.dartExecutor.binaryMessenger) {
                completed.complete(it)
            }
            background.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "cloudBackupTask"),
            )
            val success = withTimeoutOrNull(480_000L) { completed.await() } == true
            if (success || runAttemptCount >= 4) Result.success() else Result.retry()
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            if (runAttemptCount >= 4) Result.success() else Result.retry()
        } finally {
            bridge?.close()
            engine?.destroy()
        }
    }
}
