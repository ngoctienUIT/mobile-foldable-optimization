# Layout Migration Patterns (Before -> After)

Use these patterns when migrating an existing Flutter app that was built only for slab phones.

---

## 1. App Root Wiring (`main.dart` / `app.dart`)

```dart
// ❌ BEFORE: locked portrait, no iOS fold bridge
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const MyApp());
}

// ✅ AFTER: dynamic orientation policy + iOS DisplayFeature injection
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FoldableOrientationPolicy.applyForCurrentDisplay();
  runApp(const MyApp());
}

// Inside MaterialApp.router / MaterialApp:
builder: (context, child) {
  FoldableOrientationPolicy.applyForView(View.of(context));
  return FoldBridgeScope(child: child!);
}
```

---

## 2. Adaptive Navigation Shell (`BottomNavigationBar` <-> `NavigationRail`)

| Device & Posture | Bar vs. Rail | Edge / Width / Alignment |
|---|---|---|
| iPhone Duo outer portrait (`466×678`, side status strip) | Vertical `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter` |
| iPhone Duo outer landscape (`678×466`, side status strip + corner camera) | Vertical `NavigationRail` | Inside status-bar column, `Alignment.bottomCenter`, padded clear of corner camera (`railTopInset`/`railBottomInset`) |
| iPhone Duo inner landscape (`951×669`, side status strip) | Vertical `NavigationRail` | Inside status-bar column (`max(72, inset)`), `Alignment.bottomCenter`, padded clear of active occlusions |
| iPhone Duo inner unfolded portrait (`669×951`, side status strip) | Horizontal `BottomNavigationBar` | Wrapped in `FoldPaneConfiner` → `SafeArea(top: false, bottom: false)` → `Alignment.bottomCenter` (clear of both hinge & `85dp` status strip) |
| Slab iPhone portrait (`393×852`) | Horizontal `BottomNavigationBar` | `FoldPaneConfiner` → `SafeArea(top: false, bottom: false)` → `Alignment.bottomCenter` |
| Slab iPhone landscape (`852×393`) | Vertical `NavigationRail` | Camera-free side (`cameraCutoutEdge` opposite), `Alignment.center` |

```dart
// ❌ BEFORE: centered bottom bar straddles the hinge / overlaps status strip; hardcoded 72dp rail ignores 85dp Duo strip & corner camera
Scaffold(
  body: navigationShell,
  bottomNavigationBar: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: MyBottomBar(navigationShell: navigationShell),
    ),
  ),
);

// ✅ AFTER: iPhone Duo + slab phone + Android foldable aware navigation shell
final MediaQueryData mediaQuery = MediaQuery.of(context);
final EdgeInsets padding = mediaQuery.padding;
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
      mediaQuery.size,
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
        : mediaQuery.size.width - railEdgeOffset - railWidth;
    final double railRight = railLeft + railWidth;
    for (final FoldRegion region in foldGeometry.regions) {
      if (region.isDivision || !region.isUsable) continue;
      if (region.rect.right <= railLeft || region.rect.left >= railRight) continue;
      hasVerticalOcclusion = true;
      if (region.rect.center.dy < mediaQuery.size.height / 2) {
        railTopInset = math.max(railTopInset, region.rect.bottom);
      } else {
        railBottomInset = math.max(
          railBottomInset,
          mediaQuery.size.height - region.rect.top,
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

// 1) Reserve rail space (and reclaim bottom bar inset) or reserve 85dp bottom bar overlay
final MediaQueryData contentMq = usesRail
    ? mediaQuery.copyWith(
        padding: padding.copyWith(
          bottom: padding.bottom,
          left: railOnLeft ? math.max(padding.left, reservedRailSpace) : padding.left,
          right: railOnLeft ? padding.right : math.max(padding.right, reservedRailSpace),
        ),
      )
    : mediaQuery.copyWith(
        padding: padding.copyWith(bottom: math.max(padding.bottom, 85)),
      );

// 2) Render rail or confined bottom bar (SafeArea keeps it clear of Duo's 85dp side status strip!)
final Widget chrome = usesRail
    ? Align(
        alignment: railOnLeft ? Alignment.centerLeft : Alignment.centerRight,
        child: Padding(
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
      )
    : FoldPaneConfiner(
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
      );
```

---

## 3. Single-Pane Screens (Forms, Settings, Lists, Auth)

```dart
// ❌ BEFORE: stretches 800dp+ across the hinge and overflows on short clamshell/landscape heights
Scaffold(
  appBar: AppBar(title: const Text('Settings')),
  body: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(children: [...]),
  ),
);

// ✅ AFTER: confined clear of separating hinge, capped reading width, scrollable on short heights
Scaffold(
  appBar: AppBar(title: const Text('Settings')),
  body: FoldPaneConfiner(
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: FoldableBreakpoints.maxListWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: constraints.maxWidth < FoldableBreakpoints.compactWidthMax ? 16 : 24,
                    ),
                    child: Column(children: [...]),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  ),
  bottomNavigationBar: FoldPaneConfiner(child: MyActionBar()),
);
```

---

## 4. Master–Detail & Canvas + Controls (Book & Tabletop)

Keep a **single widget tree** (`LayoutBuilder` + `Stack` + `AnimatedPositioned`) so stateful children (maps, video players, scrollables) never lose state when folding/rotating.

```dart
// Tabletop branch: scope child MediaQuery height & strip top safe padding
final DisplayFeature? tabletopHinge = context.separatingHorizontalFeature;
if (tabletopHinge != null) {
  final double controlsHeight = (mq.size.height - tabletopHinge.bounds.bottom)
      .clamp(mq.size.height * 0.22, mq.size.height * 0.62)
      .clamp(0.0, constraints.maxHeight);
  final double visualHeight = math.max(0.0, constraints.maxHeight - controlsHeight);
  final MediaQueryData lowerMq = mq.copyWith(
    size: Size(mq.size.width, controlsHeight),
    padding: mq.padding.copyWith(top: 0),
    viewPadding: mq.viewPadding.copyWith(top: 0),
  );
  // Render visual pane at top (0..visualHeight) and controls wrapped in MediaQuery(data: lowerMq) below
}

// Guard side-pane width clamping so wide tabletop bottom panes are never squeezed to 300dp:
final bool useSidePaneWidth = context.isSidePane && context.separatingHorizontalFeature == null;
```

---

## 5. Taming `flutter_screenutil` & Global `wp()` / `hp()`

```dart
// ❌ BEFORE: width / 375 blows up buttons and fonts 2.4x on an 880dp unfolded screen
Text('Connect', style: TextStyle(fontSize: 16.sp));
SizedBox(width: 200.w);

// ✅ AFTER: bounded reference width (300..420dp) + window-class breakpoints
final double scale = context.contentScale; // referenceMobileWidth / 393
SizedBox(width: 200 * scale);
```

---

## 6. Dialogs, Bottom Sheets, & Raw `OverlayEntry` Popups

- `showDialog` and `showModalBottomSheet` already wrap content in `DisplayFeatureSubScreen`—cap their width (`maxWidth: 440` / `480`) and do **not** double-wrap them in `FoldPaneConfiner`.
- **Raw `OverlayEntry` / `showGeneralDialog`** bypasses `DisplayFeatureSubScreen`. Always confine anchored popups to the anchor's side of `context.separatingVerticalFeature`:

```dart
final MediaQueryData media = MediaQuery.of(context);
final DisplayFeature? hinge = context.separatingVerticalFeature;
double leftInset = 16 + media.padding.left;
double rightInset = 16 + media.padding.right;

if (hinge != null) {
  final double leftPane = math.max(0, hinge.bounds.left - media.padding.left);
  final double rightPane = math.max(0, media.size.width - media.padding.right - hinge.bounds.right);
  final bool useRight = anchorRect != null
      ? anchorRect.center.dx >= hinge.bounds.center.dx
      : rightPane >= leftPane;
  if (useRight && rightPane >= FoldableBreakpoints.minPaneWidth) {
    leftInset = hinge.bounds.right + 16;
  } else if (!useRight && leftPane >= FoldableBreakpoints.minPaneWidth) {
    rightInset = (media.size.width - hinge.bounds.left) + 16;
  }
}
```
