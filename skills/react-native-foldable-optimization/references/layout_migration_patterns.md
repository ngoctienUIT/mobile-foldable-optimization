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
  if (!navigationRailEdge) {
    return (
      <View style={{ flex: 1 }}>
        <View style={{ flex: 1 }}>{children}</View>
        <FoldPaneConfiner>{tabBar}</FoldPaneConfiner>
      </View>
    );
  }
  return (
    <View style={{ flex: 1, flexDirection: 'row' }}>
      {navigationRailEdge === 'left' && rail}
      <View style={{ flex: 1 }}>{children}</View>
      {navigationRailEdge === 'right' && rail}
    </View>
  );
}
```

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
  const { windowWidth, windowHeight, isSidePane, separatingHorizontalFeature, separatingVerticalFeature } = useFoldable();
  const isTabletop = separatingHorizontalFeature !== null;
  const sidePane = isSidePane && !isTabletop;

  return (
    <View style={{ flex: 1, flexDirection: isTabletop ? 'column' : sidePane ? 'row' : 'column' }}>
      <View
        style={
          isTabletop
            ? { height: separatingHorizontalFeature.bounds.y }
            : sidePane
              ? { flex: 1.3 }
              : { flex: 1 }
        }
      >
        <VideoCanvas />
      </View>
      {isTabletop && <View style={{ height: separatingHorizontalFeature.bounds.height }} />}
      {sidePane && separatingVerticalFeature && (
        <View style={{ width: separatingVerticalFeature.bounds.width }} />
      )}
      <View style={isTabletop || sidePane ? { flex: 1 } : { width: '100%' }}>
        <PlaybackControls />
      </View>
    </View>
  );
}
```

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

- Wrap modal card bodies in `<ScrollView>` and cap width at `FoldableBreakpoints.maxDialogWidth` (`440`) or `maxBottomSheetWidth` (`480`).
- On tabletop posture (`separatingHorizontalFeature !== null`), render primary media above `bounds.y` and dismiss/action buttons below `bounds.y + bounds.height`.
- Always check `FoldableMotion.useReducedMotion()` before running `LayoutAnimation`, `Animated.timing`, or Reanimated `withTiming`.
