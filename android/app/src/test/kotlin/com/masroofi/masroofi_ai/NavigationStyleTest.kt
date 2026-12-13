package com.masroofi.masroofi_ai

import org.junit.Assert.assertEquals
import org.junit.Test

class NavigationStyleTest {
    @Test
    fun readsTheCurrentThemeDirectionAndSelectedBranch() {
        val style = NavigationStyle.from(
            mapOf(
                "selected" to 3,
                "dark" to true,
                "rtl" to false,
                "reducedMotion" to true,
                "canType" to true,
            ),
        )
        assertEquals(
            NavigationStyle(selected = 3, dark = true, rtl = false, reducedMotion = true, canType = true),
            style,
        )
    }

    @Test
    fun invalidArgumentsPreserveTheLastKnownValues() {
        val previous = NavigationStyle(selected = 2, dark = true, canType = true)
        assertEquals(previous, NavigationStyle.from(null, previous))
        assertEquals(
            previous.copy(rtl = false),
            NavigationStyle.from(mapOf("selected" to 4, "dark" to "false", "rtl" to false), previous),
        )
    }
}
