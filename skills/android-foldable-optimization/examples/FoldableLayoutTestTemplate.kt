package com.example.core.foldable

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Copy into `app/src/test/...` for pure JVM breakpoint tests, and pair with
 * `WindowLayoutInfoPublisherRule` + `FoldingFeature` inside `androidTest/`
 * for instrumented Compose UI posture tests.
 */
class FoldableLayoutTestTemplate {

    data class TestViewport(
        val name: String,
        val widthDp: Float,
        val heightDp: Float,
        val horizontalInsetDp: Float = 0f,
    )

    private val canonicalViewports = listOf(
        TestViewport("Flip cover", 340f, 420f),
        TestViewport("Slab phone", 412f, 915f),
        TestViewport("Compact Android landscape", 640f, 360f),
        TestViewport("Fold book portrait", 740f, 840f),
        TestViewport("Surface Duo flat hinge", 700f, 840f),
        TestViewport("Tablet portrait", 800f, 1280f),
        TestViewport("Fold inner landscape", 960f, 700f),
        TestViewport("Tablet / DeX landscape", 1280f, 800f),
    )

    @Test
    fun portraitTabletsStaySingleColumn() {
        assertFalse(FoldableBreakpoints.isTwoColumnOf(800f, 1280f))
        assertFalse(FoldableBreakpoints.isTwoColumnOf(740f, 840f))
        assertTrue(FoldableBreakpoints.isTwoColumnOf(960f, 700f))
        assertTrue(FoldableBreakpoints.isTwoColumnOf(1280f, 800f))
        assertFalse(FoldableBreakpoints.isTwoColumnOf(760f, 600f, horizontalInsetDp = 80f))
    }

    @Test
    fun sideInsetsCountAgainstTwoColumns() {
        val state = FoldableState(windowWidthDp = 830f, windowHeightDp = 390f)
        assertTrue(state.isTwoColumn)
        assertFalse(state.copy(leftInsetDp = 59f, rightInsetDp = 59f).isTwoColumn)
    }

    @Test
    fun navigationRailActivatesOnLandscapeAboveMinWidth() {
        assertFalse(FoldableBreakpoints.usesNavigationRailOf(412f, 915f))
        assertFalse(FoldableBreakpoints.usesNavigationRailOf(800f, 1280f))
        assertTrue(FoldableBreakpoints.usesNavigationRailOf(640f, 360f))
        assertTrue(FoldableBreakpoints.usesNavigationRailOf(1280f, 800f))
    }

    @Test
    fun paneConfinementPicksLargerUsableSideAndSkipsNarrowPanes() {
        val rightLarger = FoldableBreakpoints.resolvePaneConfinement(
            windowWidthDp = 700f,
            windowHeightDp = 840f,
            hingeBounds = listOf(PaneBoundsDp(340f, 0f, 360f, 840f)),
        )
        assertNotNull(rightLarger)
        assertEquals(360f, rightLarger!!.leftInsetDp, 0.01f)
        assertEquals(340f, rightLarger.paneWidthDp, 0.01f)

        val tooNarrow = FoldableBreakpoints.resolvePaneConfinement(
            windowWidthDp = 520f,
            windowHeightDp = 800f,
            rightPaddingDp = 85f,
            hingeBounds = listOf(PaneBoundsDp(220f, 0f, 240f, 800f)),
        )
        assertNull(tooNarrow)
    }

    @Test
    fun orientationPolicyAllowsUpsideDownOnlyOnLargeDisplays() {
        assertFalse(FoldableBreakpoints.supportsUpsideDownRotationOf(412f, 915f))
        assertTrue(FoldableBreakpoints.supportsUpsideDownRotationOf(740f, 840f))
        assertTrue(FoldableBreakpoints.supportsUpsideDownRotationOf(1280f, 800f))
    }

    @Test
    fun quantizedCacheExtentBucketsCleanly() {
        assertEquals(256, FoldableMotion.quantizedCacheExtent(100f, 2f, step = 64))
        assertEquals(256, FoldableMotion.quantizedCacheExtent(100f, 2f, step = 128))
        assertNull(FoldableMotion.quantizedCacheExtent(0f, 2f))
    }

    @Test
    fun canonicalViewportsHaveValidReferenceWidth() {
        for (vp in canonicalViewports) {
            val ref = FoldableBreakpoints.referenceMobileWidthOf(vp.widthDp, vp.heightDp)
            assertTrue("${vp.name}: $ref out of range", ref in 300f..420f)
        }
    }
}
