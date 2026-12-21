# iOS Layout Migration Patterns (Before -> After)

SwiftUI-first recipes with concise UIKit equivalents. All snippets use `FoldableCore.swift` with zero third-party dependencies.

---

## 1. App Root Wiring & Removing `UIScreen.main`

```swift
// ❌ BEFORE: portrait-locked AppDelegate and deprecated UIScreen.main
let screenWidth = UIScreen.main.bounds.width

// ✅ AFTER: physical-screen orientation policy + FoldableRootView
@main
struct MyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            FoldableRootView {
                RootNavigationView()
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        FoldableOrientationPolicy.supportedOrientations(for: window?.windowScene)
    }
}
```

---

## 2. Adaptive Navigation Shell (`TabView` <-> Vertical Rail)

| Posture | Chrome | Placement |
|---|---|---|
| iPhone Duo outer portrait (`466×678`) | Vertical rail | Inside right `85pt` status-bar column, `.bottom` |
| iPhone Duo outer landscape (`678×466`) | Vertical rail | Inside status-bar column, `.bottom`, padded clear of corner camera |
| iPhone Duo inner landscape (`951×669`) | Vertical rail | Inside status-bar column, `.bottom` |
| iPhone Duo inner unfolded portrait (`669×951`) | Bottom tab bar | Confined clear of hinge & `85pt` status strip |
| Slab iPhone landscape (`852×393`) | Vertical rail | Camera-free edge (opposite `cameraEdge`), centered |

```swift
GeometryReader { proxy in
    let isLTR = layoutDirection == .leftToRight
    let insets = proxy.safeAreaInsets
    let railEdge = FoldableBreakpoints.navigationRailEdge(
        for: proxy.size,
        leftInset: isLTR ? insets.leading : insets.trailing, // rail edges are physical
        rightInset: isLTR ? insets.trailing : insets.leading,
        preferredEdge: foldGeometry.verticalBarEdge(for: layoutDirection),
        hasFold: foldGeometry.hasFold,
        cameraEdge: foldGeometry.cameraEdge
    )
    let railIsLeading = (railEdge == .left) == isLTR
    let sideInset = railIsLeading ? insets.leading : insets.trailing

    // One `MainContent` for both states. An `if` with the content in each branch
    // gives it two identities, and every rotation resets navigation and scroll.
    MainContent(selection: $selection)
        .safeAreaPadding(
            railIsLeading ? .leading : .trailing,
            railEdge == nil ? 0 : max(0, railWidth - sideInset)
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if railEdge == nil { BottomTabBar(selection: $selection) }
        }
        .overlay(alignment: railIsLeading ? .bottomLeading : .bottomTrailing) {
            if railEdge != nil {
                AdaptiveRailView(selection: $selection)
                    .frame(width: max(railWidth, sideInset))
                    .ignoresSafeArea(edges: .horizontal)
            }
        }
}
```

- The rail is reported as safe area, not as a narrower frame, so backgrounds with `.ignoresSafeArea()` still run under it.
- Put the rail items in a `ScrollView`: five tabs do not fit a 390pt-high landscape phone at large Dynamic Type sizes.
- With a system `TabView`, keep it mounted in both states and hide its bar (`.toolbar(.hidden, for: .tabBar)`) while the rail shows.
- **UIKit**: Prefer `UISplitViewController(style: .doubleColumn)` for master/detail or toggle a side rail container using `FoldableBreakpoints.navigationRailEdge(...)`.

---

## 3. Single-Pane, Forms & Auth Views

```swift
FoldPaneConfiner {
    ResponsiveContentBody(maxWidth: FoldableBreakpoints.maxReadingWidth) { availableHeight in
        let isCompactHeight = FoldableBreakpoints.heightClass(of: availableHeight) == .compact
        VStack(spacing: isCompactHeight ? 12 : 20) {
            BrandHeader(height: isCompactHeight ? 56 : 72)
            FormFields()
        }
        .padding(.horizontal, 24)
    }
}
```

---

## 4. Portrait 1-Column Rule, Adaptive `LazyVGrid` & Full-Bleed Sticky Action Bars

```swift
GeometryReader { proxy in
    let twoColumns = FoldableBreakpoints.isTwoColumn(
        proxy.size,
        horizontalInset: proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
    )
    let cap = twoColumns ? FoldableBreakpoints.maxContentWidth : FoldableBreakpoints.maxReadingWidth
    let contentWidth = min(proxy.size.width, cap)
    let columnCount = contentWidth >= 660 ? 3 : (contentWidth < 300 ? 1 : 2)
    let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: columnCount)

    ScrollView {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(items) { item in ItemCard(item: item) }
        }
        .frame(maxWidth: cap)
        .frame(maxWidth: .infinity)
    }
}
```

For sticky bottom bars, apply `.background(barColor.ignoresSafeArea(edges: .bottom))` full-bleed and center the CTA inside `.frame(maxWidth: cap)`.

---

## 5. Unified Dual-Pane Canvas + Controls (Preserving Identity)

Keep canvas and controls mounted inside one `ZStack` / `GeometryReader` so players, maps, and scroll offsets survive fold/unfold/rotation:

```swift
GeometryReader { proxy in
    let horizontalHinge = foldGeometry.separatingHorizontalFeature(in: proxy.size)
    let verticalHinge = foldGeometry.separatingVerticalFeature(in: proxy.size)
    let sidePane = FoldableBreakpoints.isSidePane(proxy.size) && horizontalHinge == nil
    let controlsWidth = sidePane ? (verticalHinge?.rect.minX ?? proxy.size.width * 0.44) : proxy.size.width
    let canvasX = sidePane ? (verticalHinge?.rect.maxX ?? controlsWidth) : 0

    ZStack(alignment: .topLeading) {
        VideoCanvas()
            .frame(
                width: proxy.size.width - canvasX,
                height: horizontalHinge?.rect.minY ?? proxy.size.height
            )
            .offset(x: canvasX)

        ControlsPane()
            .frame(
                width: controlsWidth,
                height: horizontalHinge.map { max(0, proxy.size.height - $0.rect.maxY) }
            )
            .offset(y: horizontalHinge?.rect.maxY ?? 0)
    }
    // Hinge rects and `offset(x:)` are physical, `.topLeading` is not. Set
    // `layoutDirection` back to the real value inside the panes for RTL apps.
    .environment(\.layoutDirection, .leftToRight)
    .animation(reduceMotion ? nil : .easeOut(duration: FoldableMotion.layoutDuration), value: proxy.size)
}
```

- **UIKit**: Attach `FoldablePaneLayoutHelper` to your root view and call `helper.update(in: view, geometry: monitor.geometry)` in `viewDidLayoutSubviews()`.

---

## 6. Bounded Scaling & Quantized Image Downsampling

```swift
@Environment(\.displayScale) private var displayScale

let scale = FoldableBreakpoints.scale(for: proxy.size)
let targetPx = FoldableMotion.quantizedCacheExtent(
    logicalSize: cardWidth,
    scale: displayScale,
    step: 64
)
```

Pass `targetPx` as `kCGImageSourceThumbnailMaxPixelSize` when downsampling images so continuous window resizing does not thrash image caches.

---

## 7. Sheets, Popovers & Tabletop Modals

- **Sheets & modals**: cap content width (`FoldableBreakpoints.maxDialogWidth = 440`, `maxBottomSheetWidth = 480`), wrap bodies in `ScrollView`, and avoid `.presentationDetents` that clip short landscape viewports (`678×466`).
- **Rotating while open**: check each sheet by presenting it in portrait and then rotating and folding. Layout chosen from the size at presentation time is stale afterwards; read `GeometryReader` inside the sheet.
- **Popovers**: always attach `sourceView`/`sourceRect` (UIKit) or `.popover(isPresented:)` (SwiftUI) and avoid overlapping a separating vertical hinge.
- **Tabletop modals**: when `foldGeometry.separatingHorizontalFeature(in: proxy.size)` is non-nil, place the hero visual above `hinge.rect.minY` and dismiss/action controls below `hinge.rect.maxY`.
