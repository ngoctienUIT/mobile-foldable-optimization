import React from 'react';
import { I18nManager, StyleSheet, View } from 'react-native';
import renderer, { act } from 'react-test-renderer';
import {
  FoldableBreakpoints,
  FoldableMotion,
  FoldableProvider,
  FoldPaneConfiner,
  foldGeometryToDisplayFeatures,
  parseFoldGeometryEvent,
  verticalBarEdgeFor,
  type DisplayFeature,
} from '../foldableCore';

export const FOLDABLE_TEST_VIEWPORTS = [
  { name: 'Flip cover', width: 340, height: 420 },
  { name: 'Slab iPhone', width: 393, height: 852 },
  { name: 'iPhone Pro', width: 402, height: 874 },
  { name: 'Android Flip tabletop', width: 412, height: 915 },
  { name: 'iPhone Duo outer portrait', width: 466, height: 678 },
  { name: 'iPhone Duo outer landscape', width: 678, height: 466 },
  { name: 'iPhone Duo inner portrait', width: 669, height: 951 },
  { name: 'iPhone Duo inner landscape', width: 951, height: 669 },
  { name: 'Android book half-opened', width: 740, height: 840 },
  { name: 'Surface Duo flat hinge', width: 700, height: 840 },
  { name: 'iPhone Duo Split View', width: 475, height: 669 },
  { name: 'Slab iPhone landscape', width: 852, height: 393 },
  { name: 'Compact Android landscape', width: 640, height: 360 },
  { name: 'iPad portrait', width: 1024, height: 1366 },
  { name: 'Android tablet / DeX', width: 1280, height: 800 },
] as const;

describe('FoldableBreakpoints & bridge parsing', () => {
  it('keeps portrait tablets and unfolded foldables single-column', () => {
    expect(FoldableBreakpoints.isTwoColumnOf(669, 951, 85)).toBe(false);
    expect(FoldableBreakpoints.isTwoColumnOf(1024, 1366, 0)).toBe(false);
    expect(FoldableBreakpoints.isTwoColumnOf(951, 669, 85)).toBe(true);
    expect(FoldableBreakpoints.isTwoColumnOf(1280, 800, 0)).toBe(true);
  });

  it('treats flat physical hinges as separating but flat folds as non-separating', () => {
    const flatFold: DisplayFeature = {
      bounds: { x: 349, y: 0, width: 2, height: 840 },
      type: 'fold',
      state: 'postureFlat',
    };
    const flatHinge: DisplayFeature = {
      bounds: { x: 340, y: 0, width: 20, height: 840 },
      type: 'hinge',
      state: 'postureFlat',
    };
    expect(FoldableBreakpoints.isSeparatingFeature(flatFold)).toBe(false);
    expect(FoldableBreakpoints.isSeparatingFeature(flatHinge)).toBe(true);
  });

  it('parses iOS bridge payloads and flips logical bar edge in RTL', () => {
    const geometry = parseFoldGeometryEvent({
      hingeStatus: 'partiallyOpen',
      verticalBarEdge: 'trailing',
      regions: [{ division: true, active: true, x: 455, y: 0, width: 40, height: 669 }],
    });
    expect(geometry.displayFeatures).toHaveLength(1);
    expect(verticalBarEdgeFor(geometry, false)).toBe('right');
    expect(verticalBarEdgeFor(geometry, true)).toBe('left');
    expect(foldGeometryToDisplayFeatures('closed', geometry.regions)).toHaveLength(0);
  });

  it('confines to larger usable pane and skips narrow panes', () => {
    const result = FoldableBreakpoints.resolvePaneConfinement({
      width: 700,
      height: 840,
      features: [
        { bounds: { x: 340, y: 0, width: 20, height: 840 }, type: 'hinge', state: 'postureFlat' },
        { bounds: { x: 650, y: 0, width: 40, height: 40 }, type: 'cutout', state: 'unknown' },
      ],
    });
    expect(result).not.toBeNull();
    expect(result?.useRightPane).toBe(true);
    expect(result?.leftInset).toBe(360);
    expect(result?.remainingFeatures).toHaveLength(1);
    expect(result?.remainingFeatures[0].bounds.x).toBe(290);

    const tooNarrow = FoldableBreakpoints.resolvePaneConfinement({
      width: 520,
      height: 800,
      rightInset: 85,
      features: [
        { bounds: { x: 220, y: 0, width: 20, height: 800 }, type: 'hinge', state: 'postureFlat' },
      ],
    });
    expect(tooNarrow).toBeNull();
  });

  it('computes navigation rail edge across canonical postures', () => {
    expect(
      FoldableBreakpoints.navigationRailEdgeOf({
        width: 466,
        height: 678,
        rightInset: 85,
        preferredEdge: 'right',
        hasFold: true,
      }),
    ).toBe('right');
    expect(
      FoldableBreakpoints.navigationRailEdgeOf({
        width: 669,
        height: 951,
        rightInset: 85,
        preferredEdge: 'right',
        hasFold: true,
      }),
    ).toBeNull();
    expect(
      FoldableBreakpoints.navigationRailEdgeOf({
        width: 852,
        height: 393,
        leftInset: 59,
        rightInset: 59,
        hasFold: false,
        cameraEdge: 'right',
      }),
    ).toBe('left');
  });

  it('quantizes image cache extents and bounds reference widths', () => {
    expect(FoldableMotion.quantizedCacheExtent(100, 2, 64)).toBe(256);
    expect(FoldableMotion.quantizedCacheExtent(0, 2)).toBeNull();
    for (const vp of FOLDABLE_TEST_VIEWPORTS) {
      const ref = FoldableBreakpoints.referenceMobileWidthOf(vp.width, vp.height);
      expect(ref).toBeGreaterThanOrEqual(300);
      expect(ref).toBeLessThanOrEqual(420);
    }
  });
});

describe('FoldPaneConfiner', () => {
  const original = { rtl: I18nManager.isRTL, swap: I18nManager.doLeftAndRightSwapInRTL };
  afterEach(() => {
    I18nManager.isRTL = original.rtl;
    I18nManager.doLeftAndRightSwapInRTL = original.swap;
  });

  // The hinge is physical, so the gap must stay on the same side in both.
  it.each([
    [false, 'paddingLeft'],
    [true, 'paddingRight'], // React Native swaps it back to the left edge
  ])('keeps the right pane when isRTL is %s', (rtl, side) => {
    I18nManager.isRTL = rtl;
    I18nManager.doLeftAndRightSwapInRTL = true;
    // The jest preset reports a 750 x 1334 window.
    const geometry = parseFoldGeometryEvent({
      hingeStatus: 'partiallyOpen',
      regions: [
        { division: true, active: true, x: 300, y: 0, width: 20, height: 1334 },
      ],
    });
    let tree!: renderer.ReactTestRenderer;
    act(() => {
      tree = renderer.create(
        <FoldableProvider geometryOverride={geometry}>
          <FoldPaneConfiner>
            <View testID="child" />
          </FoldPaneConfiner>
        </FoldableProvider>,
      );
    });
    const pane = tree.root.findByType(FoldPaneConfiner).findAllByType(View)[0];
    const style = StyleSheet.flatten(pane.props.style) as Record<string, number>;
    expect(style[side]).toBe(320);
    expect(style.paddingLeft + style.paddingRight).toBe(320);
  });
});
