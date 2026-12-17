---
name: flutter-foldable-optimization
description: >-
  Audit, migrate, and optimize Flutter apps for foldable and dual-screen devices
  (Galaxy Z Fold/Flip, Pixel Fold, Surface Duo, iPhone Duo/Fold). Use when
  making an un-optimized Flutter project foldable-ready, reviewing DisplayFeature
  or hinge handling, adapting navigation bars/rails and book/tabletop layouts,
  or bridging iOS fold geometry.
---

# Flutter Foldable & Dual-Screen Optimization

End-to-end migration workflow to audit any Flutter app, unlock native Android/iOS foldable support, install zero-dependency core primitives, and refactor layouts without breaking slab phones or tablets.

## When to Use This Skill

- Bringing an existing slab-phone Flutter app up to foldable & dual-screen quality
- Auditing `AndroidManifest.xml`, `Info.plist`, orientation locks, and static sizing (`ScreenUtil`, `wp`/`hp`)
- Handling `DisplayFeature`s, flat separating hinges (Surface Duo), book/tabletop postures, and adaptive `NavigationRail`
- Bridging iOS foldable geometry (`reservedRegions`, `UIHingeInteraction`, `verticalBarEdge`) into `MediaQuery.displayFeatures`

## Reference & Script Guide

| Resource | Purpose | Load / Run When |
|---|---|---|
| [scripts/audit_foldable.sh](./scripts/audit_foldable.sh) | Scans manifest, plist, sizing, hinges, nav, overlays, tests | Phase 1 (always run first) |
| [references/android_platform_setup.md](./references/android_platform_setup.md) | `AndroidManifest.xml` flags & emulator posture commands | Phase 2 (Android) |
| [references/ios_fold_bridge.md](./references/ios_fold_bridge.md) | `Info.plist`, `FoldGeometryChannel.swift`, `AppDelegate` wiring | Phase 2 (iOS) |
| [references/foldable_core.dart](./references/foldable_core.dart) | Zero-dependency drop-in breakpoints, orientation, bridge, `FoldPaneConfiner` | Phase 3 (copy to `lib/core/foldable/`) |
| [references/layout_migration_patterns.md](./references/layout_migration_patterns.md) | Before/After recipes for root, nav, single/dual-pane, tabletop, overlays | Phase 4 (refactoring UI) |
| [examples/foldable_widget_test_template.dart](./examples/foldable_widget_test_template.dart) | Runnable widget test suite covering all postures & state preservation | Phase 5 (verification) |

---

## 5-Phase Migration Workflow

### Phase 1 — Audit & Classify Screens
1. Run the diagnostic script from the target project root:
   ```bash
   bash .agents/skills/flutter-foldable-optimization/scripts/audit_foldable.sh .
   ```
2. Classify every route in `lib/` into one of 4 buckets:
   - **Navigation shell**: bottom bar ↔ vertical `NavigationRail`
   - **Single-pane** (settings, auth, lists, forms): confine with `FoldPaneConfiner` + max-width cap
   - **Dual-pane / Canvas + Controls** (home, map, master–detail, media): split across separating hinge or switch to tabletop
   - **Overlays** (`showDialog`, `showModalBottomSheet`, raw `OverlayEntry`): verify hinge avoidance

### Phase 2 — Unlock Native Platforms
1. **Android**: Follow [references/android_platform_setup.md](./references/android_platform_setup.md) (`resizeableActivity="true"`, full `configChanges`, remove `screenOrientation="portrait"` and `maxAspectRatio`).
2. **iOS**: Follow [references/ios_fold_bridge.md](./references/ios_fold_bridge.md) (add `UIInterfaceOrientationPortraitUpsideDown` to `Info.plist`, add `FoldGeometryChannel.swift`, register in `AppDelegate.swift`).
   - **Verify**: `plutil -lint ios/Runner/Info.plist` (or your target's `Info.plist`).

### Phase 3 — Install Core Dart Infrastructure
1. Copy [references/foldable_core.dart](./references/foldable_core.dart) into `lib/core/foldable/foldable_core.dart` (uses only `flutter/widgets.dart` and `flutter/services.dart`).
2. Wire `FoldableOrientationPolicy.applyForView(View.of(context))` and `FoldBridgeScope` in your root `MaterialApp.builder` (see [references/layout_migration_patterns.md](./references/layout_migration_patterns.md)).
   - **Verify**: `flutter analyze lib/core/foldable/`.

### Phase 4 — Refactor Navigation, Screens, & Overlays
Apply the Before/After patterns in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md):
1. Replace global `wp()`/`hp()`, `MediaQuery.of(context).size`, and unbounded `.w`/`.h`/`.sp` scaling with `context.windowSize`, `context.referenceMobileWidth`, and `LayoutBuilder`.
2. Wrap single-pane screen bodies and bottom bars in `FoldPaneConfiner` and cap content width (`560–720dp`).
3. Wrap `BottomNavigationBar` in `FoldPaneConfiner` → `SafeArea(top: false, bottom: false)` (clear of both the hinge and iPhone Duo's `85dp` side status strip in unfolded portrait `669×951`), and switch to `NavigationRail` via `context.navigationRailEdge` / `context.navigationRailAlignment`:
   - iPhone Duo (`466×678`, `678×466`, `951×669`): vertical rail inside the side status-bar column (`max(72, inset)`), aligned `Alignment.bottomCenter` and padded clear of corner-camera / active occlusions.
   - Slab iPhone landscape (`852×393`): vertical rail on the camera-free side, aligned `Alignment.center`.
4. On tabletop screens, scope the lower pane's `MediaQuery` (`size: Size(width, controlsHeight)`, `padding.top: 0`) and guard side-pane checks with `context.separatingHorizontalFeature == null`.
5. Confine raw `OverlayEntry` / `showGeneralDialog` popups to the anchor's side of `context.separatingVerticalFeature`.

### Phase 5 — Verify & Add Regression Tests
1. Copy [examples/foldable_widget_test_template.dart](./examples/foldable_widget_test_template.dart) into `test/foldable_layout_test.dart`, update the import path, and add screen-specific tests.
2. Run:
   ```bash
   flutter analyze lib test
   flutter test test/foldable_layout_test.dart
   ```

---

## Golden Architectural Rules

### MUST DO
- **Use `isSeparatingFeature`**: `state == postureHalfOpened || (type == hinge && !bounds.isEmpty)`. Matches Jetpack WindowManager and `DisplayFeatureSubScreen` so flat physical hinges (Surface Duo) also split.
- **Require >= 50% axis span** before treating a `DisplayFeature` as a vertical or horizontal split.
- **Scope child `MediaQuery`**: update `size`, strip the hinge-side `padding`/`viewPadding`, and shift/filter `displayFeatures` (`FoldPaneConfiner.remainingFeaturesFor`) for confined panes; scope `height` and `padding.top: 0` for tabletop bottom panes.
- **Keep a stable widget tree** across postures (`LayoutBuilder` / `AnimatedPositioned` / `KeyedSubtree`) so scroll offsets and controllers survive fold/unfold transitions.
- **Use granular `MediaQuery` aspects** (`sizeOf`, `paddingOf`, `displayFeaturesOf`) in consumers; reserve `MediaQuery.of` for `copyWith` wrappers.

### MUST NOT DO
- **Never stream continuous `hingeAngle` from iOS**: only emit when discrete `hinge.status` or layout regions change, and cache `toDisplayFeatures()` in `FoldBridgeScope`.
- **Never leave centered `BottomNavigationBar` or raw `OverlayEntry` unconfined** in book posture.
- **Never double-confine `showDialog` / `showModalBottomSheet`**: Flutter already wraps them in `DisplayFeatureSubScreen`.
- **Never lock `SystemChrome.setPreferredOrientations` to portrait** on `shortestSide >= 600dp`.

---

## Device & Posture Reference Matrix

| Form Factor | Logical Size (approx.) | DisplayFeature / Padding |
|---|---|---|
| Galaxy Z Fold (cover) | `360 × 780` | none |
| Galaxy Z Fold (inner portrait) | `690 × 829` | `Rect.fromLTWH(345, 0, 0, 829)`, `fold`, `postureHalfOpened` |
| Galaxy Z Flip (tabletop) | `412 × 915` | `Rect.fromLTWH(0, 457, 412, 0)`, `fold`, `postureHalfOpened` |
| Pixel Fold (inner) | `840 × 700` | `Rect.fromLTWH(420, 0, 0, 700)`, `fold`, `postureHalfOpened` |
| Surface Duo (flat spanned) | `700 × 840` | `Rect.fromLTWH(340, 0, 20, 840)`, `hinge`, `postureFlat` |
| iPhone Duo (outer portrait / landscape) | `466 × 678` / `678 × 466` | `padding: right 85` (corner camera / status strip) |
| iPhone Duo (inner portrait / landscape) | `669 × 951` / `951 × 669` | `Rect.fromLTWH(300, 0, 20, 951)`, `hinge`, `postureHalfOpened`, `padding: right 85` |

### Navigation Bar vs. Navigation Rail Matrix (iPhone Duo & Slab Phones)

| State | Chrome Type | Placement & Alignment |
|---|---|---|
| iPhone Duo outer portrait (`466×678`, side status strip) | `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter` |
| iPhone Duo outer landscape (`678×466`, side strip + corner camera) | `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of corner camera |
| iPhone Duo inner landscape (`951×669`, side status strip) | `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of occlusions |
| iPhone Duo inner unfolded portrait (`669×951`) | `BottomNavigationBar` | `FoldPaneConfiner` → `SafeArea(top: false, bottom: false)` → `Alignment.bottomCenter` (clear of hinge & `85dp` status strip) |
| Slab iPhone portrait (`393×852`) | `BottomNavigationBar` | `FoldPaneConfiner` → `SafeArea(top: false, bottom: false)` → `Alignment.bottomCenter` |
| Slab iPhone landscape (`852×393`) | `NavigationRail` | Camera-free edge (`cameraCutoutEdge` opposite), `Alignment.center` |

---

## Installing in Another Project

Copy `.agents/skills/flutter-foldable-optimization/` to:
- **Project-scoped** (recommended for team sharing): `<other_project>/.agents/skills/flutter-foldable-optimization/`
- **Machine-global**: `~/.gemini/config/skills/flutter-foldable-optimization/`
