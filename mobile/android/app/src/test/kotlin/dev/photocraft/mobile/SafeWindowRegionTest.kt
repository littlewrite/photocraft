package dev.photocraft.mobile

import org.junit.Assert.assertEquals
import org.junit.Test

class SafeWindowRegionTest {
    @Test fun ordinaryAndUnfoldedWindowsUseAllSpace() {
        assertEquals(WindowRegion(0, 0, 1200, 800), safeWindowRegion(1200, 800, emptyList()))
    }

    @Test fun verticalHingeAndBookFoldDoNotCutControls() {
        assertEquals(WindowRegion(0, 0, 590, 800),
            safeWindowRegion(1200, 800, listOf(WindowRegion(590, 0, 610, 800))))
        assertEquals(WindowRegion(0, 0, 600, 800),
            safeWindowRegion(1200, 800, listOf(WindowRegion(600, 0, 600, 800))))
    }

    @Test fun tabletopUsesTheLargerUnobstructedPane() {
        assertEquals(WindowRegion(0, 310, 1200, 800),
            safeWindowRegion(1200, 800, listOf(WindowRegion(0, 290, 1200, 310))))
    }

    @Test fun foldedWindowOutsideHostDoesNotShrinkEditor() {
        assertEquals(WindowRegion(0, 0, 500, 800),
            safeWindowRegion(500, 800, listOf(WindowRegion(600, 0, 620, 800))))
    }

    @Test fun multipleFoldsAndInsetCoordinatesStayInBounds() {
        assertEquals(WindowRegion(610, 0, 1200, 390), safeWindowRegion(1200, 800, listOf(
            WindowRegion(0, 390, 1200, 410), WindowRegion(590, -30, 610, 900),
            WindowRegion(-30, -30, 30, 900))))
    }
}
