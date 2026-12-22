---
name: react-native-foldable-optimization
description: >-
  Audits, migrates, and optimizes React Native and Expo apps for foldable,
  dual-screen, and large-screen devices (Galaxy Z Fold/Flip/Tri-Fold, Pixel
  Fold, Surface Duo, iPhone Duo, iPad, Android tablets, Split View, and DeX).
  Use when replacing static Dimensions.get('window') sizing with
  useWindowDimensions(), bridging Android Jetpack WindowManager FoldingFeature
  and iOS UIHingeInteraction/reservedRegions natively, building adaptive tab
  bar/rail navigation, or fixing FlatList numColumns and hinge-safe layouts.
---

# React Native Foldable & Dual-Screen Optimization

End-to-end migration workflow to audit any React Native or Expo app, unlock native Android/iOS foldable and large-screen support with lightweight native bridges, install zero-bloat TypeScript core primitives, and refactor layouts without breaking slab phones or tablets.

## Resource Guide

| Resource | Purpose | Load / Run When |
|---|---|---|
| [scripts/audit_rn_foldable.sh](./scripts/audit_rn_foldable.sh) | 10-point scanner for manifest/Expo config, iOS plist/`pbxproj`, `Dimensions.get`, scaling libs, bridges, navigation, modals, `FlatList`, motion, and tests | Phase 1 & Phase 5 |
| [references/native_platform_bridges.md](./references/native_platform_bridges.md) | Android Manifest/Expo `app.json`, `FoldGeometryModule.kt`, iOS `Info.plist`/`pbxproj`, `FoldGeometryModule.swift`/`.m`, testing matrix | Phase 2 |
| [references/foldableCore.tsx](./references/foldableCore.tsx) | Zero-external-foldable-dependency TypeScript/RN core: `FoldableBreakpoints`, `FoldableMotion`, `parseFoldGeometryEvent`, `FoldableProvider`, `useFoldable`, `FoldPaneConfiner`, `ResponsiveContentBody` | Phase 3 |
| [references/layout_migration_patterns.md](./references/layout_migration_patterns.md) | 7 Before/After recipes: root wiring, adaptive nav shell, single-pane/auth, `FlatList` grids/sticky bars, dual-pane/tabletop, scaling/images, modals/sheets | Phase 4 |
| [examples/foldableLayout.test.tsx](./examples/foldableLayout.test.tsx) | Runnable Jest suite covering the canonical 15-viewport matrix, bridge parsing, RTL flips, separating hinges, `minPaneWidth` guard, and cache quantization | Phase 5 |

---

Paths below use `.agents/skills/`; use `.claude/skills/` or wherever this skill is installed.

## Migration Workflow

### Phase 0 — Agree on the Target
1. Read the project's own instructions first. If they restrict tests, commits or generated files, follow them, and list the tests you would add instead.
2. Default goal: **portrait phones keep their look, everything else adapts.** Get there with changes that do nothing at portrait phone sizes, never by keeping a portrait lock "to protect the UI".

### Phase 1 — Audit & Classify Screens
1. Run the diagnostic script from the target project root:
   ```bash
   bash .agents/skills/react-native-foldable-optimization/scripts/audit_rn_foldable.sh .
   ```
2. Inventory every screen, navigator, and modal into 5 buckets:
   - **Navigation shell**: Bottom tabs (`createBottomTabNavigator` / Expo Router `<Tabs>`) <-> vertical rail
   - **Single-pane / forms / auth**: `FoldPaneConfiner` + `ResponsiveContentBody` width cap
   - **Two-column / `FlatList` grids / sticky bars**: portrait 1-column (`isTwoColumn`), dynamic `numColumns` with `key`, full-bleed sticky bottom bar
   - **Dual-pane / Canvas + Controls**: unified tree with stable refs (book, side-pane, tabletop)
   - **Overlays**: `<Modal>`, BottomSheet, Popover
3. **Verify**: Every flagged file from the audit script is mapped to a bucket.

### Phase 2 — Unlock Native Platforms & Bridges
1. Follow [references/native_platform_bridges.md](./references/native_platform_bridges.md):
   - **Expo `app.json`**: set `"orientation": "default"`, `"ios": { "supportsTablet": true }`.
   - **Android**: `resizeableActivity="true"` on `<application>` and `<activity>`, full `configChanges`, `windowSoftInputMode="adjustResize"`, remove `screenOrientation` locks, add `FoldGeometryModule.kt` + `FoldGeometryPackage.kt`.
   - **iOS / iPhone Duo**: 4 orientations in the iPhone array of `Info.plist` (not only `~ipad`), remove `UIRequiresFullScreen`, verify `UIScene`, set `TARGETED_DEVICE_FAMILY = "1,2"`, add **and register** `FoldGeometryModule.swift` + `FoldGeometryModule.m` in `project.pbxproj`.
2. **Verify**:
   ```bash
   plutil -lint ios/*/Info.plist
   grep -n "FoldGeometryModule" ios/*.xcodeproj/project.pbxproj
   ```

### Phase 3 — Install Core TypeScript Infrastructure
1. Copy [references/foldableCore.tsx](./references/foldableCore.tsx) into `src/core/foldable/foldableCore.tsx`. Zero external foldable dependencies.
2. Wrap the root app inside `<SafeAreaProvider>` -> `<FoldableProvider>` (passing `useSafeAreaInsets()` from a thin inner bridge component).
3. **Verify**: `npx tsc --noEmit`.

### Phase 4 — Refactor Navigation, Screens & Overlays
Apply the 8 recipes in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md):
1. Replace module-level `Dimensions.get('window'|'screen')`, `react-native-size-matters`, `wp()`/`hp()`, `Platform.isPad`, and hardcoded `/ 375` ratios with `useWindowDimensions()` and `useFoldable()`.
2. Upgrade React Navigation / Expo Router tab bars to switch cleanly into a vertical rail on Duo status strips and landscape screens (`>= 480`).
3. Wrap single-pane, settings, and auth screens in `<FoldPaneConfiner>` + `<ResponsiveContentBody>` (`440–720`).
4. Keep portrait tablets/unfolded foldables single-column (`isTwoColumn` requires `width > height && usableWidth >= 720`), key `<FlatList key={...} numColumns={...} />`, and keep sticky action bars full-bleed with centered inner content.
5. Keep dual-pane canvas + controls views in one stable component tree so videos, maps, and scroll state survive fold/unfold/rotation.
6. Quantize image decode dimensions with `FoldableMotion.quantizedCacheExtent`.
7. Cap `<Modal>` / BottomSheet widths (`440`/`480`), make bodies scrollable, and adapt tabletop modals above `separatingHorizontalFeature`.
8. **Verify**: `npx tsc --noEmit`.

### Phase 5 — Verify & Add Regression Tests
1. Copy [examples/foldableLayout.test.tsx](./examples/foldableLayout.test.tsx) into `src/core/foldable/__tests__/foldableLayout.test.tsx` (adjust import path) and run `npx jest`.
2. Re-run `audit_rn_foldable.sh .`.
3. Test on Android emulators (Resizable, Fold, Flip, Tablet API 36/37) via Extended Controls and iPhone Duo Simulator (Open / Close / Rotate / Fold / Split View).
4. **Look at every screen.** A clean build does not show that a layout is right. For each screen, dialog and sheet, take screenshots at each size in the matrix below (iPhone Duo and slab simulators, `adb shell wm size` on an Android emulator), then again with large text and with the keyboard open. Check: nothing across the crease, nothing under the side strip, backdrops reach the edges, no clipped text, lines not over about 80 characters. Compare portrait-phone screenshots with the original build.
5. Exercise state live: open a dialog in portrait and then rotate; scroll and then unfold; type and then rotate. Data must load once.

---

### Reviewing Work That Is Already Done

Screens that look right at rest hide the remaining defects, which are nearly all about **change while something is open**. Format both trees with the same formatter before diffing, so only real changes remain. Run the audit on the branch and on its base commit. Then rotate and fold with each sheet, menu, map, video and text field open. Confirm a suspected platform bug with a small probe before fixing it.

---

## Golden Architectural Rules

### MUST DO
- **Always use `useWindowDimensions()`** (never module-level `Dimensions.get('window')` inside `StyleSheet.create`).
- **Use `isSeparatingFeature`**: half-opened folds **or** flat physical hinges (Surface Duo).
- **Require >= 50% axis span** before treating a feature as a vertical or horizontal split, and skip confining when `usablePaneWidth < 240`.
- **Re-key `<FlatList>`** whenever `numColumns` changes (`key={`grid-${numColumns}`}`) to avoid React Native runtime crashes.
- **Deduplicate native fold events** in Kotlin/Swift and emit only discrete `hingeStatus` / layout region changes.
- **Keep portrait tablets & unfolded foldables single-column** (`width > height && usableWidth >= 720`).
- **Respect `AccessibilityInfo.isReduceMotionEnabled()`** via `FoldableMotion.useReducedMotion()`.
- **Flip logical `verticalBarEdge` (`leading`/`trailing`) in RTL** using `I18nManager.isRTL`.
- **Return one tree for every posture.** Two `return` branches with `children` in different places remount the whole navigator on rotation. Keep one parent `<View>` and give content, rail and bar stable `key`s.
- **Pass `supportedOrientations` to every `<Modal>`**; iOS otherwise presents it portrait-only on iPhones.
- **Treat edges as physical.** Hinge bounds and rail edges do not mirror in RTL, but `flexDirection: 'row'` and `left`/`right` styles do (`I18nManager.doLeftAndRightSwapInRTL`).

- **Recompute after a resize** whatever was measured before it: map region, overlay markers, anchors, snap points.

### MUST NOT DO
- **Never stream continuous `hinge.angle` over the JS bridge** (causes 60Hz bridge saturation & re-renders).
- **Never lock orientation to portrait** in `app.json`, `AndroidManifest.xml`, or `Info.plist`.
- **Never branch layout on `Platform.isPad` or hardcoded device model names**.
- **Never place interactive controls or text across a separating hinge**.
- **Never split a form, or a page with one group of content**, just because it is wide. Split dashboards, hero + list, calendar + events.
- **Never decide a dialog's or sheet's layout before opening it**: it can be rotated or folded while open.

---

## Device & Posture Reference Matrix

| Form Factor | Logical Size (approx.) | Feature / Safe Area |
|---|---|---|
| Flip cover / tiny split view | `340 × 420` | none |
| Slab iPhone / Android | `393 × 852` / `412 × 915` | `top: 59, bottom: 34` / none |
| Galaxy Z Flip (tabletop) | `412 × 915` | horizontal `fold`, `postureHalfOpened`, `y ≈ 457` |
| Galaxy Z Fold (book) | `740 × 840` | vertical `fold`, `postureHalfOpened`, `x ≈ 370` |
| Landscape foldable (Pixel Fold, Galaxy Z Fold8), half-opened | `880 × 660` | vertical `fold`, `postureHalfOpened`, `x ≈ 440` |
| Tri-fold (Galaxy Z TriFold), open | `1080 × 792` | none: tri-folds do not report `HALF_OPENED` |
| Surface Duo (flat spanned) | `700 × 840` | vertical `hinge`, `postureFlat`, `width: 20` |
| iPhone Duo outer portrait | `466 × 678` | `right: 85` (rail `bottomCenter`) |
| iPhone Duo outer landscape | `678 × 466` | `right: 85, bottom: 21` (rail + corner camera) |
| iPhone Duo inner portrait | `669 × 951` | `right: 85` (bottom bar, 1-column rule) |
| iPhone Duo inner landscape | `951 × 669` | vertical `fold` `(455, 0, 40, 669)`, `right: 85` |
| iPhone Duo Split View | `475 × 669` | asymmetric `right: 84` or `left: 84` |
| Slab iPhone landscape | `852 × 393` | symmetric `left/right: 59, bottom: 21` |
| iPad / Android tablet / DeX | `1024 × 1366` / `1280 × 800` | none (`isLargeScreen == true` at `>= 1200`) |

---

## Installing in Another Project

This skill is self-contained: copy the `react-native-foldable-optimization` folder into your project's `.agents/skills/` or `.claude/skills/` directory (project-scoped, recommended for team sharing), or into your agent's global skills directory. For alternative installation methods, refer to the repository's README.
