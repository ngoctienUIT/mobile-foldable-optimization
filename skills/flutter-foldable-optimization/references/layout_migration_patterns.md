# Layout Migration Patterns (Before -> After)

Use these patterns when migrating a Flutter app built only for slab phones. Every example uses only `flutter/widgets.dart`, `flutter/material.dart`, `flutter/services.dart`, and `foldable_core.dart`.

---

## 1. App Root Wiring & Legacy Screen Helpers (`main.dart` / `app.dart`)

```dart
// ❌ BEFORE: locked portrait, no edge-to-edge, no iOS fold bridge
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  runApp(const MyApp());
}

// ✅ AFTER: dynamic orientation policy + edge-to-edge + iOS DisplayFeature bridge
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FoldableOrientationPolicy.applyForCurrentDisplay();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const MyApp());
}

// Inside your root StatefulWidget hosting MaterialApp / MaterialApp.router:
(Size, double, EdgeInsets, EdgeInsets)? _lastLayoutMetrics;

builder: (BuildContext context, Widget? child) {
  final Size size = MediaQuery.sizeOf(context);
  final double dpr = MediaQuery.devicePixelRatioOf(context);
  final EdgeInsets padding = MediaQuery.paddingOf(context);
  final EdgeInsets viewPadding = MediaQuery.viewPaddingOf(context);
  final (Size, double, EdgeInsets, EdgeInsets) metrics = (
    size,
    dpr,
    padding,
    viewPadding,
  );
  if (_lastLayoutMetrics != metrics) {
    _lastLayoutMetrics = metrics;
    // Deduplicate orientation updates and ignore keyboard viewInsets ticks.
    FoldableOrientationPolicy.applyForView(View.of(context));
  }
  return FoldBridgeScope(child: child!);
}
```

If migrating a codebase with a legacy static `AppScreens` / `wp()` / `hp()` helper:
- Never use `late MediaQueryData mediaQuery;` (crashes if read before the first build). Provide a fallback getter that reads `PlatformDispatcher.instance.views`.
- Sync `AppScreens.mediaQuery = mediaQuery;` inside the `if (_lastMediaQuery != mediaQuery)` guard above during transition, while replacing call sites with `context.windowSize`, `context.referenceMobileWidth`, and `LayoutBuilder`.
- **Forbidden layout triggers**: never branch layout on `OrientationBuilder`, `MediaQuery.orientationOf(context)`, `Platform.isIOS` / `isTablet`, or hardcoded thresholds like `height > 770`, `height > 800`, or `width / 393`.

---

## 2. Adaptive Navigation Shell (`BottomNavigationBar` <-> `NavigationRail`)

| Device & Posture | Bar vs. Rail | Edge / Width / Alignment |
|---|---|---|
| iPhone Duo outer portrait (`466×678`, side status strip) | Vertical `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter` |
| iPhone Duo outer landscape (`678×466`, side status strip + corner camera) | Vertical `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of corner camera (`railTopInset`/`railBottomInset`) |
| iPhone Duo inner landscape (`951×669`, side status strip) | Vertical `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter`, padded clear of active occlusions |
| iPhone Duo inner unfolded portrait (`669×951`, side status strip) | Horizontal `BottomNavigationBar` | `FoldPaneConfiner` -> `SafeArea(top: false, bottom: false)` -> `Alignment.bottomCenter` (clear of hinge & `85dp` status strip) |
| Slab iPhone portrait (`393×852`) | Horizontal `BottomNavigationBar` | `FoldPaneConfiner` -> `SafeArea(top: false, bottom: false)` -> `Alignment.bottomCenter` |
| Slab iPhone landscape (`852×393`) | Vertical `NavigationRail` | Camera-free side (`cameraCutoutEdge` opposite), `Alignment.center` |
| Compact Android landscape (`640×360`, `width >= 480`) | Vertical `NavigationRail` | Trailing edge (or camera-free side), `Alignment.center` |

```dart
// ✅ AFTER: use granular sizeOf/paddingOf in shell, isolate MediaQuery.of(ctx).copyWith
//    inside a thin Builder around navigationShell so keyboard animations never rebuild nav chrome.
final Size windowSize = MediaQuery.sizeOf(context);
final EdgeInsets padding = MediaQuery.paddingOf(context);
final NavigationRailEdge? railEdge = context.navigationRailEdge;
final bool usesRail = railEdge != null;
final bool railOnLeft = railEdge == NavigationRailEdge.left;

final NavigationRailEdge? cameraEdge = context.cameraCutoutEdge;
final bool isSymmetricCutout =
    context.foldGeometry?.verticalBarEdge == null &&
    (cameraEdge == null || cameraEdge == railEdge) &&
    FoldableBreakpoints.isSymmetricHorizontalCutout(
      leftInset: padding.left,
      rightInset: padding.right,
    );
final double edgeSideInset = railOnLeft ? padding.left : padding.right;

final double railEdgeOffset = (usesRail && isSymmetricCutout) ? edgeSideInset : 0;
final double railWidth = (usesRail && isSymmetricCutout)
    ? FoldableBreakpoints.navigationRailWidth
    : math.max(FoldableBreakpoints.navigationRailWidth, edgeSideInset);
final double reservedRailSpace = railEdgeOffset + railWidth;

final FoldGeometry? foldGeometry = context.foldGeometry;
final bool usesStatusStripRail = usesRail &&
    FoldableBreakpoints.usesStatusStripRailOf(
      windowSize,
      leftInset: padding.left,
      rightInset: padding.right,
      preferredEdge: foldGeometry?.verticalBarEdgeFor(
        Directionality.maybeOf(context) ?? TextDirection.ltr,
      ),
      hasFold: context.hasFold,
    );

double railTopInset = padding.top;
double railBottomInset = padding.bottom;
bool hasVerticalOcclusion = false;
if (usesRail) {
  if (usesStatusStripRail && context.isCompactHeight) {
    if (railOnLeft) {
      railTopInset = math.max(railTopInset, edgeSideInset);
    } else {
      railBottomInset = math.max(railBottomInset, edgeSideInset);
    }
  }
  if (foldGeometry != null) {
    final double railLeft = railOnLeft
        ? railEdgeOffset
        : windowSize.width - railEdgeOffset - railWidth;
    final double railRight = railLeft + railWidth;
    for (final FoldRegion region in foldGeometry.regions) {
      if (region.isDivision || !region.isUsable) continue;
      if (region.rect.right <= railLeft || region.rect.left >= railRight) continue;
      hasVerticalOcclusion = true;
      if (region.rect.center.dy < windowSize.height / 2) {
        railTopInset = math.max(railTopInset, region.rect.bottom);
      } else {
        railBottomInset = math.max(
          railBottomInset,
          windowSize.height - region.rect.top,
        );
      }
    }
  }
  if (!usesStatusStripRail &&
      !hasVerticalOcclusion &&
      context.navigationRailAlignment == Alignment.center) {
    final double symmetricVertical = math.max(railTopInset, railBottomInset);
    railTopInset = symmetricVertical;
    railBottomInset = symmetricVertical;
  }
}

// 1) Update BOTH padding and viewPadding inside a thin Builder so only the branch
//    sees keyboard viewInsets ticks while NavigationRail/BottomBar stay idle.
final Widget content = Builder(
  builder: (BuildContext ctx) {
    final MediaQueryData mq = MediaQuery.of(ctx);
    final MediaQueryData contentMq = usesRail
        ? mq.copyWith(
            padding: mq.padding.copyWith(
              bottom: mq.padding.bottom,
              left: railOnLeft ? math.max(mq.padding.left, reservedRailSpace) : mq.padding.left,
              right: railOnLeft ? mq.padding.right : math.max(mq.padding.right, reservedRailSpace),
            ),
            viewPadding: mq.viewPadding.copyWith(
              left: railOnLeft
                  ? math.max(mq.viewPadding.left, reservedRailSpace)
                  : mq.viewPadding.left,
              right: railOnLeft
                  ? mq.viewPadding.right
                  : math.max(mq.viewPadding.right, reservedRailSpace),
            ),
          )
        : mq.copyWith(
            padding: mq.padding.copyWith(bottom: math.max(mq.padding.bottom, 85)),
          );
    return MediaQuery(data: contentMq, child: navigationShell);
  },
);

// 2) Render rail or confined bottom bar with stable keys.
final Widget chrome = usesRail
    ? KeyedSubtree(
        key: ValueKey<String>(railOnLeft ? 'nav-rail-left' : 'nav-rail-right'),
        child: Align(
          alignment: railOnLeft ? Alignment.centerLeft : Alignment.centerRight,
          child: AnimatedPadding(
            duration: FoldableMotion.durationOf(context),
            curve: FoldableMotion.layoutCurve,
            padding: EdgeInsets.only(
              left: railOnLeft ? railEdgeOffset : 0,
              right: railOnLeft ? 0 : railEdgeOffset,
              top: railTopInset,
              bottom: railBottomInset,
            ),
            child: RepaintBoundary(
              child: MyNavigationRail(
                width: railWidth,
                alignment: context.navigationRailAlignment, // bottomCenter on Duo, center on slab
              ),
            ),
          ),
        ),
      )
    : KeyedSubtree(
        key: const ValueKey<String>('nav-bottom-bar'),
        child: FoldPaneConfiner(
          child: SafeArea(
            top: false,
            bottom: false,
            child: Align(
              alignment: Platform.isIOS ? Alignment.bottomCenter : const Alignment(0.0, 0.98),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: FoldableBreakpoints.maxNavigationBarWidth,
                ),
                child: RepaintBoundary(child: MyBottomBar()),
              ),
            ),
          ),
        ),
      );

// 3) Wrap chrome swap in AnimatedSwitcher (bypass when reduceMotion is on) inside a
//    Scaffold(resizeToAvoidBottomInset: false, body: Stack(...)).
final bool reduceMotion = FoldableMotion.reduceMotionOf(context);
final Widget animatedChrome = reduceMotion
    ? chrome
    : AnimatedSwitcher(
        duration: FoldableMotion.chromeDuration,
        switchInCurve: FoldableMotion.switchInCurve,
        switchOutCurve: FoldableMotion.switchOutCurve,
        layoutBuilder: (Widget? currentChild, List<Widget> previousChildren) {
          return Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: <Widget>[
              ...previousChildren,
              if (currentChild != null) currentChild,
            ],
          );
        },
        transitionBuilder: (Widget child, Animation<double> animation) {
          final Offset begin = switch (child.key) {
            const ValueKey<String>('nav-rail-left') => const Offset(-0.35, 0),
            const ValueKey<String>('nav-rail-right') => const Offset(0.35, 0),
            _ => const Offset(0, 0.35),
          };
          return IgnorePointer(
            ignoring: animation.status == AnimationStatus.reverse,
            child: FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(begin: begin, end: Offset.zero)
                    .animate(animation),
                child: child,
              ),
            ),
          );
        },
        child: chrome,
      );
```

---

## 3. Single-Pane, Reading, Lists & Auth Screens

### Standard Single-Pane (Settings, Reading, Detail)

```dart
Scaffold(
  appBar: AppBar(title: const Text('Settings')),
  body: FoldPaneConfiner(
    child: SafeArea(
      child: ResponsiveContentBody(
        maxWidth: FoldableBreakpoints.maxListWidth, // 560 reading, 640 lists, 720 wide
        builder: (BuildContext context, double availableHeight) {
          final double horizontal =
              context.isCompactWidth ? 16 : 24;
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontal),
            child: Column(children: <Widget>[/* ... */]),
          );
        },
      ),
    ),
  ),
  bottomNavigationBar: FoldPaneConfiner(child: MyActionBar()),
);
```

### Auth / Form Screens (Compact Landscape & Flip Cover Safe)

```dart
// Adaptive spacing & logo height so forms stay usable on 678×466 and 340×420.
double authLogoHeightOf(BuildContext context) {
  if (context.isCompactHeight) return 56;
  if (context.isExpandedHeight) return 80;
  return 68;
}

double authTopGapOf(WindowHeightClass heightClass) {
  return switch (heightClass) {
    WindowHeightClass.compact => 16,
    WindowHeightClass.medium => 32,
    WindowHeightClass.expanded => 48,
  };
}

// Body: FoldPaneConfiner -> SafeArea(top: false) -> LayoutBuilder ->
//       SingleChildScrollView -> ConstrainedBox(minHeight) -> Center ->
//       ConstrainedBox(maxWidth: 440) -> child.
// Bottom action link: FoldPaneConfiner -> SafeArea(top: false) ->
//       Center(heightFactor: 1, child: ConstrainedBox(maxWidth: 440, child: child)).
```

### Edge-to-Edge Lists & Horizontal Chip Bars

Use `FoldableBreakpoints.centeredInsetOf(constraints.maxWidth, cap: FoldableBreakpoints.maxContentWidth)` so the scroll viewport extends edge-to-edge (smooth trackpad/touch scrolling in the gutters) while content aligns to a readable centered column.

---

## 4. Two-Column Portrait Rule, Responsive Grids & Full-Bleed Sticky Action Bars

### Portrait Tablet / Unfolded Rule (`context.isTwoColumn`)

Keep portrait tablets, iPads, and unfolded foldables (`669×951`, `740×840`, `1024×1366`) as **one centered column** (`maxReadingWidth = 560`). Switch to **two columns** only in landscape when usable width (minus `safePadding.horizontal`) is `>= 720dp`:

```dart
final bool twoColumns = FoldableBreakpoints.isTwoColumnOf(
  Size(constraints.maxWidth, viewportHeight),
  horizontalInset: safePadding.horizontal,
);
final double contentWidth = twoColumns
    ? FoldableBreakpoints.maxPaneWidth * 2 + FoldableBreakpoints.paneGap
    : FoldableBreakpoints.maxReadingWidth;
```

### Adaptive Metric / Card Grid

Derive column count from the bounded `contentWidth` and wrap mode changes in `AdaptiveLayoutTransition` so state survives resizes:

```dart
final double contentWidth = math.max(
  0,
  math.min(
    constraints.maxWidth - horizontalInset * 2,
    FoldableBreakpoints.maxContentWidth,
  ),
);
final int tilesPerRow = contentWidth >= 660
    ? 3
    : contentWidth < 300
        ? 1
        : 2;

return AdaptiveLayoutTransition(
  layoutKey: tilesPerRow,
  child: Column(children: buildTileRows(tiles, tilesPerRow)),
);
```

### Full-Bleed Sticky Bottom Action Bar

Wrap `bottomNavigationBar` in `FoldPaneConfiner`, paint the bar background full-bleed across the pane, and center the CTA inside a matching `maxWidth`:

```dart
bottomNavigationBar: FoldPaneConfiner(
  child: LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      final bool twoColumns = FoldableBreakpoints.isTwoColumnOf(
        Size(constraints.maxWidth, viewportHeight),
        horizontalInset: MediaQuery.paddingOf(context).horizontal,
      );
      final double maxBarWidth = twoColumns
          ? FoldableBreakpoints.maxContentWidth
          : FoldableBreakpoints.maxReadingWidth;
      return Container(
        decoration: const BoxDecoration(
          color: barColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              twoColumns || !context.isCompactWidth ? 24 : 16,
              16,
              twoColumns || !context.isCompactWidth ? 24 : 16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBarWidth),
                child: actionColumn,
              ),
            ),
          ),
        ),
      );
    },
  ),
),
```

If the body scrolls behind the bar (`extendBody: true`), wrap the bar in `NotificationListener<SizeChangedLayoutNotification>` + `SizeChangedLayoutNotifier` and feed the measured height as the body's bottom scroll padding.

---

## 5. Unified Dual-Pane Canvas + Controls (Book, Tabletop, Side-Pane)

Keep a **single widget tree** (`LayoutBuilder` -> `Stack` -> `AnimatedPositioned`) so stateful children (maps, video players, scrollables) never lose state when folding, unfolding, or rotating. Resolve geometry in this exact priority order:

1. **Tabletop** (`final DisplayFeature? tabletopHinge = context.separatingHorizontalFeature;`):
   - Visual pane occupies top (`0 .. mapHeight`).
   - Controls pane occupies bottom (`mapHeight .. windowHeight`), clamped to `0.22..0.62` of `windowHeight`, with scoped `MediaQuery`:
     ```dart
     controlsMq = mq.copyWith(
       size: Size(mq.size.width, safeControlsHeight),
       padding: mq.padding.copyWith(top: 0),
       viewPadding: mq.viewPadding.copyWith(top: 0),
     );
     ```
   - **Critical guard**: guard any side-pane width clamping with `context.separatingHorizontalFeature == null` so a wide tabletop bottom pane is never squeezed to `300dp`.
   - **Performance**: resolve geometry using granular `sizeOf` / `paddingOf` / `displayFeaturesOf` and isolate `MediaQuery.of(ctx).copyWith(...)` inside a thin `Builder` wrapping the controls pane so keyboard animations never rebuild the outer `Stack` or canvas.

2. **Side-pane + vertical separating hinge** (`useSidePane && hinge != null`):
   - Controls pane occupies the left side up to `hinge.bounds.left` (when `hingeLeft >= minControlPaneWidth && rightUsableWidth >= 200`), stripping right padding and filtering `displayFeatures` with `FoldPaneConfiner.remainingFeaturesFor`.
   - Visual pane occupies the right side starting at `hinge.bounds.right`.

3. **Side-pane flat** (`useSidePane && hinge == null`):
   - Controls pane clamped to `(baseWidth * 0.44).clamp(300, isExpanded ? 480 : 420)` on the left; visual pane fills the remaining right space.

4. **Compact / portrait book posture** (`!useSidePane && hinge != null`):
   - Visual pane renders full-bleed behind; controls confine to the larger usable side (`useRightPane = rightWidth >= leftWidth`) with scoped `MediaQuery` (`size`, stripped hinge-side `padding`/`viewPadding`, `remainingFeaturesFor`).

5. **Compact flat**:
   - Visual pane full-bleed behind; controls full-width.

### Sliver / Detail Tabletop Banner Clamping

On detail screens with a collapsible hero banner, clamp banner height above the horizontal crease:

```dart
double tabletopBannerHeight(BuildContext context, {required double minHeight}) {
  final DisplayFeature? hinge = context.separatingHorizontalFeature;
  if (hinge == null) return double.infinity;
  final double topInset = MediaQuery.paddingOf(context).top;
  return math.max(minHeight, hinge.bounds.top - topInset);
}
```

---

## 6. Bounded Scaling, Height-Density Compression, Stable AppBars & Image Cache Quantization

### Replace `flutter_screenutil` & Global `wp()` / `hp()`

```dart
// ❌ BEFORE: width / 375 blows up buttons and fonts 2.4x on an 880dp unfolded screen
Text('Connect', style: TextStyle(fontSize: 16.sp));
SizedBox(width: 200.w);

// ✅ AFTER: bounded reference width (300..420dp) + height-class spacing density
final double scale = context.contentScale; // referenceMobileWidth / 393
SizedBox(width: 200 * scale);

double spacingUnit(BuildContext context) {
  final double base = context.referenceMobileWidth * 0.1;
  return switch (context.heightClass) {
    WindowHeightClass.compact => base * 0.45,
    WindowHeightClass.medium => base * 0.7,
    WindowHeightClass.expanded => base,
  };
}

// Cap hero buttons/illustrations by available height too:
final double available = context.windowHeight - context.safePadding.vertical;
final double heroSize = math.min(base, available * (context.isShortScreen ? 0.30 : 0.48));
final Size bounded = context.boundedIllustrationOf(desired: desiredSize, availableHeight: available);
```

### Quantize Image Cache Dimensions During Resize

```dart
final int? cacheWidth = FoldableMotion.quantizedCacheExtent(
  imageWidth,
  MediaQuery.devicePixelRatioOf(context),
  step: 64, // or 128 for large backgrounds
);
Image.asset(path, width: imageWidth, cacheWidth: cacheWidth, gaplessPlayback: true);
```

### Full-Bleed Media & Stable AppBars

- **Full-bleed media**: use `BoxFit.cover` with an intentional focal `Alignment` (or `BoxFit.contain` if aspect ratios shift drastically across postures).
- **Stable AppBar**: paint the background full-width (`ColoredBox`) and center its contents inside `ConstrainedBox(maxWidth: maxContentWidth)`. Keep **one consistent widget order and padding** across all window sizes—never reorder or hide logo/actions abruptly across breakpoints.

---

## 7. Dialogs, Bottom Sheets, Tabletop Modals & Raw `OverlayEntry` Popups

### Standard `showDialog` / `showModalBottomSheet`

Flutter already wraps these routes in `DisplayFeatureSubScreen`.
- Cap width (`FoldableBreakpoints.maxDialogWidth = 440` / `FoldableBreakpoints.maxBottomSheetWidth = 480`).
- Tighten vertical `insetPadding` on short screens (`context.isCompactHeight ? 12 : 24`).
- Make bodies scrollable (`Flexible(child: SingleChildScrollView(...))`) and pad bottom sheets for `MediaQuery.viewInsetsOf(context).bottom`.
- Wrapping a dialog widget in `FoldPaneConfiner` is idempotent (no-op when already confined by `DisplayFeatureSubScreen`, protective if reused in a custom route).

### Raw `OverlayEntry` / `showGeneralDialog`

These **bypass** `DisplayFeatureSubScreen`. Always confine anchored popups to the anchor's side of `context.separatingVerticalFeature`:

```dart
final Size size = MediaQuery.sizeOf(context);
final EdgeInsets padding = MediaQuery.paddingOf(context);
final DisplayFeature? hinge = context.separatingVerticalFeature;
double leftInset = 16 + padding.left;
double rightInset = 16 + padding.right;

if (hinge != null) {
  final double leftPane = math.max(0, hinge.bounds.left - padding.left);
  final double rightPane = math.max(0, size.width - padding.right - hinge.bounds.right);
  final bool useRight = anchorRect != null
      ? anchorRect.center.dx >= hinge.bounds.center.dx
      : rightPane >= leftPane;
  if (useRight && rightPane >= FoldableBreakpoints.minPaneWidth) {
    leftInset = hinge.bounds.right + 16;
  } else if (!useRight && leftPane >= FoldableBreakpoints.minPaneWidth) {
    rightInset = (size.width - hinge.bounds.left) + 16;
  }
}

// Clamp top on short landscape screens so top + bottomInset never exceeds height:
const double minPopupHeight = 160;
final double minTop = padding.top + 8;
final double bottomInset = 16 + padding.bottom;
final double availableHeight = math.max(0.0, size.height - minTop - bottomInset);
final double maxTop = math.max(
  minTop,
  size.height - bottomInset - math.min(minPopupHeight, availableHeight),
);
final double? anchorTop = anchorRect != null ? anchorRect.bottom + 8 : null;
final double top = (anchorTop ?? size.height * 0.2).clamp(minTop, maxTop);
final double maxHeight = math.max(
  math.min(minPopupHeight, availableHeight),
  size.height - top - bottomInset,
);
```

### `OverlayPortal` Anchored Dropdowns

`OverlayPortal` menus also bypass `DisplayFeatureSubScreen`. Read `paddingOf`, `viewInsetsOf`, and `separatingVerticalFeature`, then clamp horizontal bounds `[minX, maxX]` and vertical flip space:
- Start from `minX = margin + padding.left`, `maxX = size.width - margin - padding.right`.
- If `verticalHinge != null`, clamp `minX` or `maxX` to the anchor's side of the hinge (when that side fits `min(menuWidth, minPaneWidth)`).
- Compute `spaceBelow` against `size.height - margin - math.max(padding.bottom, viewInsets.bottom)` so menus flip above the anchor when the keyboard or home indicator is active.

### Tabletop Modal / Media Stack Adaptation

When `final DisplayFeature? tabletopHinge = context.separatingHorizontalFeature;` is non-null inside a full-screen card/banner modal:
- Calculate `final double hingeTop = math.max(0, tabletopHinge.bounds.top - insets.top);`
- If `hingeTop` gives enough height for the card (e.g. `>= 160dp`) and room below for chrome (step indicator / close button), place the primary visual above the crease and the dismiss/action controls below it.
