---
name: ios-foldable-optimization
description: >-
  Audits, migrates, and optimizes native iOS apps (SwiftUI and UIKit) for
  foldable and large-screen Apple devices (iPhone Duo/Fold, iPad, Split View,
  Stage Manager, and iPhone Mirroring). Use when adapting an Xcode/Swift project
  for iPhone Duo, adopting iOS 27.1+ UIHingeInteraction, reservedRegions, and
  verticalBarEdge, migrating to UIScene, removing deprecated UIScreen.main, or
  building adaptive TabView/NavigationSplitView and hinge-safe layouts.
---

# iOS Foldable & Large-Screen Optimization

End-to-end migration workflow to audit any native iOS app (SwiftUI or UIKit), unlock `Info.plist` / `UIScene` / `project.pbxproj` multi-window and iPhone Duo support, install zero-dependency Swift core primitives, and refactor layouts without breaking slab iPhones or iPads.

## Resource Guide

| Resource | Purpose | Load / Run When |
|---|---|---|
| [scripts/audit_ios_foldable.sh](./scripts/audit_ios_foldable.sh) | 10-point scanner for `Info.plist`, `project.pbxproj`, `UIScreen.main`, orientation locks, hinge APIs, navigation, sheets/popovers, image sizing, motion, and tests | Phase 1 & Phase 5 |
| [references/xcode_and_plist_setup.md](./references/xcode_and_plist_setup.md) | `Info.plist`, `UIApplicationSceneManifest`, `TARGETED_DEVICE_FAMILY`, `project.pbxproj` registration, simulator & App Store Connect assets | Phase 2 |
| [references/FoldableCore.swift](./references/FoldableCore.swift) | Zero-dependency SwiftUI + UIKit core: `FoldGeometry`, `FoldGeometryMonitor`, `FoldableBreakpoints`, `FoldableOrientationPolicy`, `FoldableMotion`, `FoldableRootView`, `FoldPaneConfiner`, `ResponsiveContentBody`, `FoldablePaneLayoutHelper` | Phase 3 |
| [references/layout_migration_patterns.md](./references/layout_migration_patterns.md) | 7 Before/After recipes (SwiftUI + UIKit): root wiring, nav shell, single-pane/auth, two-column/grids/sticky bars, dual-pane/tabletop, scaling/images, sheets/popovers | Phase 4 |
| [examples/FoldableLayoutTestsTemplate.swift](./examples/FoldableLayoutTestsTemplate.swift) | Runnable `XCTest` suite covering canonical iPhone Duo/Slab/Split View/iPad matrix, RTL edge flips, occlusions, orientation policy, and pane confinement | Phase 5 |

---

Paths below use `.agents/skills/`; use `.claude/skills/` or wherever this skill is installed.

## Migration Workflow

### Phase 0 — Agree on the Target
1. Read the project's own instructions first. If they restrict tests, commits or generated files, follow them, and list the tests you would add instead.
2. Default goal: **portrait phones keep their look, everything else adapts.** Get there with changes that do nothing at portrait phone sizes, never by keeping a portrait lock "to protect the UI".

### Phase 1 — Audit & Classify Screens
1. Run the diagnostic script from the target project root:
   ```bash
   bash .agents/skills/ios-foldable-optimization/scripts/audit_ios_foldable.sh .
   ```
2. Inventory every SwiftUI `View` and UIKit `UIViewController` into 5 buckets:
   - **Navigation shell**: `TabView` / `UITabBarController` <-> Duo `85pt` status-strip rail / `NavigationSplitView` / `UISplitViewController`
   - **Single-pane / forms / auth**: `FoldPaneConfiner` + `ResponsiveContentBody` width cap
   - **Two-column / grids / sticky bars**: portrait 1-column (`isTwoColumn`), landscape 2-column, full-bleed sticky bottom bar
   - **Dual-pane / Canvas + Controls**: unified `GeometryReader` + `ZStack` (book, side-pane, tabletop)
   - **Overlays**: `.sheet` / `.popover` / `.fullScreenCover` / `UIPopoverPresentationController`
3. **Verify**: Every flagged file from the audit script is mapped to a bucket.

### Phase 2 — Unlock Xcode, `Info.plist` & `UIScene`
1. Follow [references/xcode_and_plist_setup.md](./references/xcode_and_plist_setup.md):
   - Add all 4 orientations to `UISupportedInterfaceOrientations` (the array iPhones read; `~ipad` is separate).
   - Remove `<key>UIRequiresFullScreen</key><true/>`.
   - Ensure `UIApplicationSceneManifest` points to `SceneDelegate.swift` (`UIScene` lifecycle).
   - Set `TARGETED_DEVICE_FAMILY = "1,2";` across Debug/Release/Profile.
   - Replace deprecated `UIScreen.main` with `windowScene.screen` or `GeometryReader`.
2. **Verify**:
   ```bash
   plutil -lint */Info.plist
   grep -n "TARGETED_DEVICE_FAMILY" *.xcodeproj/project.pbxproj
   ```

### Phase 3 — Install Core Swift Infrastructure
1. Copy [references/FoldableCore.swift](./references/FoldableCore.swift) into your app target **and register it in `project.pbxproj`** (`PBXBuildFile`, `PBXFileReference`, `PBXGroup`, `PBXSourcesBuildPhase`).
2. Wire `FoldableOrientationPolicy.supportedOrientations(for:)` in `AppDelegate` and wrap the root SwiftUI scene in `FoldableRootView`.
3. **Verify**:
   ```bash
   grep -n "FoldableCore" *.xcodeproj/project.pbxproj
   ```

### Phase 4 — Refactor Navigation, Views & Overlays
Apply the 8 recipes in [references/layout_migration_patterns.md](./references/layout_migration_patterns.md):
1. Replace `UIScreen.main.bounds`, `UIDevice.current.orientation`, and `userInterfaceIdiom == .pad` layout branches with `GeometryReader` / `FoldableBreakpoints`.
2. Upgrade `TabView` / `UITabBarController` to handle iPhone Duo `85pt` side status-strip vertical rails (clear of corner camera occlusions) and slab landscape camera-free rails.
3. Wrap single-pane, settings, and auth views in `FoldPaneConfiner` + `ResponsiveContentBody` (`440–720pt`).
4. Apply the portrait 1-column rule (`isTwoColumn` requires `width > height && usableWidth >= 720`), adaptive `LazyVGrid`, and full-bleed sticky action bars.
5. Keep dual-pane canvas + controls views in a single SwiftUI identity hierarchy (`ZStack` + positioning) so players, maps, and scroll state survive fold/unfold/rotation; use `FoldablePaneLayoutHelper` for UIKit `UILayoutGuide` constraints.
6. Quantize thumbnail/render dimensions with `FoldableMotion.quantizedCacheExtent`.
7. Cap sheets/modals (`440`/`480pt`), make bodies scrollable, and adapt tabletop modals above `separatingHorizontalFeature`.

### Phase 5 — Verify & Add Regression Tests
1. Copy [examples/FoldableLayoutTestsTemplate.swift](./examples/FoldableLayoutTestsTemplate.swift) into your `*Tests/` target and run unit/UI tests via Xcode or `xcodebuild test`.
2. Re-run `audit_ios_foldable.sh .`.
3. Test on **iPhone Duo Simulator** (Open / Close / Rotate / Fold / Split View dragging Home Indicator to either side), **iOS Resizable Simulator**, and **iPhone Mirroring**.
4. **Look at every screen.** A clean build does not show that a layout is right. For each screen, dialog and sheet, take screenshots at each size in the matrix below (iPhone Duo and slab simulators, `xcrun simctl io <id> screenshot`), then again with large text and with the keyboard open. Check: nothing across the crease, nothing under the side strip, backdrops reach the edges, no clipped text, lines not over about 80 characters. Compare portrait-phone screenshots with the original build.
5. Exercise state live: open a dialog in portrait and then rotate; scroll and then unfold; type and then rotate. Data must load once.

---

### Reviewing Work That Is Already Done

Screens that look right at rest hide the remaining defects, which are nearly all about **change while something is open**. Format both trees with the same formatter before diffing, so only real changes remain. Run the audit on the branch and on its base commit. Then rotate and fold with each sheet, menu, map, video and text field open. Confirm a suspected platform bug with a small probe before fixing it.

---

## Golden Architectural Rules

### MUST DO
- **Guard iOS 27.1+ APIs** (`UIHingeInteraction`, `reservedRegions`, `verticalBarEdge`) with `#if compiler(>=6.4)` and `if #available(iOS 27.1, *)`.
- **Emit only discrete `hinge.status` changes** (`guard status != self.hingeStatus else { return }`) and deduplicate `lastPayload`.
- **Assign `observerView = observer` before `view.addSubview(observer)`** and set `observer.onLayout` **after** `addSubview` and hinge/trait registration so synchronous UIKit callbacks cannot recurse.
- **Filter centered occlusions** within `15%` of horizontal center (`abs(frame.midX - bounds.midX) <= bounds.width * 0.15`) so a centered Dynamic Island or notch is never treated as a side strip.
- **Separate slab iPhones from iPhone Duo** using `shortestSide < 450 || (longestSide / shortestSide) > 1.7`.
- **Keep portrait iPads & unfolded foldables single-column** (`width > height && usableWidth >= 720`).
- **Drive orientation policy from physical `windowScene.screen.bounds`**, never window size, so Split View / Stage Manager never locks rotation.
- **Respect `accessibilityReduceMotion` / `UIAccessibility.isReduceMotionEnabled`**.
- **Keep one view identity across postures.** `if wide { Rail { Content() } } else { Tabs { Content() } }` gives `Content` two identities, and every rotation resets navigation and scroll. Swap only the chrome around it.
- **Treat edges as physical.** Hinge rects, rail edges and side strips do not mirror in RTL, but `.leading`/`.trailing`, `safeAreaInsets.leading` and `leadingAnchor` do. Convert with `layoutDirection`, or use `leftAnchor`/`rightAnchor`.
- **Recompute after a resize** whatever was measured before it: map region, overlay markers, anchors, stored heights.
- **Prefer an even number of grid columns** on the inner display, so no column sits on the fold.
- **Fill the iPhone orientation array**, not only `UISupportedInterfaceOrientations~ipad`.

### MUST NOT DO
- **Never stream continuous `hinge.angle`** (causes ~60Hz SwiftUI/UIKit layout thrashing).
- **Never use `UIScreen.main` or `UIDevice.current.userInterfaceIdiom`** to decide layout columns or chrome.
- **Never set `UIRequiresFullScreen = true`**.
- **Never skip registering `FoldableCore.swift` in `project.pbxproj`** (disk-only Swift files will not compile in Xcode).
- **Never split a form, or a page with one group of content**, just because it is wide. Split dashboards, hero + list, calendar + events.
- **Never decide a dialog's or sheet's layout before opening it**: it can be rotated or folded while open.

---

## Device & Posture Reference Matrix

| Form Factor | Logical Size (approx. pt) | Geometry / Safe Area |
|---|---|---|
| Slab iPhone / iPhone Pro | `393 × 852` / `402 × 874` | `top: 59–62, bottom: 34` |
| Slab iPhone Pro Max | `440 × 956` | `top: 62, bottom: 34` |
| iPhone Duo outer portrait | `466 × 678` | `right: 85` (status strip -> rail `bottomCenter`) |
| iPhone Duo outer landscape | `678 × 466` | `right: 85, bottom: 21` (status strip + corner camera) |
| iPhone Duo inner portrait | `669 × 951` | `right: 85` (bottom bar, 1-column rule) |
| iPhone Duo inner landscape | `951 × 669` | division `(455, 0, 40, 669)`, `right: 85` (`isTwoColumn == true`) |
| iPhone Duo Split View | `475 × 669` | asymmetric `right: 84` or `left: 84` |
| Slab iPhone landscape | `852 × 393` | symmetric `left/right: 59, bottom: 21` (rail opposite camera) |
| iPad Pro 13" portrait | `1032 × 1376` | none (1-column rule applies) |
| iPad landscape / Stage Manager | `1376 × 1032` | none (`isTwoColumn == true`, `isLargeScreen == true` at `>= 1200`) |

---

## Installing in Another Project

This skill is self-contained: copy the `ios-foldable-optimization` folder into your project's `.agents/skills/` or `.claude/skills/` directory (project-scoped, recommended for team sharing), or into your agent's global skills directory. For alternative installation methods, refer to the repository's README.
