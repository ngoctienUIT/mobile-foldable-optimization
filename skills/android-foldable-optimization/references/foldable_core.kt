package com.example.core.foldable

import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.pm.ActivityInfo
import android.graphics.Rect
import android.provider.Settings
import android.view.View
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.window.layout.WindowLayoutInfo
import androidx.window.layout.WindowMetricsCalculator
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

enum class WindowWidthClass { COMPACT, MEDIUM, EXPANDED }

enum class WindowHeightClass { COMPACT, MEDIUM, EXPANDED }

enum class DeviceFoldPosture { FLAT, BOOK_HALF_OPENED, TABLETOP_HALF_OPENED }

enum class NavigationRailEdge { LEFT, RIGHT }

@Immutable
data class PaneBoundsDp(
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
) {
    val width: Float get() = max(0f, right - left)
    val height: Float get() = max(0f, bottom - top)
    val isEmpty: Boolean get() = width <= 0f && height <= 0f
}

@Immutable
data class PaneConfinement(
    val leftInsetDp: Float,
    val rightInsetDp: Float,
    val paneWidthDp: Float,
    val useRightPane: Boolean,
    val consumedFeatureIndex: Int?,
)

object FoldableBreakpoints {
    const val COMPACT_WIDTH_MAX = 600f
    const val MEDIUM_WIDTH_MAX = 840f
    const val LARGE_WIDTH_MIN = 1200f
    const val COMPACT_HEIGHT_MAX = 500f
    const val MAX_SLAB_LANDSCAPE_HEIGHT = 450f
    const val EXPANDED_HEIGHT_MIN = 780f
    const val MIN_RAIL_LANDSCAPE_WIDTH = 480f

    const val PHONE_REFERENCE_WIDTH = 393f
    const val MIN_REFERENCE_WIDTH = 300f
    const val MAX_REFERENCE_WIDTH = 420f

    const val MAX_CONTENT_WIDTH = 720f
    const val MAX_READING_WIDTH = 560f
    const val MAX_LIST_WIDTH = 640f
    const val MAX_DIALOG_WIDTH = 440f
    const val MAX_BOTTOM_SHEET_WIDTH = 480f
    const val MAX_PANE_WIDTH = 440f
    const val PANE_GAP = 24f
    const val TWO_COLUMN_MIN_WIDTH = 720f
    const val TWO_PANE_MIN_WIDTH = COMPACT_WIDTH_MAX
    const val NAVIGATION_RAIL_WIDTH = 72f
    const val MIN_PANE_WIDTH = 240f

    fun widthClassOf(widthDp: Float): WindowWidthClass = when {
        widthDp < COMPACT_WIDTH_MAX -> WindowWidthClass.COMPACT
        widthDp < MEDIUM_WIDTH_MAX -> WindowWidthClass.MEDIUM
        else -> WindowWidthClass.EXPANDED
    }

    fun heightClassOf(heightDp: Float): WindowHeightClass = when {
        heightDp < COMPACT_HEIGHT_MAX -> WindowHeightClass.COMPACT
        heightDp < EXPANDED_HEIGHT_MIN -> WindowHeightClass.MEDIUM
        else -> WindowHeightClass.EXPANDED
    }

    fun referenceMobileWidthOf(widthDp: Float, heightDp: Float): Float =
        min(widthDp, heightDp * 0.62f).coerceIn(MIN_REFERENCE_WIDTH, MAX_REFERENCE_WIDTH)

    fun scaleOf(widthDp: Float, heightDp: Float): Float =
        referenceMobileWidthOf(widthDp, heightDp) / PHONE_REFERENCE_WIDTH

    fun centeredInsetOf(widthDp: Float, capDp: Float, minInsetDp: Float = 16f): Float =
        max(minInsetDp, (widthDp - capDp) / 2f)

    fun isTwoPaneOf(widthDp: Float): Boolean = widthDp >= TWO_PANE_MIN_WIDTH

    fun isSidePaneOf(widthDp: Float, heightDp: Float): Boolean =
        widthDp >= MEDIUM_WIDTH_MAX || (widthDp >= TWO_PANE_MIN_WIDTH && widthDp > heightDp)

    /** Portrait tablets and unfolded foldables stay single-column by default. */
    fun isTwoColumnOf(widthDp: Float, heightDp: Float, horizontalInsetDp: Float = 0f): Boolean {
        val usable = max(0f, widthDp - horizontalInsetDp)
        return widthDp > heightDp && usable >= TWO_COLUMN_MIN_WIDTH
    }

    fun supportsUpsideDownRotationOf(widthDp: Float, heightDp: Float): Boolean =
        min(widthDp, heightDp) >= COMPACT_WIDTH_MAX

    fun usesNavigationRailOf(widthDp: Float, heightDp: Float): Boolean =
        widthDp > heightDp &&
            (widthDp >= COMPACT_WIDTH_MAX ||
                (heightClassOf(heightDp) == WindowHeightClass.COMPACT &&
                    widthDp >= MIN_RAIL_LANDSCAPE_WIDTH))

    fun isSeparatingFeature(feature: FoldingFeature): Boolean =
        feature.isSeparating ||
            feature.state == FoldingFeature.State.HALF_OPENED ||
            (feature.occlusionType == FoldingFeature.OcclusionType.FULL &&
                !feature.bounds.isEmpty)

    fun verticalFoldingFeatureOf(
        features: List<FoldingFeature>,
        windowWidthPx: Int,
        windowHeightPx: Int,
    ): FoldingFeature? = splitFeatureOf(features, windowWidthPx, windowHeightPx, vertical = true)

    fun horizontalFoldingFeatureOf(
        features: List<FoldingFeature>,
        windowWidthPx: Int,
        windowHeightPx: Int,
    ): FoldingFeature? = splitFeatureOf(features, windowWidthPx, windowHeightPx, vertical = false)

    private fun splitFeatureOf(
        features: List<FoldingFeature>,
        windowWidthPx: Int,
        windowHeightPx: Int,
        vertical: Boolean,
    ): FoldingFeature? {
        for (feature in features) {
            if (!isSeparatingFeature(feature)) continue
            val isVertical = feature.orientation == FoldingFeature.Orientation.VERTICAL
            if (isVertical != vertical) continue
            val span = if (vertical) feature.bounds.height() else feature.bounds.width()
            val axis = if (vertical) windowHeightPx else windowWidthPx
            if (axis <= 0 || span < axis * 0.5f) continue
            return feature
        }
        return null
    }

    fun postureOf(
        features: List<FoldingFeature>,
        windowWidthPx: Int,
        windowHeightPx: Int,
    ): DeviceFoldPosture {
        val vertical = verticalFoldingFeatureOf(features, windowWidthPx, windowHeightPx)
        if (vertical != null && vertical.state == FoldingFeature.State.HALF_OPENED) {
            return DeviceFoldPosture.BOOK_HALF_OPENED
        }
        val horizontal = horizontalFoldingFeatureOf(features, windowWidthPx, windowHeightPx)
        if (horizontal != null && horizontal.state == FoldingFeature.State.HALF_OPENED) {
            return DeviceFoldPosture.TABLETOP_HALF_OPENED
        }
        return DeviceFoldPosture.FLAT
    }

    /**
     * Pure pane confinement calculation in dp. Skips confining when neither
     * usable side meets [MIN_PANE_WIDTH].
     */
    fun resolvePaneConfinement(
        windowWidthDp: Float,
        windowHeightDp: Float,
        leftPaddingDp: Float = 0f,
        rightPaddingDp: Float = 0f,
        hingeBounds: List<PaneBoundsDp>,
    ): PaneConfinement? {
        for ((index, hinge) in hingeBounds.withIndex()) {
            if (hinge.width >= hinge.height) continue
            if (windowHeightDp <= 0f || hinge.height < windowHeightDp * 0.5f) continue
            val rightWidth = max(0f, windowWidthDp - hinge.right)
            val leftWidth = max(0f, hinge.left)
            val rightUsable = max(0f, rightWidth - rightPaddingDp)
            val leftUsable = max(0f, leftWidth - leftPaddingDp)
            val useRight = rightUsable >= leftUsable
            val paneWidth = if (useRight) rightWidth else leftWidth
            val usablePaneWidth = if (useRight) rightUsable else leftUsable
            if (usablePaneWidth < MIN_PANE_WIDTH) continue
            return PaneConfinement(
                leftInsetDp = if (useRight) hinge.right else 0f,
                rightInsetDp = if (useRight) 0f else max(0f, windowWidthDp - hinge.left),
                paneWidthDp = paneWidth,
                useRightPane = useRight,
                consumedFeatureIndex = index,
            )
        }
        return null
    }
}

object FoldableOrientationPolicy {
    private var appliedFullUser: Boolean? = null

    /**
     * Uses maximum window metrics (physical display), never current multi-window
     * bounds, so Split Screen and Desktop Windowing never lock rotation.
     */
    fun applyForActivity(activity: Activity) {
        val metrics = WindowMetricsCalculator.getOrCreate().computeMaximumWindowMetrics(activity)
        val density = activity.resources.displayMetrics.density.takeIf { it > 0f } ?: 1f
        val widthDp = metrics.bounds.width() / density
        val heightDp = metrics.bounds.height() / density
        val allowFullUser = FoldableBreakpoints.supportsUpsideDownRotationOf(widthDp, heightDp)
        if (appliedFullUser == allowFullUser) return
        appliedFullUser = allowFullUser
        activity.requestedOrientation = if (allowFullUser) {
            ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        } else {
            ActivityInfo.SCREEN_ORIENTATION_USER
        }
    }

    fun resetForTesting() {
        appliedFullUser = null
    }
}

object FoldableMotion {
    const val LAYOUT_DURATION_MS = 280
    const val CHROME_DURATION_MS = 240
    const val CONTENT_SWITCH_DURATION_MS = 220

    fun reduceMotionEnabled(context: Context): Boolean {
        val scale = try {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            )
        } catch (_: Throwable) {
            1f
        }
        return !ValueAnimator.areAnimatorsEnabled() || scale == 0f
    }

    fun durationMs(context: Context, normalMs: Int = LAYOUT_DURATION_MS): Int =
        if (reduceMotionEnabled(context)) 0 else normalMs

    /** Quantizes image decode dimensions to prevent cache thrashing during resize. */
    fun quantizedCacheExtent(
        logicalDp: Float,
        density: Float,
        step: Int = 128,
        maxExtent: Int? = null,
    ): Int? {
        if (!logicalDp.isFinite() || logicalDp <= 0f || !density.isFinite() || density <= 0f) {
            return null
        }
        val safeStep = max(1, step)
        val raw = ceil(logicalDp * density).toInt()
        val bucket = ((raw + safeStep - 1) / safeStep) * safeStep
        val clamped = if (maxExtent != null) min(bucket, maxExtent) else bucket
        return max(1, clamped)
    }
}

@Immutable
data class FoldableState(
    val windowWidthDp: Float = 412f,
    val windowHeightDp: Float = 915f,
    val foldingFeatures: List<FoldingFeature> = emptyList(),
    val separatingVerticalBoundsDp: PaneBoundsDp? = null,
    val separatingHorizontalBoundsDp: PaneBoundsDp? = null,
    val posture: DeviceFoldPosture = DeviceFoldPosture.FLAT,
    val leftInsetDp: Float = 0f,
    val rightInsetDp: Float = 0f,
) {
    val widthClass: WindowWidthClass get() = FoldableBreakpoints.widthClassOf(windowWidthDp)
    val heightClass: WindowHeightClass get() = FoldableBreakpoints.heightClassOf(windowHeightDp)
    val isTwoColumn: Boolean
        get() = FoldableBreakpoints.isTwoColumnOf(
            windowWidthDp,
            windowHeightDp,
            leftInsetDp + rightInsetDp,
        )
    val isSidePane: Boolean get() = FoldableBreakpoints.isSidePaneOf(windowWidthDp, windowHeightDp)
    val isLargeScreen: Boolean get() = windowWidthDp >= FoldableBreakpoints.LARGE_WIDTH_MIN
    val prefersNavigationRail: Boolean
        get() = FoldableBreakpoints.usesNavigationRailOf(windowWidthDp, windowHeightDp)
}

val LocalFoldableState = compositionLocalOf { FoldableState() }

@Composable
fun ProvideFoldableState(
    activity: Activity,
    content: @Composable () -> Unit,
) {
    val config = LocalConfiguration.current
    val localDensity = LocalDensity.current
    val density = localDensity.density.takeIf { it > 0f } ?: 1f
    // No IME here: it would rebuild the whole tree on every keyboard frame.
    val sideInsets = WindowInsets.systemBars.union(WindowInsets.displayCutout)
    val leftInsetPx = sideInsets.getLeft(localDensity, LayoutDirection.Ltr)
    val rightInsetPx = sideInsets.getRight(localDensity, LayoutDirection.Ltr)
    val layoutInfo by remember(activity) {
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity)
    }.collectAsStateWithLifecycle(initialValue = WindowLayoutInfo(emptyList()))

    val metrics = remember(activity, config.screenWidthDp, config.screenHeightDp) {
        WindowMetricsCalculator.getOrCreate().computeCurrentWindowMetrics(activity).bounds
    }
    val features = remember(layoutInfo) {
        layoutInfo.displayFeatures.filterIsInstance<FoldingFeature>()
    }
    val state = remember(metrics, features, density, leftInsetPx, rightInsetPx) {
        val wPx = metrics.width()
        val hPx = metrics.height()
        val v = FoldableBreakpoints.verticalFoldingFeatureOf(features, wPx, hPx)
        val h = FoldableBreakpoints.horizontalFoldingFeatureOf(features, wPx, hPx)
        FoldableState(
            windowWidthDp = wPx / density,
            windowHeightDp = hPx / density,
            foldingFeatures = features,
            separatingVerticalBoundsDp = v?.bounds?.toBoundsDp(density),
            separatingHorizontalBoundsDp = h?.bounds?.toBoundsDp(density),
            posture = FoldableBreakpoints.postureOf(features, wPx, hPx),
            leftInsetDp = leftInsetPx / density,
            rightInsetDp = rightInsetPx / density,
        )
    }

    CompositionLocalProvider(LocalFoldableState provides state, content = content)
}

private fun Rect.toBoundsDp(density: Float): PaneBoundsDp = PaneBoundsDp(
    left = left / density,
    top = top / density,
    right = right / density,
    bottom = bottom / density,
)

/** Must fill the window: hinge bounds are window coordinates. */
@Composable
fun FoldPaneConfiner(
    modifier: Modifier = Modifier,
    leftPaddingDp: Float = LocalFoldableState.current.leftInsetDp,
    rightPaddingDp: Float = LocalFoldableState.current.rightInsetDp,
    content: @Composable () -> Unit,
) {
    val state = LocalFoldableState.current
    val context = LocalContext.current
    val hingeBounds = remember(state.separatingVerticalBoundsDp) {
        listOfNotNull(state.separatingVerticalBoundsDp)
    }
    val confinement = remember(
        state.windowWidthDp,
        state.windowHeightDp,
        leftPaddingDp,
        rightPaddingDp,
        hingeBounds,
    ) {
        FoldableBreakpoints.resolvePaneConfinement(
            windowWidthDp = state.windowWidthDp,
            windowHeightDp = state.windowHeightDp,
            leftPaddingDp = leftPaddingDp,
            rightPaddingDp = rightPaddingDp,
            hingeBounds = hingeBounds,
        )
    }
    val duration = FoldableMotion.durationMs(context)
    val leftPad by animateDpAsState(
        targetValue = (confinement?.leftInsetDp ?: 0f).dp,
        animationSpec = tween(durationMillis = duration),
        label = "foldPaneLeft",
    )
    val rightPad by animateDpAsState(
        targetValue = (confinement?.rightInsetDp ?: 0f).dp,
        animationSpec = tween(durationMillis = duration),
        label = "foldPaneRight",
    )
    val scopedState = if (confinement != null) {
        state.copy(
            windowWidthDp = confinement.paneWidthDp,
            separatingVerticalBoundsDp = null,
            leftInsetDp = if (confinement.useRightPane) 0f else state.leftInsetDp,
            rightInsetDp = if (confinement.useRightPane) state.rightInsetDp else 0f,
        )
    } else {
        state
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            // Absolute, not start/end: the hinge does not move in RTL.
            .absolutePadding(left = leftPad, right = rightPad),
    ) {
        CompositionLocalProvider(LocalFoldableState provides scopedState, content = content)
    }
}

@Composable
fun ResponsiveContentBody(
    modifier: Modifier = Modifier,
    maxWidth: Dp = FoldableBreakpoints.MAX_READING_WIDTH.dp,
    content: @Composable (availableHeight: Dp) -> Unit,
) {
    // Measured outside the scroll, inside which maxHeight is always infinite.
    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        val availableHeight = maxHeight
        Box(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState()),
            contentAlignment = Alignment.TopCenter,
        ) {
            Box(modifier = Modifier.widthIn(max = maxWidth)) {
                content(availableHeight)
            }
        }
    }
}

/** Helper for XML / Views-based Activities and Fragments. */
object FoldableViewHelper {
    fun collectFoldingFeatures(
        activity: Activity,
        lifecycleOwner: LifecycleOwner,
        onUpdate: (List<FoldingFeature>) -> Unit,
    ) {
        lifecycleOwner.lifecycleScope.launch {
            lifecycleOwner.repeatOnLifecycle(Lifecycle.State.STARTED) {
                WindowInfoTracker.getOrCreate(activity)
                    .windowLayoutInfo(activity)
                    .map { info -> info.displayFeatures.filterIsInstance<FoldingFeature>() }
                    .collect { onUpdate(it) }
            }
        }
    }

    /** Translates a window-relative FoldingFeature rect into [view]'s local coords. */
    fun hingeBoundsInView(view: View, feature: FoldingFeature): Rect {
        val location = IntArray(2)
        view.getLocationInWindow(location)
        val local = Rect(feature.bounds)
        local.offset(-location[0], -location[1])
        return local
    }

    fun isCenteredOcclusion(bounds: Rect, containerWidth: Int): Boolean {
        if (containerWidth <= 0) return false
        return abs(bounds.exactCenterX() - containerWidth / 2f) <= containerWidth * 0.15f
    }
}
