# React Native Layout Migration Patterns (Before -> After)

All snippets use `useWindowDimensions()` and `foldableCore.tsx`.

---

## 1. App Root Wiring & Replacing `Dimensions.get('window')`

```tsx
// ❌ BEFORE: frozen at module load time; breaks on fold/unfold/resize
const { width } = Dimensions.get('window');
const styles = StyleSheet.create({ card: { width: width * 0.9 } });

// ✅ AFTER: SafeAreaProvider + FoldableProvider + reactive hooks
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context';
import { FoldableProvider } from './core/foldable/foldableCore';

function FoldableBridge({ children }: { children: React.ReactNode }) {
  const insets = useSafeAreaInsets();
  return <FoldableProvider insets={insets}>{children}</FoldableProvider>;
}

export default function App() {
  return (
    <SafeAreaProvider>
      <FoldableBridge>
        <RootNavigator />
      </FoldableBridge>
    </SafeAreaProvider>
  );
}
```

---

## 2. Adaptive Navigation Shell (Bottom Tabs <-> Vertical Rail)

```tsx
export function AdaptiveAppShell({ children, tabBar, rail }: Props) {
  const { navigationRailEdge } = useFoldable();
  // One tree for both states. Returning two different trees remounts `children`,
  // and the whole navigator loses its state on every rotation.
  return (
    <View style={{ flex: 1, flexDirection: navigationRailEdge ? physicalRow() : 'column' }}>
      {navigationRailEdge === 'left' && <View key="rail">{rail}</View>}
      <View key="content" style={{ flex: 1 }}>{children}</View>
      {navigationRailEdge === 'right' && <View key="rail">{rail}</View>}
      {!navigationRailEdge && <FoldPaneConfiner key="bar">{tabBar}</FoldPaneConfiner>}
    </View>
  );
}

// `row` mirrors in RTL, but rail edges and hinge bounds are physical.
const physicalRow = () => (I18nManager.isRTL ? 'row-reverse' : 'row');
```

- Wrap the rail items in a `<ScrollView>`: five tabs do not fit a 390-high landscape phone at large font scales.
- A half-opened Fold that is rotated has a horizontal crease through the middle of the rail. Start the rail below it: `marginTop: separatingHorizontalFeature ? separatingHorizontalFeature.bounds.y + separatingHorizontalFeature.bounds.height : 0`.
- With `right: 85` insets the rail sits **inside** the status strip; do not add its width on top of the inset.

---

## 3. Single-Pane, Forms & Auth Screens

```tsx
export function AuthScreen() {
  const { heightClass } = useFoldable();
  const topGap = heightClass === 'compact' ? 16 : heightClass === 'medium' ? 32 : 48;

  return (
    <FoldPaneConfiner>
      <KeyboardAvoidingView style={{ flex: 1 }} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <ResponsiveContentBody maxWidth={440} style={{ paddingHorizontal: 24, paddingTop: topGap }}>
          <AuthForm />
        </ResponsiveContentBody>
      </KeyboardAvoidingView>
    </FoldPaneConfiner>
  );
}
```

---

## 4. Portrait 1-Column Rule, Reactive `FlatList` Grids & Sticky Action Bars

```tsx
export function CatalogGrid({ items }: { items: Item[] }) {
  const { windowWidth, isTwoColumn } = useFoldable();
  const cap = isTwoColumn ? FoldableBreakpoints.maxContentWidth : FoldableBreakpoints.maxReadingWidth;
  const contentWidth = Math.min(windowWidth, cap);
  const numColumns = contentWidth >= 660 ? 3 : contentWidth < 300 ? 1 : 2;

  return (
    <FlatList
      key={`grid-${numColumns}`} // CRITICAL: prevents RN runtime error when numColumns changes
      data={items}
      numColumns={numColumns}
      keyExtractor={(item) => item.id}
      contentContainerStyle={{
        paddingHorizontal: FoldableBreakpoints.centeredInsetOf(windowWidth, cap),
      }}
      renderItem={({ item }) => <ItemCard item={item} />}
    />
  );
}
```

For sticky bottom bars, paint the bar background full-bleed (`width: '100%'`) and center the CTA inside `{ width: '100%', maxWidth: cap, alignSelf: 'center' }`.

---

## 5. Unified Dual-Pane Canvas + Controls (Preserving Refs)

Keep canvas and controls inside one parent `<View>` so video players, maps, and scroll positions survive fold/unfold/rotation:

```tsx
export function PlayerScreen() {
  const { isSidePane, separatingHorizontalFeature, separatingVerticalFeature } = useFoldable();
  const isTabletop = separatingHorizontalFeature !== null;
  const sidePane = isSidePane && !isTabletop;
  const hinge = sidePane ? separatingVerticalFeature : null;

  return (
    <View style={{ flex: 1, flexDirection: sidePane ? physicalRow() : 'column' }}>
      <View
        style={
          isTabletop
            ? { height: separatingHorizontalFeature.bounds.y }
            : hinge
              ? { width: hinge.bounds.x } // a flex ratio would put the gap beside the hinge
              : { flex: sidePane ? 1.3 : 1 }
        }
      >
        <VideoCanvas />
      </View>
      {isTabletop && <View style={{ height: separatingHorizontalFeature.bounds.height }} />}
      {hinge && <View style={{ width: hinge.bounds.width }} />}
      <View style={isTabletop || sidePane ? { flex: 1 } : { width: '100%' }}>
        <PlaybackControls />
      </View>
    </View>
  );
}
```

`bounds` are window coordinates. Subtract the origin of the container when the screen does not start at `(0, 0)`, for example beside a rail.

---

## 6. Bounded Scaling & Quantized Image Sizing

```tsx
const { contentScale } = useFoldable();
const pixelRatio = PixelRatio.get();
const imagePx = FoldableMotion.quantizedCacheExtent(cardWidth, pixelRatio, 128);
```

Use `contentScale` (clamped reference width `300..420 / 393`) instead of raw `width / 375`, and pass `imagePx` to your image CDN/resize parameter so window dragging does not thrash caches.

---

## 7. `<Modal>`, BottomSheets & Tabletop Adaptation

- **Pass `supportedOrientations` to every `<Modal>`**: `['portrait', 'portrait-upside-down', 'landscape']`. Without it iOS presents the modal portrait-only on every iPhone, iPhone Duo included, so opening it in landscape turns the screen and rotating does nothing.
- A `<Modal>` is a new native root: re-apply `useSafeAreaInsets()` left/right padding inside it, or a sheet runs under the `85pt` side status strip.
- Wrap modal card bodies in `<ScrollView>` and cap width at `FoldableBreakpoints.maxDialogWidth` (`440`) or `maxBottomSheetWidth` (`480`).
- On tabletop posture (`separatingHorizontalFeature !== null`), render primary media above `bounds.y` and dismiss/action buttons below `bounds.y + bounds.height`.
- Always check `FoldableMotion.useReducedMotion()` before running `LayoutAnimation`, `Animated.timing`, or Reanimated `withTiming`.
- **Toasts and loading overlays** are centred in the window, on a vertical hinge. Render their host inside `FoldPaneConfiner`.
- **Keep Close visible.** In compact height, pin the close button of a full-screen overlay to a top corner, outside the `ScrollView`.
- **Give bottom sheets percentage snap points**, or recompute them from `useWindowDimensions()`. Points in pixels taken at open time leave a sheet taller than the window after rotating.

---

## 8. State and Measurements Across a Resize

| Code | After rotating or folding | Fix |
|---|---|---|
| `wide ? <Row><Map /></Row> : <Column><Map /></Column>` | `<Map />` unmounts and loads again | One parent `<View>` whose `flexDirection` changes |
| `fits ? content : <ScrollView>{content}</ScrollView>` | Same, and a text field loses focus | Always render the `ScrollView`, with `scrollEnabled={!fits}` |
| `useState(windowHeight * 0.9)`, `useRef(width)` | Keeps the old size | Compute it during render |
| `measureInWindow` before opening a menu | Points to where the item was | Measure again when the window size changes, and clamp on both axes |
| Map region, markers drawn over the map | Off centre, or beside their coordinates | Refit unless the user moved the map; project again after `onLayout` |
| `FlatList` with a new `key` for `numColumns` | Scrolls back to the top | Remember the first visible item and scroll to it after the change |
