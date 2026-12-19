// Copy this file into `test/` and replace the relative import below with:
// import 'package:<your_app>/core/foldable/foldable_core.dart';
import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../references/foldable_core.dart';

class FoldableTestViewport {
  const FoldableTestViewport({
    required this.name,
    required this.size,
    this.padding = FakeViewPadding.zero,
    this.displayFeatures = const <DisplayFeature>[],
  });

  final String name;
  final Size size;
  final FakeViewPadding padding;
  final List<DisplayFeature> displayFeatures;
}

/// Canonical 11-viewport matrix covering slab phones, Flip, Fold, Surface Duo,
/// iPhone Duo (inner/outer/Split View), iPad, and Android Tablet / DeX.
const List<FoldableTestViewport> kFoldableTestViewports =
    <FoldableTestViewport>[
      FoldableTestViewport(name: 'Flip cover / tiny Split View', size: Size(340, 420)),
      FoldableTestViewport(
        name: 'Slab iPhone',
        size: Size(393, 852),
        padding: FakeViewPadding(top: 59, bottom: 34),
      ),
      FoldableTestViewport(
        name: 'iPhone Pro',
        size: Size(402, 874),
        padding: FakeViewPadding(top: 62, bottom: 34),
      ),
      FoldableTestViewport(
        name: 'Android Flip tabletop',
        size: Size(412, 915),
        displayFeatures: <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 457, 412, 0),
            type: DisplayFeatureType.fold,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      ),
      FoldableTestViewport(
        name: 'iPhone Duo outer portrait',
        size: Size(466, 678),
        padding: FakeViewPadding(right: 85),
      ),
      FoldableTestViewport(
        name: 'iPhone Duo outer landscape',
        size: Size(678, 466),
        padding: FakeViewPadding(right: 85, bottom: 21),
      ),
      FoldableTestViewport(
        name: 'iPhone Duo inner portrait',
        size: Size(669, 951),
        padding: FakeViewPadding(right: 85),
      ),
      FoldableTestViewport(
        name: 'iPhone Duo inner landscape',
        size: Size(951, 669),
        padding: FakeViewPadding(right: 85),
        displayFeatures: <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(455, 0, 40, 669),
            type: DisplayFeatureType.fold,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      ),
      FoldableTestViewport(
        name: 'Android book half-opened',
        size: Size(740, 840),
        displayFeatures: <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(370, 0, 0, 840),
            type: DisplayFeatureType.fold,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      ),
      FoldableTestViewport(
        name: 'Surface Duo flat separating hinge',
        size: Size(700, 840),
        displayFeatures: <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(340, 0, 20, 840),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ],
      ),
      FoldableTestViewport(
        name: 'iPhone Duo Split View asymmetric',
        size: Size(475, 669),
        padding: FakeViewPadding(right: 84),
      ),
      FoldableTestViewport(
        name: 'Slab iPhone landscape symmetric cutout',
        size: Size(852, 393),
        padding: FakeViewPadding(left: 59, right: 59, bottom: 21),
      ),
      FoldableTestViewport(name: 'Compact Android landscape', size: Size(640, 360)),
      FoldableTestViewport(name: 'iPad portrait', size: Size(1024, 1366)),
      FoldableTestViewport(name: 'Android tablet / DeX', size: Size(1280, 800)),
    ];

Widget _testApp(Widget child) {
  return Directionality(textDirection: TextDirection.ltr, child: child);
}

void main() {
  testWidgets('flat fold crease stays full-width', (WidgetTester tester) async {
    const Key childKey = Key('flat_fold_child');
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 840);
    tester.view.displayFeatures = const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(349, 0, 2, 840),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureFlat,
      ),
    ];
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testApp(const FoldPaneConfiner(child: SizedBox.expand(key: childKey))),
    );
    await tester.pumpAndSettle();

    final Rect rect = tester.getRect(find.byKey(childKey));
    expect(rect.left, 0);
    expect(rect.width, 700);
  });

  testWidgets(
    'book posture confines content and filters remaining displayFeatures',
    (WidgetTester tester) async {
      const Key childKey = Key('book_child');
      const DisplayFeature mainFold = DisplayFeature(
        bounds: Rect.fromLTWH(345, 0, 0, 829),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      );
      const DisplayFeature rightCutout = DisplayFeature(
        bounds: Rect.fromLTWH(650, 0, 40, 40),
        type: DisplayFeatureType.cutout,
        state: DisplayFeatureState.unknown,
      );
      List<DisplayFeature> childFeatures = const <DisplayFeature>[];

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(690, 829);
      tester.view.displayFeatures = const <DisplayFeature>[
        mainFold,
        rightCutout,
      ];
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _testApp(
          FoldPaneConfiner(
            child: Builder(
              builder: (BuildContext context) {
                childFeatures = MediaQuery.displayFeaturesOf(context);
                return const SizedBox.expand(key: childKey);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Rect rect = tester.getRect(find.byKey(childKey));
      expect(rect.left, greaterThanOrEqualTo(345));
      expect(rect.width, 345);
      expect(childFeatures, hasLength(1));
      expect(childFeatures.single.bounds, const Rect.fromLTWH(305, 0, 40, 40));
    },
  );

  testWidgets('flat physical hinge (Surface Duo) is treated as separating', (
    WidgetTester tester,
  ) async {
    const Key childKey = Key('flat_hinge_child');
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 840);
    tester.view.displayFeatures = const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(340, 0, 20, 840),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureFlat,
      ),
    ];
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testApp(const FoldPaneConfiner(child: SizedBox.expand(key: childKey))),
    );
    await tester.pumpAndSettle();

    final Rect rect = tester.getRect(find.byKey(childKey));
    expect(rect.left, 360);
    expect(rect.width, 340);
  });

  testWidgets('clamshell tabletop exposes separatingHorizontalFeature', (
    WidgetTester tester,
  ) async {
    DisplayFeature? horizontal;
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(412, 915);
    tester.view.displayFeatures = const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(0, 457, 412, 0),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testApp(
        Builder(
          builder: (BuildContext context) {
            horizontal = context.separatingHorizontalFeature;
            return const SizedBox.expand();
          },
        ),
      ),
    );

    expect(horizontal, isNotNull);
    expect(horizontal!.bounds.top, 457);
  });

  testWidgets(
    'FoldBridgeScope injects native features, preserves engine features, and flips RTL logical edge',
    (WidgetTester tester) async {
      final _TestFoldSource source = _TestFoldSource();
      List<DisplayFeature> observedFeatures = const <DisplayFeature>[];
      NavigationRailEdge? rtlEdge;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(951, 669)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: FoldBridgeScope(
              source: source,
              child: Builder(
                builder: (BuildContext context) {
                  observedFeatures = MediaQuery.displayFeaturesOf(context);
                  rtlEdge = context.foldGeometry?.verticalBarEdgeFor(
                    Directionality.of(context),
                  );
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );

      expect(observedFeatures, isEmpty);
      expect(rtlEdge, isNull);

      source.emit(
        FoldGeometry.fromEvent(<String, Object?>{
          'hingeStatus': 'partiallyOpen',
          'verticalBarEdge': 'trailing',
          'regions': <Map<String, Object?>>[
            <String, Object?>{
              'division': true,
              'active': true,
              'x': 455.0,
              'y': 0.0,
              'width': 40.0,
              'height': 669.0,
            },
          ],
        }),
      );
      await tester.pump();

      expect(observedFeatures, hasLength(1));
      expect(observedFeatures.single.type, DisplayFeatureType.fold);
      expect(rtlEdge, NavigationRailEdge.left);

      // Engine-reported features (Android) must never be overridden.
      const List<DisplayFeature> engineFeatures = <DisplayFeature>[
        DisplayFeature(
          bounds: Rect.fromLTWH(0, 450, 412, 2),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            displayFeatures: engineFeatures,
          ),
          child: _testApp(
            FoldBridgeScope(
              source: source,
              child: Builder(
                builder: (BuildContext context) {
                  observedFeatures = MediaQuery.displayFeaturesOf(context);
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );

      expect(observedFeatures, engineFeatures);
      await source.dispose();
    },
  );

  testWidgets(
    'navigation chrome, portrait 1-column rule, and large-screen breakpoint match matrix',
    (WidgetTester tester) async {
      const FoldGeometry duo = FoldGeometry(
        hingeStatus: HingeStatus.fullyOpen,
        verticalBarEdge: NavigationRailEdge.right,
        regions: <FoldRegion>[
          FoldRegion(
            isDivision: false,
            isActive: true,
            rect: Rect.fromLTWH(866, 0, 85, 92),
          ),
        ],
      );
      NavigationRailEdge? edge;
      Alignment? railAlignment;
      bool? isTwoColumn;
      bool? isLargeScreen;

      Future<void> pumpContext({
        required Size size,
        required FakeViewPadding padding,
        FoldGeometry geometry = FoldGeometry.empty,
      }) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = size;
        tester.view.padding = padding;
        await tester.pumpWidget(
          _testApp(
            FoldBridgeScope(
              source: StaticFoldGeometrySource(geometry),
              child: Builder(
                builder: (BuildContext context) {
                  edge = context.navigationRailEdge;
                  railAlignment = context.navigationRailAlignment;
                  isTwoColumn = context.isTwoColumn;
                  isLargeScreen = context.isLargeScreen;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );
      }

      addTearDown(tester.view.reset);

      // 1. iPhone Duo outer portrait -> rail in right column, bottomCenter
      await pumpContext(
        size: const Size(466, 678),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);
      expect(isTwoColumn, isFalse);

      // 2. iPhone Duo outer landscape -> rail in right column, bottomCenter
      await pumpContext(
        size: const Size(678, 466),
        padding: const FakeViewPadding(right: 85, bottom: 21),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);
      expect(isTwoColumn, isFalse);

      // 3. iPhone Duo inner landscape -> rail, two-column enabled
      await pumpContext(
        size: const Size(951, 669),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);
      expect(isTwoColumn, isTrue);

      // 4. iPhone Duo inner unfolded portrait -> bottom bar, stays single-column
      await pumpContext(
        size: const Size(669, 951),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, isNull);
      expect(isTwoColumn, isFalse);

      // 5. Slab iPhone portrait -> bottom bar; landscape -> camera-free rail centered
      await pumpContext(
        size: const Size(393, 852),
        padding: const FakeViewPadding(top: 59, bottom: 34),
      );
      expect(edge, isNull);
      expect(isTwoColumn, isFalse);

      await pumpContext(
        size: const Size(852, 393),
        padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
        geometry: const FoldGeometry(cameraEdge: NavigationRailEdge.right),
      );
      expect(edge, NavigationRailEdge.left);
      expect(railAlignment, Alignment.center);

      // 6. Compact Android landscape >= 480dp -> rail on trailing edge
      await pumpContext(
        size: const Size(640, 360),
        padding: FakeViewPadding.zero,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.center);

      // 7. Portrait iPad stays 1-column; Android tablet/DeX enables 2-column & largeScreen
      await pumpContext(
        size: const Size(1024, 1366),
        padding: FakeViewPadding.zero,
      );
      expect(edge, isNull);
      expect(isTwoColumn, isFalse);
      expect(isLargeScreen, isFalse);

      await pumpContext(
        size: const Size(1280, 800),
        padding: FakeViewPadding.zero,
      );
      expect(edge, NavigationRailEdge.right);
      expect(isTwoColumn, isTrue);
      expect(isLargeScreen, isTrue);
    },
  );

  testWidgets(
    'FoldableOrientationPolicy follows physical display size for 3-way vs 4-way rotation',
    (WidgetTester tester) async {
      final List<Object?> calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall methodCall,
          ) async {
            if (methodCall.method == 'SystemChrome.setPreferredOrientations') {
              calls.add(methodCall.arguments);
            }
            return null;
          });
      addTearDown(() {
        // ignore: invalid_use_of_visible_for_testing_member
        FoldableOrientationPolicy.reset();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      // ignore: invalid_use_of_visible_for_testing_member
      FoldableOrientationPolicy.reset();
      await FoldableOrientationPolicy.apply(const Size(393, 852));
      expect(calls.last, <String>[
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);

      await FoldableOrientationPolicy.apply(const Size(740, 840));
      expect(calls.last, <String>[
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.portraitDown',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
    },
  );

  testWidgets(
    'FoldableMotion quantizes cache extents and AdaptiveLayoutTransition respects reduceMotion',
    (WidgetTester tester) async {
      expect(FoldableMotion.quantizedCacheExtent(100, 2.0, step: 64), 256);
      expect(FoldableMotion.quantizedCacheExtent(100, 2.0, step: 128), 256);
      expect(FoldableMotion.quantizedCacheExtent(0, 2.0), isNull);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _testApp(
            const AdaptiveLayoutTransition(
              layoutKey: 'a',
              child: Text('content'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _testApp(
            const AdaptiveLayoutTransition(
              layoutKey: 'b',
              child: Text('content'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('live fold and unfold preserves descendant State', (
    WidgetTester tester,
  ) async {
    final GlobalKey<_CounterLeafState> leafKey = GlobalKey<_CounterLeafState>();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(690, 829);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testApp(FoldPaneConfiner(child: _CounterLeaf(key: leafKey))),
    );
    final _CounterLeafState initialState = leafKey.currentState!;
    initialState.increment();
    await tester.pump();

    tester.view.displayFeatures = const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(345, 0, 0, 829),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    await tester.pumpAndSettle();

    expect(identical(leafKey.currentState, initialState), isTrue);
    expect(find.text('1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FoldPaneConfiner skips confining when usable pane width is below minPaneWidth and ignores keyboard viewInsets shifts',
    (WidgetTester tester) async {
      const Key childKey = Key('usable_guard_child');
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(520, 800);
      tester.view.padding = const FakeViewPadding(right: 85);
      tester.view.displayFeatures = const <DisplayFeature>[
        DisplayFeature(
          bounds: Rect.fromLTWH(220, 0, 20, 800),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureFlat,
        ),
      ];
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _testApp(const FoldPaneConfiner(child: SizedBox.expand(key: childKey))),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(childKey)).left, 0);
      expect(tester.getRect(find.byKey(childKey)).width, 520);

      // With a wide window, verify keyboard viewInsets ticks preserve pane bounds.
      double? seenInset;
      tester.view.physicalSize = const Size(700, 840);
      tester.view.padding = FakeViewPadding.zero;
      tester.view.displayFeatures = const <DisplayFeature>[
        DisplayFeature(
          bounds: Rect.fromLTWH(340, 0, 20, 840),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureFlat,
        ),
      ];
      await tester.pumpWidget(
        _testApp(
          FoldPaneConfiner(
            child: Builder(
              builder: (BuildContext context) {
                seenInset = MediaQuery.viewInsetsOf(context).bottom;
                return const SizedBox.expand(key: childKey);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(childKey)).left, 360);
      expect(seenInset, 0);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(seenInset, 300);
      expect(tester.getRect(find.byKey(childKey)).left, 360);
      expect(tester.getRect(find.byKey(childKey)).width, 340);
    },
  );
}

class _TestFoldSource implements FoldGeometrySource {
  FoldGeometry _current = FoldGeometry.empty;
  final StreamController<FoldGeometry> _controller =
      StreamController<FoldGeometry>.broadcast(sync: true);

  @override
  FoldGeometry get current => _current;

  @override
  Stream<FoldGeometry> get changes => _controller.stream;

  void emit(FoldGeometry geometry) {
    _current = geometry;
    _controller.add(geometry);
  }

  Future<void> dispose() => _controller.close();
}

class _CounterLeaf extends StatefulWidget {
  const _CounterLeaf({super.key});

  @override
  State<_CounterLeaf> createState() => _CounterLeafState();
}

class _CounterLeafState extends State<_CounterLeaf> {
  int _count = 0;

  void increment() => setState(() => _count++);

  @override
  Widget build(BuildContext context) => Text('$_count');
}
