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

```dart
// ❌ BEFORE: centered bottom bar straddles the hinge in book posture; wastes space in landscape
Scaffold(
  body: navigationShell,
  bottomNavigationBar: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: MyBottomBar(navigationShell: navigationShell),
    ),
  ),
);

// ✅ AFTER: rail in landscape/status-strip mode, confined bottom bar in book posture
final NavigationRailEdge? railEdge = context.navigationRailEdge;
final bool usesRail = railEdge != null;
final EdgeInsets padding = MediaQuery.paddingOf(context);

// 1) Adjust content padding so child pages know about the rail (and reclaim 85dp bottom inset when using rail)
final MediaQueryData contentMq = usesRail
    ? MediaQuery.of(context).copyWith(
        padding: padding.copyWith(
          left: railEdge == NavigationRailEdge.left ? math.max(padding.left, 72) : padding.left,
          right: railEdge == NavigationRailEdge.right ? math.max(padding.right, 72) : padding.right,
        ),
      )
    : MediaQuery.of(context).copyWith(
        padding: padding.copyWith(bottom: math.max(padding.bottom, 85)),
      );

// 2) Confine the bottom bar inside FoldPaneConfiner when not using rail
final Widget chrome = usesRail
    ? Align(
        alignment: railEdge == NavigationRailEdge.left
            ? Alignment.centerLeft
            : Alignment.centerRight,
        child: RepaintBoundary(child: MyNavigationRail(edge: railEdge)),
      )
    : FoldPaneConfiner(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: RepaintBoundary(child: MyBottomBar()),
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
