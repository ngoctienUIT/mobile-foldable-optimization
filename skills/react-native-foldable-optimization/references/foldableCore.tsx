import React, { createContext, useContext, useEffect, useMemo, useState } from 'react';
import {
  AccessibilityInfo,
  I18nManager,
  NativeEventEmitter,
  NativeModules,
  ScrollView,
  StyleSheet,
  useWindowDimensions,
  View,
  type ViewStyle,
} from 'react-native';

export type WindowWidthClass = 'compact' | 'medium' | 'expanded';
export type WindowHeightClass = 'compact' | 'medium' | 'expanded';
export type DeviceFoldPosture = 'flat' | 'bookHalfOpened' | 'tabletopHalfOpened';
export type NavigationRailEdge = 'left' | 'right';
export type HingeStatus = 'unknown' | 'closed' | 'partiallyOpen' | 'fullyOpen';

export interface FoldRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface DisplayFeature {
  bounds: FoldRect;
  type: 'fold' | 'hinge' | 'cutout';
  state: 'postureFlat' | 'postureHalfOpened' | 'unknown';
}

export interface FoldRegion {
  isDivision: boolean;
  isActive: boolean;
  rect: FoldRect;
}

export interface EdgeInsets {
  top: number;
  right: number;
  bottom: number;
  left: number;
}

export interface FoldGeometry {
  hingeStatus: HingeStatus;
  regions: FoldRegion[];
  displayFeatures: DisplayFeature[];
  verticalBarEdge: NavigationRailEdge | null;
  isLogicalBarEdge: boolean;
  cameraEdge: NavigationRailEdge | null;
}

export interface PaneConfinement {
  leftInset: number;
  rightInset: number;
  paneWidth: number;
  useRightPane: boolean;
  remainingFeatures: DisplayFeature[];
}

export const EMPTY_FOLD_GEOMETRY: FoldGeometry = {
  hingeStatus: 'unknown',
  regions: [],
  displayFeatures: [],
  verticalBarEdge: null,
  isLogicalBarEdge: true,
  cameraEdge: null,
};

export const ZERO_INSETS: EdgeInsets = { top: 0, right: 0, bottom: 0, left: 0 };

function parseEdge(raw: unknown): NavigationRailEdge | null {
  if (raw === 'leading' || raw === 'left') return 'left';
  if (raw === 'trailing' || raw === 'right') return 'right';
  return null;
}

function parseHingeStatus(raw: unknown): HingeStatus {
  if (raw === 'closed' || raw === 'partiallyOpen' || raw === 'fullyOpen') return raw;
  return 'unknown';
}

export function verticalBarEdgeFor(
  geometry: FoldGeometry,
  isRTL: boolean = I18nManager.isRTL,
): NavigationRailEdge | null {
  if (!geometry.verticalBarEdge) return null;
  if (!geometry.isLogicalBarEdge || !isRTL) return geometry.verticalBarEdge;
  return geometry.verticalBarEdge === 'left' ? 'right' : 'left';
}

export function foldGeometryToDisplayFeatures(
  hingeStatus: HingeStatus,
  regions: FoldRegion[],
): DisplayFeature[] {
  if (hingeStatus === 'unknown') return [];
  const features: DisplayFeature[] = [];
  if (hingeStatus === 'partiallyOpen') {
    for (const r of regions) {
      if (!r.isDivision || !r.isActive || r.rect.width <= 0 || r.rect.height <= 0) continue;
      features.push({ bounds: r.rect, type: 'fold', state: 'postureHalfOpened' });
    }
  }
  if (hingeStatus !== 'closed') {
    for (const r of regions) {
      if (r.isDivision || !r.isActive || r.rect.width <= 0 || r.rect.height <= 0) continue;
      features.push({ bounds: r.rect, type: 'cutout', state: 'unknown' });
    }
  }
  return features;
}

export function parseFoldGeometryEvent(event: unknown): FoldGeometry {
  if (!event || typeof event !== 'object') return EMPTY_FOLD_GEOMETRY;
  const raw = event as Record<string, unknown>;
  const hingeStatus = parseHingeStatus(raw.hingeStatus);

  const regions: FoldRegion[] = [];
  if (Array.isArray(raw.regions)) {
    for (const item of raw.regions) {
      if (!item || typeof item !== 'object') continue;
      const r = item as Record<string, unknown>;
      if (
        typeof r.x !== 'number' ||
        typeof r.y !== 'number' ||
        typeof r.width !== 'number' ||
        typeof r.height !== 'number'
      ) {
        continue;
      }
      regions.push({
        isDivision: r.division === true,
        isActive: r.active !== false,
        rect: { x: r.x, y: r.y, width: r.width, height: r.height },
      });
    }
  }

  let displayFeatures: DisplayFeature[] = [];
  if (Array.isArray(raw.displayFeatures)) {
    displayFeatures = raw.displayFeatures
      .filter((item): item is Record<string, unknown> => !!item && typeof item === 'object')
      .filter(
        (f) =>
          typeof f.x === 'number' &&
          typeof f.y === 'number' &&
          typeof f.width === 'number' &&
          typeof f.height === 'number',
      )
      .map((f) => ({
        bounds: {
          x: f.x as number,
          y: f.y as number,
          width: f.width as number,
          height: f.height as number,
        },
        type: f.type === 'hinge' ? 'hinge' : f.type === 'cutout' ? 'cutout' : 'fold',
        state:
          f.state === 'postureHalfOpened'
            ? 'postureHalfOpened'
            : f.state === 'postureFlat'
              ? 'postureFlat'
              : 'unknown',
      }));
  } else {
    displayFeatures = foldGeometryToDisplayFeatures(hingeStatus, regions);
  }

  const rawEdge = raw.verticalBarEdge;
  return {
    hingeStatus,
    regions,
    displayFeatures,
    verticalBarEdge: parseEdge(rawEdge),
    isLogicalBarEdge: rawEdge === 'leading' || rawEdge === 'trailing',
    cameraEdge: parseEdge(raw.cameraEdge),
  };
}

export const FoldableBreakpoints = {
  compactWidthMax: 600,
  mediumWidthMax: 840,
  largeWidthMin: 1200,
  compactHeightMax: 500,
  maxSlabLandscapeHeight: 450,
  expandedHeightMin: 780,
  minRailLandscapeWidth: 480,
  minStatusStripWidth: 24,
  symmetricInsetTolerance: 4,

  phoneReferenceWidth: 393,
  minReferenceWidth: 300,
  maxReferenceWidth: 420,

  maxContentWidth: 720,
  maxReadingWidth: 560,
  maxListWidth: 640,
  maxDialogWidth: 440,
  maxBottomSheetWidth: 480,
  maxPaneWidth: 440,
  paneGap: 24,
  twoColumnMinWidth: 720,
  twoPaneMinWidth: 600,
  navigationRailWidth: 72,
  minPaneWidth: 240,

  widthClassOf(width: number): WindowWidthClass {
    if (width < this.compactWidthMax) return 'compact';
    if (width < this.mediumWidthMax) return 'medium';
    return 'expanded';
  },

  heightClassOf(height: number): WindowHeightClass {
    if (height < this.compactHeightMax) return 'compact';
    if (height < this.expandedHeightMin) return 'medium';
    return 'expanded';
  },

  referenceMobileWidthOf(width: number, height: number): number {
    return Math.min(
      Math.max(Math.min(width, height * 0.62), this.minReferenceWidth),
      this.maxReferenceWidth,
    );
  },

  scaleOf(width: number, height: number): number {
    return this.referenceMobileWidthOf(width, height) / this.phoneReferenceWidth;
  },

  centeredInsetOf(width: number, cap: number, minInset = 16): number {
    return Math.max(minInset, (width - cap) / 2);
  },

  isTwoPaneOf(width: number): boolean {
    return width >= this.twoPaneMinWidth;
  },

  isSidePaneOf(width: number, height: number): boolean {
    return width >= this.mediumWidthMax || (width >= this.twoPaneMinWidth && width > height);
  },

  /** Portrait tablets and unfolded foldables stay single-column by default. */
  isTwoColumnOf(width: number, height: number, horizontalInset = 0): boolean {
    const usable = Math.max(0, width - horizontalInset);
    return width > height && usable >= this.twoColumnMinWidth;
  },

  isSlabPhoneOf(width: number, height: number): boolean {
    const shortest = Math.min(width, height);
    return shortest < this.maxSlabLandscapeHeight;
  },

  statusStripEdgeOf(leftInset: number, rightInset: number): NavigationRailEdge | null {
    const hasLeft = leftInset >= this.minStatusStripWidth;
    const hasRight = rightInset >= this.minStatusStripWidth;
    if (hasLeft && !hasRight) return 'left';
    if (hasRight && !hasLeft) return 'right';
    if (hasLeft && hasRight && Math.abs(leftInset - rightInset) >= this.symmetricInsetTolerance) {
      return leftInset > rightInset ? 'left' : 'right';
    }
    return null;
  },

  navigationRailEdgeOf(options: {
    width: number;
    height: number;
    leftInset?: number;
    rightInset?: number;
    preferredEdge?: NavigationRailEdge | null;
    hasFold?: boolean;
    cameraEdge?: NavigationRailEdge | null;
  }): NavigationRailEdge | null {
    const {
      width,
      height,
      leftInset = 0,
      rightInset = 0,
      preferredEdge = null,
      hasFold = false,
      cameraEdge = null,
    } = options;
    const stripEdge = this.statusStripEdgeOf(leftInset, rightInset);
    const isCompactLandscape =
      width > height &&
      this.heightClassOf(height) === 'compact' &&
      width >= this.minRailLandscapeWidth;
    const isLandscapeRail =
      width > height && (width >= this.compactWidthMax || isCompactLandscape);

    if (isLandscapeRail) {
      const isSlabLandscape =
        !hasFold &&
        this.heightClassOf(height) === 'compact' &&
        height < this.maxSlabLandscapeHeight &&
        width >= this.minRailLandscapeWidth;
      if (isSlabLandscape) {
        if (!cameraEdge) return 'right';
        return cameraEdge === 'left' ? 'right' : 'left';
      }
      if (preferredEdge ?? stripEdge) return preferredEdge ?? stripEdge;
      return cameraEdge === 'right' ? 'left' : 'right';
    }

    if (width < this.maxSlabLandscapeHeight || this.heightClassOf(height) === 'expanded') {
      return null;
    }
    return preferredEdge ?? stripEdge;
  },

  isFoldingFeature(feature: DisplayFeature): boolean {
    return feature.type === 'hinge' || feature.type === 'fold';
  },

  isSeparatingFeature(feature: DisplayFeature): boolean {
    const isNonEmpty = feature.bounds.width > 0 || feature.bounds.height > 0;
    return feature.state === 'postureHalfOpened' || (feature.type === 'hinge' && isNonEmpty);
  },

  splitFeatureOf(
    features: DisplayFeature[],
    width: number,
    height: number,
    vertical: boolean,
  ): DisplayFeature | null {
    for (const feature of features) {
      if (!this.isSeparatingFeature(feature)) continue;
      if (!this.isFoldingFeature(feature)) continue;
      const isVertical = feature.bounds.width < feature.bounds.height;
      if (isVertical !== vertical) continue;
      const span = vertical ? feature.bounds.height : feature.bounds.width;
      const axis = vertical ? height : width;
      if (axis <= 0 || span < axis * 0.5) continue;
      return feature;
    }
    return null;
  },

  verticalDisplayFeatureOf(features: DisplayFeature[], width: number, height: number): DisplayFeature | null {
    return this.splitFeatureOf(features, width, height, true);
  },

  horizontalDisplayFeatureOf(features: DisplayFeature[], width: number, height: number): DisplayFeature | null {
    return this.splitFeatureOf(features, width, height, false);
  },

  postureOf(features: DisplayFeature[], width: number, height: number): DeviceFoldPosture {
    const v = this.verticalDisplayFeatureOf(features, width, height);
    if (v && v.state === 'postureHalfOpened') return 'bookHalfOpened';
    const h = this.horizontalDisplayFeatureOf(features, width, height);
    if (h && h.state === 'postureHalfOpened') return 'tabletopHalfOpened';
    return 'flat';
  },

  remainingFeaturesFor(
    features: DisplayFeature[],
    consumed: DisplayFeature,
    shiftX: number,
    paneWidth: number,
  ): DisplayFeature[] {
    const remaining: DisplayFeature[] = [];
    for (const f of features) {
      if (
        f.type === consumed.type &&
        f.state === consumed.state &&
        f.bounds.x === consumed.bounds.x &&
        f.bounds.y === consumed.bounds.y &&
        f.bounds.width === consumed.bounds.width &&
        f.bounds.height === consumed.bounds.height
      ) {
        continue;
      }
      const shiftedX = f.bounds.x - shiftX;
      if (shiftedX + f.bounds.width < 0 || shiftedX > paneWidth) continue;
      remaining.push({
        ...f,
        bounds: { ...f.bounds, x: shiftedX },
      });
    }
    return remaining;
  },

  resolvePaneConfinement(options: {
    width: number;
    height: number;
    leftInset?: number;
    rightInset?: number;
    features: DisplayFeature[];
  }): PaneConfinement | null {
    const { width, height, leftInset = 0, rightInset = 0, features } = options;
    const feature = this.verticalDisplayFeatureOf(features, width, height);
    if (!feature) return null;
    const featureRight = feature.bounds.x + feature.bounds.width;
    const rightWidth = Math.max(0, width - featureRight);
    const leftWidth = Math.max(0, feature.bounds.x);
    const rightUsable = Math.max(0, rightWidth - rightInset);
    const leftUsable = Math.max(0, leftWidth - leftInset);
    const useRightPane = rightUsable >= leftUsable;
    const paneWidth = useRightPane ? rightWidth : leftWidth;
    const usablePaneWidth = useRightPane ? rightUsable : leftUsable;
    if (usablePaneWidth < this.minPaneWidth) return null;

    const shiftX = useRightPane ? featureRight : 0;
    return {
      leftInset: useRightPane ? featureRight : 0,
      rightInset: useRightPane ? 0 : Math.max(0, width - feature.bounds.x),
      paneWidth,
      useRightPane,
      remainingFeatures: this.remainingFeaturesFor(features, feature, shiftX, paneWidth),
    };
  },
};

export const FoldableMotion = {
  layoutDurationMs: 280,
  chromeDurationMs: 240,
  contentSwitchDurationMs: 220,

  quantizedCacheExtent(
    logicalSize: number,
    pixelRatio: number,
    step = 128,
    maxExtent?: number,
  ): number | null {
    if (!Number.isFinite(logicalSize) || logicalSize <= 0 || !Number.isFinite(pixelRatio) || pixelRatio <= 0) {
      return null;
    }
    const safeStep = Math.max(1, step);
    const raw = Math.ceil(logicalSize * pixelRatio);
    const bucket = Math.floor((raw + safeStep - 1) / safeStep) * safeStep;
    const clamped = maxExtent !== undefined ? Math.min(bucket, maxExtent) : bucket;
    return Math.max(1, clamped);
  },

  useReducedMotion(): boolean {
    const [reduceMotion, setReduceMotion] = useState(false);
    useEffect(() => {
      let mounted = true;
      AccessibilityInfo.isReduceMotionEnabled().then((enabled) => {
        if (mounted) setReduceMotion(enabled);
      });
      const sub = AccessibilityInfo.addEventListener('reduceMotionChanged', (enabled) => {
        if (mounted) setReduceMotion(enabled);
      });
      return () => {
        mounted = false;
        sub.remove();
      };
    }, []);
    return reduceMotion;
  },
};

export interface FoldableContextValue {
  windowWidth: number;
  windowHeight: number;
  insets: EdgeInsets;
  geometry: FoldGeometry;
  widthClass: WindowWidthClass;
  heightClass: WindowHeightClass;
  posture: DeviceFoldPosture;
  isTwoColumn: boolean;
  isSidePane: boolean;
  isLargeScreen: boolean;
  separatingVerticalFeature: DisplayFeature | null;
  separatingHorizontalFeature: DisplayFeature | null;
  navigationRailEdge: NavigationRailEdge | null;
  prefersNavigationRail: boolean;
  referenceMobileWidth: number;
  contentScale: number;
}

const FoldableContext = createContext<FoldableContextValue | null>(null);

export interface FoldableProviderProps {
  children: React.ReactNode;
  insets?: EdgeInsets;
  geometryOverride?: FoldGeometry;
}

export function FoldableProvider({
  children,
  insets = ZERO_INSETS,
  geometryOverride,
}: FoldableProviderProps): React.ReactElement {
  const { width, height } = useWindowDimensions();
  const [nativeGeometry, setNativeGeometry] = useState<FoldGeometry>(EMPTY_FOLD_GEOMETRY);

  useEffect(() => {
    if (geometryOverride) return;
    const mod = NativeModules.FoldGeometryModule;
    if (!mod) return;

    let active = true;
    if (typeof mod.getCurrentFoldGeometry === 'function') {
      mod.getCurrentFoldGeometry().then((raw: unknown) => {
        if (active) setNativeGeometry(parseFoldGeometryEvent(raw));
      }).catch(() => {});
    }
    const emitter = new NativeEventEmitter(mod);
    const sub = emitter.addListener('foldGeometryChanged', (raw: unknown) => {
      if (active) setNativeGeometry(parseFoldGeometryEvent(raw));
    });
    return () => {
      active = false;
      sub.remove();
    };
  }, [geometryOverride]);

  const geometry = geometryOverride ?? nativeGeometry;
  const value = useMemo<FoldableContextValue>(() => {
    const hasFold =
      geometry.hingeStatus !== 'unknown' ||
      geometry.regions.length > 0 ||
      geometry.verticalBarEdge !== null ||
      geometry.displayFeatures.some((f) => FoldableBreakpoints.isFoldingFeature(f));
    const navigationRailEdge = FoldableBreakpoints.navigationRailEdgeOf({
      width,
      height,
      leftInset: insets.left,
      rightInset: insets.right,
      preferredEdge: verticalBarEdgeFor(geometry),
      hasFold,
      cameraEdge: geometry.cameraEdge,
    });
    return {
      windowWidth: width,
      windowHeight: height,
      insets,
      geometry,
      widthClass: FoldableBreakpoints.widthClassOf(width),
      heightClass: FoldableBreakpoints.heightClassOf(height),
      posture: FoldableBreakpoints.postureOf(geometry.displayFeatures, width, height),
      isTwoColumn: FoldableBreakpoints.isTwoColumnOf(width, height, insets.left + insets.right),
      isSidePane: FoldableBreakpoints.isSidePaneOf(width, height),
      isLargeScreen: width >= FoldableBreakpoints.largeWidthMin,
      separatingVerticalFeature: FoldableBreakpoints.verticalDisplayFeatureOf(
        geometry.displayFeatures,
        width,
        height,
      ),
      separatingHorizontalFeature: FoldableBreakpoints.horizontalDisplayFeatureOf(
        geometry.displayFeatures,
        width,
        height,
      ),
      navigationRailEdge,
      prefersNavigationRail: navigationRailEdge !== null,
      referenceMobileWidth: FoldableBreakpoints.referenceMobileWidthOf(width, height),
      contentScale: FoldableBreakpoints.scaleOf(width, height),
    };
  }, [width, height, insets, geometry]);

  return <FoldableContext.Provider value={value}>{children}</FoldableContext.Provider>;
}

export function useFoldable(): FoldableContextValue {
  const ctx = useContext(FoldableContext);
  if (!ctx) {
    throw new Error('useFoldable must be used inside <FoldableProvider>.');
  }
  return ctx;
}

export function FoldPaneConfiner({
  children,
  style,
}: {
  children: React.ReactNode;
  style?: ViewStyle;
}): React.ReactElement {
  const current = useFoldable();
  const confinement = FoldableBreakpoints.resolvePaneConfinement({
    width: current.windowWidth,
    height: current.windowHeight,
    leftInset: current.insets.left,
    rightInset: current.insets.right,
    features: current.geometry.displayFeatures,
  });

  const scoped = useMemo<FoldableContextValue>(() => {
    if (!confinement) return current;
    const nextInsets: EdgeInsets = {
      ...current.insets,
      left: confinement.useRightPane ? 0 : current.insets.left,
      right: confinement.useRightPane ? current.insets.right : 0,
    };
    const nextGeometry: FoldGeometry = {
      ...current.geometry,
      displayFeatures: confinement.remainingFeatures,
    };
    return {
      ...current,
      windowWidth: confinement.paneWidth,
      widthClass: FoldableBreakpoints.widthClassOf(confinement.paneWidth),
      isSidePane: FoldableBreakpoints.isSidePaneOf(confinement.paneWidth, current.windowHeight),
      isLargeScreen: confinement.paneWidth >= FoldableBreakpoints.largeWidthMin,
      insets: nextInsets,
      geometry: nextGeometry,
      separatingVerticalFeature: null,
      isTwoColumn: FoldableBreakpoints.isTwoColumnOf(
        confinement.paneWidth,
        current.windowHeight,
        nextInsets.left + nextInsets.right,
      ),
    };
  }, [current, confinement]);

  // React Native swaps left/right styles in RTL; the hinge does not move.
  const swapped = I18nManager.isRTL && I18nManager.doLeftAndRightSwapInRTL;
  const leftPad = confinement?.leftInset ?? 0;
  const rightPad = confinement?.rightInset ?? 0;

  return (
    <View
      style={[
        styles.flex,
        style,
        confinement
          ? {
              paddingLeft: swapped ? rightPad : leftPad,
              paddingRight: swapped ? leftPad : rightPad,
            }
          : null,
      ]}
    >
      <FoldableContext.Provider value={scoped}>{children}</FoldableContext.Provider>
    </View>
  );
}

export function ResponsiveContentBody({
  children,
  maxWidth = FoldableBreakpoints.maxReadingWidth,
  style,
}: {
  children: React.ReactNode;
  maxWidth?: number;
  style?: ViewStyle;
}): React.ReactElement {
  return (
    <ScrollView contentContainerStyle={styles.scrollContent} style={styles.flex}>
      <View style={[styles.centeredColumn, { maxWidth }, style]}>{children}</View>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  flex: { flex: 1 },
  scrollContent: { flexGrow: 1, alignItems: 'center' },
  centeredColumn: { width: '100%' },
});
