package com.masroofi.masroofi_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class FileValidationTest {
    @get:Rule val temp = TemporaryFolder()

    @Test
    fun acceptsExistingFilesAndReturnsTheirCanonicalPath() {
        val root = temp.newFolder("voice_temp")
        val session = temp.newFolder("voice_temp", "session")
        val audio = session.resolve("recording.wav").apply { createNewFile() }
        assertEquals(audio.canonicalFile, root.resolve("session/./recording.wav").canonicalFileUnder(root))

        val staging = temp.newFolder("masroofi-saf")
        val backup = staging.resolve("data.backup").apply { createNewFile() }
        assertEquals(backup.canonicalFile, backup.canonicalFileUnder(staging))
    }

    @Test
    fun rejectsSiblingDirectoriesWithTheSamePrefixAndParentTraversal() {
        val root = temp.newFolder("voice_temp")
        val sibling = temp.newFolder("voice_temp_old")
        val audio = sibling.resolve("recording.wav").apply { createNewFile() }
        assertNull(audio.canonicalFileUnder(root))
        assertNull(root.resolve("../voice_temp_old/recording.wav").canonicalFileUnder(root))
    }

    @Test
    fun rejectsDirectoriesAndMissingFiles() {
        val root = temp.newFolder("masroofi-saf")
        assertNull(root.canonicalFileUnder(root))
        assertNull(temp.newFolder("masroofi-saf", "nested").canonicalFileUnder(root))
        assertNull(root.resolve("missing.backup").canonicalFileUnder(root))
    }
}
