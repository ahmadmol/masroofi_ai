package com.masroofi.masroofi_ai

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

internal class DocumentsChannel(private val activity: FlutterFragmentActivity) {
    private sealed interface Operation {
        val result: MethodChannel.Result

        data class Save(
            val source: File,
            val suggestedName: String,
            override val result: MethodChannel.Result
        ) : Operation

        data class Open(override val result: MethodChannel.Result) : Operation
    }

    private class LimitExceeded : IOException()

    private var pending: Operation? = null
    private val picker = activity.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { response ->
        val operation = pending ?: return@registerForActivityResult
        val uri = response.data?.data
        if (response.resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            operation.result.success(null)
            return@registerForActivityResult
        }
        activity.lifecycleScope.launch {
            try {
                val value = withContext(Dispatchers.IO) {
                    if (uri.scheme != "content") throw IOException()
                    when (operation) {
                        is Operation.Save -> save(operation, uri)
                        is Operation.Open -> open(uri)
                    }
                }
                operation.result.success(value)
            } catch (failure: CancellationException) {
                throw failure
            } catch (_: LimitExceeded) {
                operation.result.error("DOCUMENT_TOO_LARGE", null, null)
            } catch (_: Exception) {
                operation.result.error("DOCUMENT_IO", null, null)
            } finally {
                pending = null
            }
        }
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "masroofi/documents").setMethodCallHandler { call, result ->
            if (pending != null) {
                result.error("DOCUMENT_BUSY", null, null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "createDocument" -> {
                        val name = call.argument<String>("suggestedName") ?: throw IOException()
                        val mime = call.argument<String>("mimeType") ?: throw IOException()
                        val source = File(call.argument<String>("sourcePath") ?: throw IOException())
                            .canonicalFile
                        if (!source.toPath().startsWith(stagingDirectory.canonicalFile.toPath()) ||
                            !source.isFile || name.isBlank() || name.contains('/') || name.contains('\\')) {
                            throw IOException()
                        }
                        if (source.length() > MAX_DOCUMENT_BYTES) throw LimitExceeded()
                        launch(Operation.Save(source, name, result), Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(mime)
                            .putExtra(Intent.EXTRA_TITLE, name))
                    }
                    "openDocument" -> {
                        val types = call.argument<List<String>>("mimeTypes").orEmpty()
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(types.singleOrNull() ?: "*/*")
                        if (types.size > 1) intent.putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
                        launch(Operation.Open(result), intent)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: LimitExceeded) {
                result.error("DOCUMENT_TOO_LARGE", null, null)
            } catch (_: Exception) {
                result.error("DOCUMENT_PICKER", null, null)
            }
        }
    }

    private fun launch(operation: Operation, intent: Intent) {
        pending = operation
        try {
            picker.launch(intent)
        } catch (error: Exception) {
            pending = null
            throw error
        }
    }

    private val stagingDirectory get() = File(activity.cacheDir, "masroofi-saf")

    private fun save(operation: Operation.Save, uri: Uri): String {
        val resolver = activity.contentResolver
        val output = resolver.openOutputStream(uri, "wt") ?: throw IOException()
        output.use { sink ->
            operation.source.inputStream().use { copyBounded(it, sink) }
        }
        return displayName(uri) ?: operation.suggestedName
    }

    private fun open(uri: Uri): Map<String, String> {
        val name = displayName(uri) ?: "ملف مختار"
        val folder = stagingDirectory
        if (!folder.isDirectory && !folder.mkdirs()) throw IOException()
        val staged = File.createTempFile("import-", ".backup", folder)
        try {
            val source = activity.contentResolver.openInputStream(uri) ?: throw IOException()
            source.use { input -> staged.outputStream().use { copyBounded(input, it) } }
            return mapOf("path" to staged.path, "displayName" to name)
        } catch (error: Exception) {
            staged.delete()
            throw error
        }
    }

    private fun displayName(uri: Uri): String? = runCatching {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
    }.getOrNull()

    private fun copyBounded(source: InputStream, destination: OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var size = 0L
        while (true) {
            val read = source.read(buffer)
            if (read == -1) return
            size += read
            if (size > MAX_DOCUMENT_BYTES) throw LimitExceeded()
            destination.write(buffer, 0, read)
        }
    }

    private companion object {
        const val MAX_DOCUMENT_BYTES = 200L * 1024 * 1024
    }
}
