// Copy this file into `test/` and replace the relative import below with:
// import 'package:<your_app>/core/foldable/foldable_core.dart';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../references/foldable_core.dart';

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

  testWidgets('book posture confines content to the larger pane', (
    WidgetTester tester,
  ) async {
    const Key childKey = Key('book_child');
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(690, 829);
    tester.view.displayFeatures = const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(345, 0, 0, 829),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testApp(const FoldPaneConfiner(child: SizedBox.expand(key: childKey))),
    );
    await tester.pumpAndSettle();

    final Rect rect = tester.getRect(find.byKey(childKey));
    expect(rect.left, greaterThanOrEqualTo(345));
    expect(rect.width, 345);
  });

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
    'iPhone Duo and slab iPhone select expected rail/bar edge and alignment',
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
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );
      }

      addTearDown(tester.view.reset);

      // 1. iPhone Duo outer portrait: rail in right status-bar column, bottomCenter
      await pumpContext(
        size: const Size(466, 678),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);

      // 2. iPhone Duo outer landscape: rail in right status-bar column, bottomCenter
      await pumpContext(
        size: const Size(678, 466),
        padding: const FakeViewPadding(right: 85, bottom: 21),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);

      // 3. iPhone Duo inner landscape: rail in right status-bar column, bottomCenter
      await pumpContext(
        size: const Size(951, 669),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, NavigationRailEdge.right);
      expect(railAlignment, Alignment.bottomCenter);

      // 4. iPhone Duo inner unfolded portrait: horizontal bottom bar (rail == null)
      await pumpContext(
        size: const Size(669, 951),
        padding: const FakeViewPadding(right: 85),
        geometry: duo,
      );
      expect(edge, isNull);

      // 5. Slab iPhone portrait -> bottom bar; slab landscape -> camera-free rail centered
      await pumpContext(
        size: const Size(393, 852),
        padding: const FakeViewPadding(top: 59, bottom: 34),
      );
      expect(edge, isNull);

      await pumpContext(
        size: const Size(852, 393),
        padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
        geometry: const FoldGeometry(cameraEdge: NavigationRailEdge.right),
      );
      expect(edge, NavigationRailEdge.left);
      expect(railAlignment, Alignment.center);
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
