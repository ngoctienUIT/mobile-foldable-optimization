# Android Layout Migration Patterns (Before -> After)

Compose-first recipes with concise XML/Views equivalents. All snippets use Jetpack WindowManager, Material 3 Adaptive, and `foldable_core.kt`.

---

## 1. Activity & Root Wiring

```kotlin
// ❌ BEFORE: locked portrait, no edge-to-edge, no WindowLayoutInfo
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        setContent { MyApp() }
    }
}

// ✅ AFTER: edge-to-edge + dynamic orientation policy + ProvideFoldableState
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        FoldableOrientationPolicy.applyForActivity(this)
        setContent {
            ProvideFoldableState(activity = this) {
                MyApp()
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        FoldableOrientationPolicy.applyForActivity(this)
    }
}
```

For XML/Views apps, call `FoldableViewHelper.collectFoldingFeatures(this, this) { features -> ... }` inside `onCreate`.

---

## 2. Adaptive Navigation Shell (`NavigationBar` <-> `NavigationRail`)

```kotlin
// ✅ Compose Material 3 Adaptive: automatically switches bar / rail / drawer
NavigationSuiteScaffold(
    navigationSuiteItems = {
        destinations.forEachIndexed { index, item ->
            item(
                selected = selectedIndex == index,
                onClick = { selectedIndex = index },
                icon = { Icon(item.icon, contentDescription = item.label) },
                label = { Text(item.label) },
            )
        }
    },
) {
    AppNavHost()
}
```

- **Views/XML**: Keep both `BottomNavigationView` (compact/portrait) and `NavigationRailView` (landscape/expanded), toggling visibility using `FoldableBreakpoints.usesNavigationRailOf(widthDp, heightDp)` without recreating fragments.
- **Half-opened and rotated** (`883×852`, horizontal crease): a vertically centred rail crosses the hinge. Start a custom rail at `LocalFoldableState.current.separatingHorizontalBoundsDp?.bottom`, and look at `NavigationSuiteScaffold` in this posture before shipping it.

---

## 3. Single-Pane, Forms & Auth Screens

```kotlin
// ✅ Confine clear of separating vertical hinge, cap width, keep IME scrollable
FoldPaneConfiner {
    ResponsiveContentBody(
        modifier = Modifier.safeDrawingPadding().imePadding(),
        maxWidth = FoldableBreakpoints.MAX_READING_WIDTH.dp, // 440 auth, 560 reading, 640 lists
    ) { availableHeight ->
        val topGap = when (LocalFoldableState.current.heightClass) {
            WindowHeightClass.COMPACT -> 16.dp
            WindowHeightClass.MEDIUM -> 32.dp
            WindowHeightClass.EXPANDED -> 48.dp
        }
        Column(modifier = Modifier.padding(horizontal = 24.dp)) {
            Spacer(Modifier.height(topGap))
            FormFields()
        }
    }
}
```

---

## 4. Portrait 1-Column Rule, Responsive Grids & Full-Bleed Sticky Action Bars

```kotlin
val state = LocalFoldableState.current
val twoColumns = state.isTwoColumn // true ONLY when width > height && usableWidth >= 720.dp
val contentWidth = min(state.windowWidthDp, FoldableBreakpoints.MAX_CONTENT_WIDTH)
val columns = when {
    contentWidth >= 660f -> 3
    contentWidth < 300f -> 1
    else -> 2
}

LazyVerticalGrid(
    columns = GridCells.Fixed(columns),
    contentPadding = PaddingValues(
        horizontal = FoldableBreakpoints.centeredInsetOf(
            state.windowWidthDp,
            capDp = if (twoColumns) FoldableBreakpoints.MAX_CONTENT_WIDTH else FoldableBreakpoints.MAX_READING_WIDTH,
        ).dp,
    ),
) { /* items */ }
```

For sticky bottom action bars, paint the `Surface` background full-bleed (`Modifier.fillMaxWidth()`) and center the inner CTA row inside `Modifier.widthIn(max = maxBarWidth)`.

---

## 5. Dual-Pane List-Detail & Tabletop Split

```kotlin
// ✅ Compose List-Detail with predictive back & hinge-aware directive
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
@Composable
fun ItemsScreen() {
    val navigator = rememberListDetailPaneScaffoldNavigator<String>()
    NavigableListDetailPaneScaffold(
        navigator = navigator,
        listPane = { AnimatedPane { ItemList(onSelect = { navigator.navigateTo(ListDetailPaneScaffoldRole.Detail, it) }) } },
        detailPane = { AnimatedPane { ItemDetail(id = navigator.currentDestination?.contentKey) } },
    )
}
```

```kotlin
// ✅ Unified tabletop vs flat layout preserving player/map state via movableContentOf
val mediaPane = remember { movableContentOf { VideoSurface() } }
val controlsPane = remember { movableContentOf { PlaybackControls() } }
val horizontalHinge = LocalFoldableState.current.separatingHorizontalBoundsDp

if (horizontalHinge != null) {
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxWidth().height(horizontalHinge.top.dp)) { mediaPane() }
        Spacer(Modifier.height(horizontalHinge.height.dp))
        Box(Modifier.fillMaxWidth().weight(1f)) { controlsPane() }
    }
} else {
    Box(Modifier.fillMaxSize()) {
        mediaPane()
        Box(Modifier.align(Alignment.BottomCenter)) { controlsPane() }
    }
}
```

- **Views/XML**: Use `androidx.slidingpanelayout.widget.SlidingPaneLayout` for list-detail, or `androidx.constraintlayout.widget.ReactiveGuide` positioned from `FoldableViewHelper.hingeBoundsInView(...)`.

---

## 6. Bounded Scaling & Quantized Image Loading

```kotlin
// ❌ BEFORE: blows up fonts & buttons 2.2x on unfolded screens
val scale = resources.displayMetrics.widthPixels / 375f

// ✅ AFTER: bounded reference width (300..420dp) + quantized Coil decode size
val state = LocalFoldableState.current
val scale = FoldableBreakpoints.scaleOf(state.windowWidthDp, state.windowHeightDp)
val density = LocalDensity.current.density
val imagePx = FoldableMotion.quantizedCacheExtent(imageWidthDp, density, step = 128)

AsyncImage(
    model = ImageRequest.Builder(LocalContext.current)
        .data(url)
        .apply { if (imagePx != null) size(imagePx) }
        .crossfade(!FoldableMotion.reduceMotionEnabled(LocalContext.current))
        .build(),
    contentDescription = null,
)
```

---

## 7. Dialogs, Bottom Sheets, Popups & Tabletop Modals

- **Dialogs & `ModalBottomSheet`**: cap width (`440.dp` / `480.dp`), wrap body in `verticalScroll`, apply `imePadding()`.
- **`PopupWindow` / `DropdownMenu`**: compute anchor side against `separatingVerticalBoundsDp`, clamp horizontal bounds clear of safe-area insets and the hinge, and flip vertically when `ime` reduces bottom space.
- **Tabletop modals**: when `separatingHorizontalBoundsDp != null`, place the primary visual above `hinge.top` and dismiss/action buttons below the crease.

### Short windows: sheets open half hidden

On a landscape phone (`640 × 360`) a sheet taller than half the window opens partially expanded, and its last rows and buttons are below the edge.

```kotlin
val shortWindow = LocalFoldableState.current.heightClass == WindowHeightClass.COMPACT
ModalBottomSheet(
    onDismissRequest = onDismiss,
    sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = shortWindow),
    sheetMaxWidth = FoldableBreakpoints.MAX_BOTTOM_SHEET_WIDTH.dp,
) {
    Column(Modifier.verticalScroll(rememberScrollState()).imePadding()) { /* rows */ }
}
```

- **Views**: for `BottomSheetDialog`, set `behavior.skipCollapsed = true` and `behavior.state = BottomSheetBehavior.STATE_EXPANDED`.
- **Keep Close visible.** In compact height, pin the close button of a full-screen overlay to a top corner, outside the scrolling content.
- **A dialog or popup is its own window.** `boundsInWindow()` inside it does not use the same origin as `FoldingFeature.bounds`, which are in the activity's window. Convert through screen coordinates before comparing.
- **Snackbars** are centred in the window, on a vertical hinge. Put the `SnackbarHost` inside the same `FoldPaneConfiner` as the page.

---

## 8. State and Measurements Across a Resize

With `configChanges` declared the activity survives, so nothing resets by itself, and anything measured earlier stays stale:

| Code | After rotating or folding | Fix |
|---|---|---|
| `if (wide) Row { Map() } else Column { Map() }` | `Map()` is disposed and created again | `val map = remember { movableContentOf { Map() } }`, called in both branches |
| `if (fits) content() else Box(Modifier.verticalScroll(s)) { content() }` | Same: focus, playback and input are lost | Always keep the scroll container |
| `val h = remember { windowHeight * 0.9f }` | Keeps the old height | `remember(windowHeight) { ... }`, or compute it without `remember` |
| Menu or spotlight anchor measured before opening | Points to where the item was | Measure again on size change, and clamp on both axes |
| Map camera, markers drawn over a map | Off centre, or beside their coordinates | Refit unless the user moved the map; project markers again once the map view has its new size |
| Bubble at `windowWidth * 0.7f` in a capped list | Wider than its list | Use a fraction of the parent (`BoxWithConstraints`, `fillMaxWidth(0.7f)`) |
