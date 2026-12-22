---
name: android-foldable-optimization
description: >-
  Audits, migrates, and optimizes native Android apps (Jetpack Compose and
  Views/XML) for foldable, dual-screen, tablet, and desktop-windowing devices
  (Galaxy Z Fold/Flip/Tri-Fold, Pixel Fold, Surface Duo, Android 16/17 API
  36/37, DeX). Use when adapting an Android project for foldables, handling
  Jetpack WindowManager FoldingFeature hinges and book/tabletop postures,
  replacing static displayMetrics sizing with WindowSizeClass/breakpoints,
  implementing adaptive NavigationSuiteScaffold/NavigationRail or
  ListDetailPaneScaffold layouts, or fixing API 36/37 resizability issues.
---

# Android Foldable & Dual-Screen Optimization

End-to-end migration workflow to audit any native Android app (Jetpack Compose or Views/XML), unlock Android 16/17 (API 36/37) resizability and edge-to-edge support, install zero-bloat core Kotlin primitives, and refactor layouts without breaking slab phones or tablets.

## Resource Guide

| Resource | Purpose | Load / Run When |
|---|---|---|
| [scripts/audit_android_foldable.sh](./scripts/audit_android_foldable.sh) | 10-point scanner for manifest, Gradle/API 36-37, orientation locks, sizing, `FoldingFeature`, nav, overlays, insets, motion, and tests | Phase 1 & Phase 5 |
| [references/manifest_and_gradle_setup.md](./references/manifest_and_gradle_setup.md) | `AndroidManifest.xml`, Android 16/17 (API 36/37) mandate, Gradle dependencies, emulator posture UI | Phase 2 |
| [references/foldable_core.kt](./references/foldable_core.kt) | Drop-in Kotlin core: `FoldableBreakpoints`, `FoldableOrientationPolicy`, `FoldableMotion`, `FoldableState`, `ProvideFoldableState`, `FoldPaneConfiner`, `ResponsiveContentBody`, `FoldableViewHelper` | Phase 3 |
| [references/layout_migration_patterns.md](./references/layout_migration_patterns.md) | 7 Before/After recipes (Compose + XML/Views): root wiring, nav shell, single-pane/auth, two-column/grids/sticky bars, dual-pane/tabletop, scaling/images, overlays/modals | Phase 4 |
| [examples/FoldableLayoutTestTemplate.kt](./examples/FoldableLayoutTestTemplate.kt) | Runnable Compose + `androidx.window.testing` regression suite covering canonical viewports, flat hinges, tabletop, orientation policy, and state preservation | Phase 5 |

---

Paths below use `.agents/skills/`; use `.claude/skills/` or wherever this skill is installed.

## Migration Workflow

### Phase 0 — Agree on the Target
1. Read the project's own instructions first. If they restrict tests, commits or generated files, follow them, and list the tests you would add instead.
2. Default goal: **portrait phones keep their look, everything else adapts.** Get there with changes that do nothing at portrait phone sizes, never by keeping a portrait lock "to protect the UI".

### Phase 1 — Audit & Classify Screens
1. Run the diagnostic script from the target project root:
   ```bash
   bash .agents/skills/android-foldable-optimization/scripts/audit_android_foldable.sh .
   ```
2. Inventory every screen, `Activity`, `Fragment`, and dialog into 5 buckets:
   - **Navigation shell**: `NavigationBar` / `BottomNavigationView` <-> `NavigationSuiteScaffold` / `NavigationRail` / `NavigationRailView`
   - **Single-pane / forms / auth**: `FoldPaneConfiner` + `ResponsiveContentBody` width cap + `imePadding()`
   - **Two-column / grids / sticky bars**: portrait 1-column (`isTwoColumn`), landscape 2-column, full-bleed sticky bottom bar
   - **Dual-pane / Canvas + Controls**: `NavigableListDetailPaneScaffold` / `SlidingPaneLayout` / `movableContentOf` (book, side-pane, tabletop)
   - **Overlays**: `AlertDialog` / `ModalBottomSheet` vs raw `PopupWindow` / `DropdownMenu`
3. **Verify**: Every flagged file from the audit script is mapped to a bucket.

### Phase 2 — Unlock Manifest & Gradle (Android 16 / 17 Ready)
1. Follow [references/manifest_and_gradle_setup.md](./references/manifest_and_gradle_setup.md):
   - Set `android:resizeableActivity="true"` on both `<application>` and the main `<activity>`.
   - Set `android:windowSoftInputMode="adjustResize"`.
   - Remove `android:screenOrientation`, `android:maxAspectRatio`, `android:minAspectRatio`, and the temporary API 36 `PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY` opt-out.
   - Add `androidx.window:window` and Material 3 Adaptive (`adaptive`, `adaptive-layout`, `adaptive-navigation`, `material3-adaptive-navigation-suite`) or `androidx.slidingpanelayout:slidingpanelayout`.
   - Enable `enableEdgeToEdge()` in `MainActivity.onCreate()`.
2. **Verify**: `./gradlew :app:processDebugManifest :app:compileDebugKotlin` (adjust module name if multi-module).

### Phase 3 — Install Core Kotlin Infrastructure
1. Copy [references/foldable_core.kt](./references/foldable_core.kt) into `app/src/main/java/<your_pkg>/core/foldable/FoldableCore.kt` and update the `package` declaration.
2. In your root `ComponentActivity`:
   - Call `enableEdgeToEdge()` before `setContent`.
   - Call `FoldableOrientationPolicy.applyForActivity(this)` on startup and configuration changes.
   - Wrap the root Compose tree in `ProvideFoldableState(activity = this) { ... }`.
   - For XML/Views screens, use `FoldableViewHelper.collectFoldingFeatures(this, lifecycle)` and `hingeBoundsInView(...)`.
3. **Verify**: `./gradlew :app:compileDebugKotlin`.

### Phase 4 — Refactor Navigation, Screens & Overlays
Apply the 8 recipes in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md):
1. Replace `resources.displayMetrics`, `defaultDisplay`, `Configuration.orientation`, `Build.MODEL` checks, and hardcoded phone ratios with `LocalFoldableState.current`, `BoxWithConstraints`, and `FoldableBreakpoints`.
2. Upgrade bottom navigation to `NavigationSuiteScaffold` or adaptive `NavigationRail` / `NavigationRailView`.
3. Wrap single-pane, settings, and auth screens in `FoldPaneConfiner` + `ResponsiveContentBody` (`440–720.dp`).
4. Keep portrait tablets/unfolded foldables single-column (`isTwoColumn` requires `width > height && usableWidth >= 720.dp`), drive grid columns from bounded content width, and paint sticky bars full-bleed with centered inner content.
5. Implement dual-pane (`NavigableListDetailPaneScaffold` / `SlidingPaneLayout`) and tabletop split using `movableContentOf` / `ViewModel` so playback, scroll offsets, and form state survive fold/unfold transitions.
6. Quantize Coil/Glide image decode sizes with `FoldableMotion.quantizedCacheExtent`.
7. Cap `Dialog`/`ModalBottomSheet` width (`440`/`480.dp`), make bodies scrollable with `imePadding()`, keep `DropdownMenu`/`PopupWindow` clear of separating hinges and system bars, and adapt tabletop modals above the horizontal crease.
8. **Verify**: `./gradlew :app:compileDebugKotlin`.

### Phase 5 — Verify & Add Regression Tests
1. Copy [examples/FoldableLayoutTestTemplate.kt](./examples/FoldableLayoutTestTemplate.kt) into `app/src/androidTest/java/<your_pkg>/FoldableLayoutTest.kt`, update the package and imports, and test key screens across the canonical viewport matrix plus `fontScale` `1.3f` and `1.6f`.
2. Re-run the audit script and tests:
   ```bash
   bash .agents/skills/android-foldable-optimization/scripts/audit_android_foldable.sh .
   ./gradlew :app:connectedDebugAndroidTest
   ```
3. Verify manually on Android Studio emulators (**Resizable**, **7.6" Fold-in**, **6.7" Flip**, **Tablet / Desktop**) via **Extended Controls (`...`) → Virtual Sensors → Hinge Angle** or the toolbar posture selector.
4. **Look at every screen.** A clean build does not show that a layout is right. For each screen, dialog and sheet, take screenshots at each size in the matrix below (`adb shell wm size` / `wm density` on an emulator, then `wm size reset`), then again with large text and with the keyboard open. Check: nothing across the crease, nothing under the side strip, backdrops reach the edges, no clipped text, lines not over about 80 characters. Compare portrait-phone screenshots with the original build.
5. Exercise state live: open a dialog in portrait and then rotate; scroll and then unfold; type and then rotate. Data must load once.

---

### Reviewing Work That Is Already Done

Screens that look right at rest hide the remaining defects, which are nearly all about **change while something is open**. Format both trees with the same formatter before diffing, so only real changes remain. Run the audit on the branch and on its base commit. Then rotate and fold with each sheet, menu, map, video and text field open. Confirm a suspected platform bug with a small probe before fixing it.

---

## Golden Architectural Rules

### MUST DO
- **Check `foldingFeature.isSeparating`**, not just `State.HALF_OPENED`, so flat physical hinges (Surface Duo) also split content.
- **Require >= 50% axis span** before treating a `FoldingFeature` as a vertical or horizontal split.
- **Convert window coordinates to local view/layout coordinates** before confining a child pane, and skip confining when `usablePaneWidth < 240.dp`.
- **Keep portrait tablets & unfolded foldables single-column** (`width > height && usableWidth >= 720.dp` for `isTwoColumn`).
- **Preserve state across fold/unfold & rotation** with `ViewModel`, `rememberSaveable`, `movableContentOf`, and stable composable keys.
- **Drive orientation policy from maximum physical window metrics** (`WindowMetricsCalculator.computeMaximumWindowMetrics`), never current multi-window size, so Split Screen / Desktop Windowing never locks rotation.
- **Use `enableEdgeToEdge()` and `WindowInsets`** (`safeDrawing`, `systemBars`, `ime`) on every edge; never hardcode status-bar or cutout heights.
- **Respect reduced motion** (`ValueAnimator.areAnimatorsEnabled()` / `Settings.Global.ANIMATOR_DURATION_SCALE`).
- **Quantize image decode extents** (`FoldableMotion.quantizedCacheExtent`) during continuous window resizing.
- **Treat edges as physical.** `FoldingFeature.bounds` and side cutouts do not mirror in RTL. Use `Modifier.absolutePadding`, `absoluteOffset` and `Gravity.LEFT/RIGHT` for them, not `start`/`end`.
- **Subtract side insets** (`systemBars` ∪ `displayCutout`) before choosing columns or a pane: a cutout or a side navigation bar takes real width in landscape.

- **Open sheets fully expanded in compact height** (`skipPartiallyExpanded`), with a scrollable body.
- **Recompute after a resize** whatever was measured before it: map camera, overlay markers, anchors, remembered heights.
- **Take rotation from the window, not the display.** Landscape foldables (Pixel Fold) are landscape at `ROTATION_0`, and the camera sensor may not match; size the preview to its own box.

### MUST NOT DO
- **Never lock `android:screenOrientation="portrait"` or `requestedOrientation`** on displays with `smallestWidth >= 600.dp`.
- **Never rely on API 36 `PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`** (removed and ignored in API 37).
- **Never branch layout on `Build.MODEL`, `Configuration.orientation`, or `resources.displayMetrics`**.
- **Never put critical tap targets or text across a separating `FoldingFeature`**.
- **Never split a form, or a page with one group of content**, just because it is wide. Split dashboards, hero + list, calendar + events.
- **Never decide a dialog's or sheet's layout before opening it**: it can be rotated or folded while open.

---

## Device & Posture Reference Matrix

| Form Factor | Logical Size (approx. dp) | FoldingFeature / Behavior |
|---|---|---|
| Flip cover / tiny split window | `340 × 420` | none |
| Slab phone | `412 × 915` | none |
| Galaxy Z Flip (tabletop) | `412 × 915` | horizontal `FOLD`, `HALF_OPENED`, `y ≈ 457` |
| Galaxy Z Fold (book half-opened) | `740 × 840` | vertical `FOLD`, `HALF_OPENED`, `x ≈ 370` |
| Landscape foldable (Pixel Fold, Galaxy Z Fold8), half-opened | `880 × 660` | vertical `FOLD`, `HALF_OPENED`, `x ≈ 440` |
| Tri-fold (Galaxy Z TriFold), open | `1080 × 792` | none: tri-folds do not support tabletop or `HALF_OPENED` ([guide](https://developer.android.com/develop/adaptive-apps/guides/foldables/trifolds-and-landscape-foldables)) |
| Surface Duo (flat spanned) | `700 × 840` | vertical `HINGE`, `FLAT`, `bounds.width = 20` (`isSeparating == true`) |
| Compact Android landscape | `640 × 360` | none (`NavigationRail` on trailing edge) |
| Tablet portrait | `800 × 1280` | none (1-column rule applies) |
| Tablet / DeX landscape | `1280 × 800` | none (`isTwoColumn == true`, `isLargeScreen == true` at `>= 1200.dp`) |

---

## Installing in Another Project

This skill is self-contained: copy the `android-foldable-optimization` folder into your project's `.agents/skills/` or `.claude/skills/` directory (project-scoped, recommended for team sharing), or into your agent's global skills directory. For alternative installation methods, refer to the repository's README.
