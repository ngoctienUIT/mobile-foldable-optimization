---
name: flutter-foldable-optimization
description: >-
  Audits, migrates, and optimizes Flutter apps for foldable, dual-screen, and
  large-screen devices (Galaxy Z Fold/Flip/Tri-Fold, Pixel Fold, Surface Duo,
  iPhone Duo, iPad, Android tablets, and Split View). Use when adapting an
  existing Flutter project for foldables, handling DisplayFeature hinges and
  book/tabletop postures, replacing static sizing with responsive breakpoints,
  implementing adaptive NavigationRail/BottomNavigationBar shells, or bridging
  iOS fold geometry natively.
---

# Flutter Foldable & Dual-Screen Optimization

End-to-end migration workflow to audit any Flutter app, unlock native Android/iOS foldable and large-screen support, install zero-dependency core primitives, and refactor layouts without breaking slab phones or tablets.

## Resource Guide

| Resource | Purpose | Load / Run When |
|---|---|---|
| [scripts/audit_foldable.sh](./scripts/audit_foldable.sh) | 10-point scanner for manifest, plist, `pbxproj`, sizing, hinges, nav, overlays, cache sizing, motion, and tests | Phase 1 & Phase 5 |
| [references/android_platform_setup.md](./references/android_platform_setup.md) | `AndroidManifest.xml`, Android 16/17 (API 36/37) mandate, emulator posture commands | Phase 2 (Android) |
| [references/ios_fold_bridge.md](./references/ios_fold_bridge.md) | `Info.plist`, `project.pbxproj`, `FoldGeometryChannel.swift`, `AppDelegate`, simulator & store assets | Phase 2 (iOS / iPhone Duo) |
| [references/foldable_core.dart](./references/foldable_core.dart) | Zero-dependency drop-in: `FoldGeometry`, `FoldBridgeScope`, `FoldableOrientationPolicy`, `FoldableMotion`, `FoldableBreakpoints`, `FoldableContext`, `FoldPaneConfiner`, `AdaptiveLayoutTransition`, `ResponsiveContentBody` | Phase 3 |
| [references/layout_migration_patterns.md](./references/layout_migration_patterns.md) | 7 Before/After recipes: root wiring, nav shell, single-pane/auth, two-column/grids/sticky bars, dual-pane/tabletop, scaling/media/cache, overlays/modals | Phase 4 |
| [examples/foldable_widget_test_template.dart](./examples/foldable_widget_test_template.dart) | Runnable regression test suite with the 11-viewport matrix, bridge, orientation policy, motion, and state preservation tests | Phase 5 |

---

## 5-Phase Migration Workflow

### Phase 1 — Audit & Classify Screens
1. Run the diagnostic script from the target project root:
   ```bash
   bash .agents/skills/flutter-foldable-optimization/scripts/audit_foldable.sh .
   ```
2. Inventory every route and modal in `lib/` into 5 buckets:
   - **Navigation shell**: `BottomNavigationBar` <-> vertical `NavigationRail`
   - **Single-pane / forms / auth**: `FoldPaneConfiner` + `ResponsiveContentBody` width cap
   - **Two-column / grids / sticky bars**: portrait 1-column (`isTwoColumn`), landscape 2-column, full-bleed sticky bottom bar
   - **Dual-pane / Canvas + Controls**: unified `LayoutBuilder` + `Stack` + `AnimatedPositioned` (book, side-pane, tabletop)
   - **Overlays**: `showDialog` / `showModalBottomSheet` vs raw `OverlayEntry` / `showGeneralDialog`
3. **Verify**: Every flagged file from the audit script is mapped to a bucket.

### Phase 2 — Unlock Native Platforms
1. **Android**: Follow [references/android_platform_setup.md](./references/android_platform_setup.md) (`resizeableActivity="true"` on both `<application>` and `<activity>`, full `configChanges`, `windowSoftInputMode="adjustResize"`, remove `screenOrientation` and aspect-ratio locks, Android 16/17 readiness).
2. **iOS / iPhone Duo**: Follow [references/ios_fold_bridge.md](./references/ios_fold_bridge.md) (4 orientations in `Info.plist`, remove `UIRequiresFullScreen`, verify `UIScene` / `SceneDelegate.swift`, set `TARGETED_DEVICE_FAMILY = "1,2"`, add **and register** `FoldGeometryChannel.swift` in `project.pbxproj`, wire `AppDelegate.swift`, remove deprecated `UIScreen.main`).
3. **Verify**:
   ```bash
   plutil -lint ios/*/Info.plist
   grep -n "FoldGeometryChannel" ios/*.xcodeproj/project.pbxproj
   ```

### Phase 3 — Install Core Dart Infrastructure
1. Copy [references/foldable_core.dart](./references/foldable_core.dart) into `lib/core/foldable/foldable_core.dart` (or split into your project's existing `config/` / `theme/` / `extension/` / `widgets/` layers). Zero third-party dependencies.
2. In `main()` and root `MaterialApp.builder`: call `FoldableOrientationPolicy.applyForCurrentDisplay()`, enable `SystemUiMode.edgeToEdge`, deduplicate `FoldableOrientationPolicy.applyForView(View.of(context))` on `MediaQuery` changes, and wrap the app child in `FoldBridgeScope` (see Pattern 1 in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md)).
3. **Verify**: `flutter analyze lib/core/foldable/`.

### Phase 4 — Refactor Navigation, Screens, & Overlays
Apply the 7 recipes in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md):
1. Replace `ScreenUtil`, `wp()`/`hp()`, `MediaQuery.of(context).size`, `OrientationBuilder`, and hardcoded phone ratios with `context.windowSize`, `context.referenceMobileWidth`, `context.contentScale`, height-class density, and `LayoutBuilder`.
2. Upgrade the navigation shell (`padding` + `viewPadding` rail reservation, Duo `85dp` status-bar column & corner camera inset handling, `AnimatedSwitcher` with reduced-motion bypass, `FoldPaneConfiner` -> `SafeArea(top: false, bottom: false)` around `BottomNavigationBar`).
3. Wrap single-pane/auth screens and bottom bars in `FoldPaneConfiner` + `ResponsiveContentBody` (`440–720dp`).
4. Apply the portrait 1-column rule (`context.isTwoColumn` only in landscape with `usableWidth >= 720dp`), adaptive card grids, and full-bleed sticky action bars.
5. Unify dual-pane canvas + controls screens into a single widget tree handling tabletop, side-pane + hinge, flat side-pane, compact book, and compact flat; clamp detail hero banners above `separatingHorizontalFeature`.
6. Quantize image `cacheWidth`/`cacheHeight` with `FoldableMotion.quantizedCacheExtent` + `gaplessPlayback: true`.
7. Cap `showDialog`/`showModalBottomSheet` width (`440`/`480dp`), make bodies scrollable, adapt tabletop modals, and manually confine raw `OverlayEntry`/`showGeneralDialog` popups to the anchor's side of `context.separatingVerticalFeature`.
8. **Verify**: `flutter analyze lib`.

### Phase 5 — Verify & Add Regression Tests
1. Copy [examples/foldable_widget_test_template.dart](./examples/foldable_widget_test_template.dart) into `test/foldable_layout_test.dart`, update the import path, and add screen-level tests across `kFoldableTestViewports` plus `textScaler` `1.3` and `1.6`.
2. Re-run the audit script and test suite:
   ```bash
   bash .agents/skills/flutter-foldable-optimization/scripts/audit_foldable.sh .
   flutter analyze lib test
   flutter test test/foldable_layout_test.dart
   ```
3. Verify on Android emulators (Resizable, Fold, Flip, Tablet API 36/37) and iPhone Duo simulator (Open / Close / Rotate / Fold / Split View).

---

## Golden Architectural Rules

### MUST DO
- **Use `isSeparatingFeature`**: `state == postureHalfOpened || (type == hinge && !bounds.isEmpty)` so flat physical hinges (Surface Duo) also split.
- **Require >= 50% axis span** before treating a `DisplayFeature` as a vertical or horizontal split.
- **Scope child `MediaQuery`**: update `size`, strip hinge-side `padding`/`viewPadding`, and shift/filter `displayFeatures` (`FoldPaneConfiner.remainingFeaturesFor`) for confined panes; scope `height` and `padding.top: 0` / `viewPadding.top: 0` for tabletop bottom panes.
- **Guard side-pane clamping with `context.separatingHorizontalFeature == null`** so wide tabletop bottom panes are never squeezed into a narrow column.
- **Keep portrait tablets & unfolded foldables single-column** (`context.isTwoColumn` requires `width > height && usableWidth >= 720`).
- **Keep a stable widget tree** across postures (`LayoutBuilder` / `AnimatedPositioned` / `KeyedSubtree`) and wrap discrete structural changes in `AdaptiveLayoutTransition` so scroll offsets and controllers survive fold/unfold transitions.
- **Quantize image cache dimensions** with `FoldableMotion.quantizedCacheExtent` during resize animations.
- **Drive `FoldableOrientationPolicy` from `view.display`** (physical display), never window size, so Split View / Stage Manager never locks rotation.
- **Use granular `MediaQuery` aspects** (`sizeOf`, `paddingOf`, `viewPaddingOf`, `viewInsetsOf`, `displayFeaturesOf`) in consumers. Isolate `MediaQuery.of(ctx).copyWith(...)` inside a thin inner `Builder` wrapping only the child subtree so 60–120Hz keyboard animations never rebuild root/nav/confiner chrome.
- **Check `usablePaneWidth >= minPaneWidth`** (after subtracting safe-area insets) before confining across a vertical hinge, and keep `OverlayPortal` dropdowns clear of both safe-area strips and separating hinges.
- **Register `FoldGeometryChannel.swift` in `project.pbxproj`** when adding it on iOS, override `safeAreaInsetsDidChange()` / `didMoveToWindow()`, and filter centered cutouts (`abs(frame.midX - view.bounds.midX) > view.bounds.width * 0.15`).

### MUST NOT DO
- **Never stream continuous `hinge.angle` from iOS**: only emit when discrete `hinge.status` or layout regions change, and cache `toDisplayFeatures()` in `FoldBridgeScope`.
- **Never branch layout on `OrientationBuilder`, `MediaQuery.orientationOf`, or `Platform.isIOS`/`isTablet`**.
- **Never leave centered `BottomNavigationBar`, `OverlayPortal` dropdown, or raw `OverlayEntry` unconfined** in book posture or under an `85dp` side status strip.
- **Never double-confine `showDialog` / `showModalBottomSheet`** as a substitute for width capping & scrolling (Flutter already wraps them in `DisplayFeatureSubScreen`).
- **Never lock `SystemChrome.setPreferredOrientations` to portrait** on `shortestSide >= 600dp`.

---

## Device & Posture Reference Matrix

| Form Factor | Logical Size (approx.) | DisplayFeature / Padding |
|---|---|---|
| Flip cover / tiny Split View | `340 × 420` | none |
| Slab iPhone / iPhone Pro | `393 × 852` / `402 × 874` | `top: 59–62, bottom: 34` |
| Slab iPhone Pro Max | `440 × 956` | `top: 62, bottom: 34` |
| Galaxy Z Flip (tabletop) | `412 × 915` | `Rect.fromLTWH(0, 457, 412, 0)`, `fold`, `postureHalfOpened` |
| Galaxy Z Fold (book half-opened) | `740 × 840` | `Rect.fromLTWH(370, 0, 0, 840)`, `fold`, `postureHalfOpened` |
| Surface Duo (flat spanned) | `700 × 840` | `Rect.fromLTWH(340, 0, 20, 840)`, `hinge`, `postureFlat` |
| iPhone Duo (outer portrait / landscape) | `466 × 678` / `678 × 466` | `padding: right 85` (side status strip / corner camera) |
| iPhone Duo (inner portrait / landscape) | `669 × 951` / `951 × 669` | `Rect.fromLTWH(455, 0, 40, 669)`, `fold`, `postureHalfOpened`, `padding: right 85` |
| iPhone Duo (Split View half-window) | `475 × 669` | asymmetric `padding: right 84` (or `left 84`) |
| Slab iPhone landscape / Android compact | `852 × 393` / `640 × 360` | symmetric `left/right 59, bottom 21` / none |
| iPad Pro 13" / Android Tablet / DeX | `1032 × 1376` / `1280 × 800` | none (`isLargeScreen == true` at `>= 1200dp`) |

### Navigation Bar vs. Navigation Rail Matrix

| State | Chrome Type | Placement & Alignment |
|---|---|---|
| iPhone Duo outer portrait (`466×678`) | `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter` |
| iPhone Duo outer landscape (`678×466`) | `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of corner camera |
| iPhone Duo inner landscape (`951×669`) | `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of occlusions |
| iPhone Duo inner unfolded portrait (`669×951`) | `BottomNavigationBar` | `FoldPaneConfiner` -> `SafeArea(top: false, bottom: false)` -> `Alignment.bottomCenter` |
| Slab iPhone portrait (`393×852`) | `BottomNavigationBar` | `FoldPaneConfiner` -> `SafeArea(top: false, bottom: false)` -> `Alignment.bottomCenter` |
| Slab iPhone landscape (`852×393`) | `NavigationRail` | Camera-free edge (`cameraCutoutEdge` opposite), `Alignment.center` |
| Compact Android landscape (`640×360`, `>= 480dp`) | `NavigationRail` | Trailing edge (or camera-free side), `Alignment.center` |

---

## Installing in Another Project

- **Project-scoped** (recommended for team sharing):
  ```bash
  npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill flutter-foldable-optimization
  ```
- **Global**:
  ```bash
  npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill flutter-foldable-optimization -g
  ```

Or copy `.agents/skills/flutter-foldable-optimization/` manually to:
- `<other_project>/.agents/skills/flutter-foldable-optimization/`
- `~/.gemini/config/skills/flutter-foldable-optimization/`
