package com.masroofi.masroofi_ai

import java.io.File

/** Resolve links before checking whole path components, including on Android 7. */
internal fun File.canonicalFileUnder(directory: File): File? {
    val root = directory.canonicalFile
    val file = canonicalFile
    return file.takeIf { it != root && it.startsWith(root) && it.isFile }
}
