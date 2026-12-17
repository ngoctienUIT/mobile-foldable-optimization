#!/usr/bin/env bash
set -uo pipefail

PROJECT_ROOT="${1:-.}"
if [ ! -d "$PROJECT_ROOT" ]; then
  echo "Error: directory not found: $PROJECT_ROOT" >&2
  exit 1
fi

cd "$PROJECT_ROOT" || exit 1

echo "============================================================"
echo " Flutter Foldable & Dual-Screen Audit: $(pwd)"
echo "============================================================"

print_hits() {
  local label="$1"
  local hits="$2"
  if [ -n "$hits" ]; then
    echo "  $label"
    echo "$hits" | head -n 15 | sed 's/^/    /'
  fi
}

echo ""
echo "[1/8] Android Manifest (android/app/src/main/AndroidManifest.xml)"
MANIFEST="android/app/src/main/AndroidManifest.xml"
if [ -f "$MANIFEST" ]; then
  SCREEN_ORIENT=$(grep -n "screenOrientation" "$MANIFEST" || true)
  if [ -n "$SCREEN_ORIENT" ]; then
    print_hits "[WARN] screenOrientation lock found (blocks unfolding/rotation on foldables):" "$SCREEN_ORIENT"
  else
    echo "  [OK] No screenOrientation lock found"
  fi

  if grep -q 'resizeableActivity="true"' "$MANIFEST"; then
    echo "  [OK] resizeableActivity=\"true\" present"
  else
    echo "  [WARN] Missing android:resizeableActivity=\"true\""
  fi

  CONFIG_CHANGES=$(grep -n "configChanges" "$MANIFEST" || true)
  if [ -n "$CONFIG_CHANGES" ]; then
    MISSING=""
    for flag in orientation screenSize smallestScreenSize screenLayout density uiMode; do
      if ! echo "$CONFIG_CHANGES" | grep -q "$flag"; then
        MISSING="$MISSING $flag"
      fi
    done
    if [ -n "$MISSING" ]; then
      echo "  [WARN] android:configChanges missing:$MISSING"
    else
      echo "  [OK] android:configChanges includes all fold/resize flags"
    fi
  else
    echo "  [WARN] No android:configChanges found"
  fi

  ASPECT_LOCK=$(grep -nE "maxAspectRatio|minAspectRatio" "$MANIFEST" || true)
  if [ -n "$ASPECT_LOCK" ]; then
    print_hits "[WARN] Aspect ratio restriction found:" "$ASPECT_LOCK"
  fi
else
  echo "  [SKIP] $MANIFEST not found"
fi

echo ""
echo "[2/8] iOS Info.plist & Native Fold Bridge"
PLISTS=$(find ios -maxdepth 3 -name "Info.plist" 2>/dev/null || true)
if [ -n "$PLISTS" ]; then
  for plist in $PLISTS; do
    if grep -q "NSExtension" "$plist"; then
      continue
    fi
    echo "  Checking $plist:"
    if grep -q "UIInterfaceOrientationLandscapeLeft" "$plist" && grep -q "UIInterfaceOrientationLandscapeRight" "$plist"; then
      echo "    [OK] Landscape orientations enabled"
    else
      echo "    [WARN] Missing LandscapeLeft/LandscapeRight in UISupportedInterfaceOrientations"
    fi
    if grep -q "UIInterfaceOrientationPortraitUpsideDown" "$plist"; then
      echo "    [OK] PortraitUpsideDown enabled (required for 4-way unfolded iPhone Duo rotation)"
    else
      echo "    [WARN] Missing UIInterfaceOrientationPortraitUpsideDown in UISupportedInterfaceOrientations"
    fi
    if grep -A1 "UIRequiresFullScreen" "$plist" | grep -q "<true/>"; then
      echo "    [WARN] UIRequiresFullScreen is true (blocks split-screen / multi-window)"
    fi
  done
  SWIFT_BRIDGE=$(find ios -maxdepth 3 -name "*FoldGeometry*" 2>/dev/null || true)
  if [ -n "$SWIFT_BRIDGE" ]; then
    echo "  [OK] iOS fold bridge found: $SWIFT_BRIDGE"
  else
    echo "  [WARN] No FoldGeometryChannel.swift found (iOS foldables will not report DisplayFeatures)"
  fi
else
  echo "  [SKIP] No ios/*/Info.plist found"
fi

echo ""
echo "[3/8] Dart Orientation Locks (lib/)"
if [ -d "lib" ]; then
  ORIENT_CALLS=$(grep -rn --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "setPreferredOrientations" lib/ 2>/dev/null || true)
  if [ -n "$ORIENT_CALLS" ]; then
    print_hits "[WARN] setPreferredOrientations calls (verify not locked to portrait on shortestSide >= 600):" "$ORIENT_CALLS"
  else
    echo "  [OK] No hardcoded setPreferredOrientations calls"
  fi
fi

echo ""
echo "[4/8] Static / Non-Reactive Sizing Anti-Patterns (lib/)"
if [ -d "lib" ]; then
  SCREENUTIL=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "ScreenUtilInit|ScreenUtil\(\)|[0-9]\.(w|h|sp|r)\b" lib/ 2>/dev/null | grep -v "\.g\.dart" | grep -v "\.freezed\.dart" || true)
  WPHP=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "\b(wp|hp)\(" lib/ 2>/dev/null | grep -v "\.g\.dart" || true)
  MQ_SIZE=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "MediaQuery\.of\([^)]*\)\.size|window\.physicalSize" lib/ 2>/dev/null || true)
  if [ -n "$SCREENUTIL" ]; then
    print_hits "[WARN] flutter_screenutil usage (can over-scale 2x+ on unfolded screens unless clamped):" "$SCREENUTIL"
  fi
  if [ -n "$WPHP" ]; then
    print_hits "[WARN] Global wp()/hp() helpers (often cache initial screen size):" "$WPHP"
  fi
  if [ -n "$MQ_SIZE" ]; then
    print_hits "[WARN] MediaQuery.of(...).size / window.physicalSize (prefer MediaQuery.sizeOf(context)):" "$MQ_SIZE"
  fi
  if [ -z "$SCREENUTIL" ] && [ -z "$WPHP" ] && [ -z "$MQ_SIZE" ]; then
    echo "  [OK] No static sizing anti-patterns detected"
  fi
fi

echo ""
echo "[5/8] DisplayFeature & Separating Hinge Handling (lib/)"
if [ -d "lib" ]; then
  DF_HITS=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "displayFeatures|DisplayFeature|isSeparatingFeature|FoldPaneConfiner" lib/ 2>/dev/null || true)
  if [ -n "$DF_HITS" ]; then
    echo "  [OK] DisplayFeature handling present ($(echo "$DF_HITS" | wc -l | tr -d ' ') references)"
    if ! grep -rnq --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "isSeparatingFeature" lib/ 2>/dev/null; then
      echo "  [WARN] isSeparatingFeature not found: verify flat DisplayFeatureType.hinge (Surface Duo) is not ignored"
    fi
  else
    echo "  [WARN] No DisplayFeature / hinge handling found in lib/"
  fi
fi

echo ""
echo "[6/8] Navigation Chrome (lib/)"
if [ -d "lib" ]; then
  NAV_BARS=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "BottomNavigationBar|NavigationBar|bottomNavigationBar:" lib/ 2>/dev/null || true)
  NAV_RAILS=$(grep -rn --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "NavigationRail" lib/ 2>/dev/null || true)
  if [ -n "$NAV_BARS" ] && [ -z "$NAV_RAILS" ]; then
    print_hits "[WARN] Bottom navigation bars found without NavigationRail adaptation for wide/landscape:" "$NAV_BARS"
  else
    print_hits "[INFO] Bottom navigation bars:" "$NAV_BARS"
    print_hits "[INFO] NavigationRail usages:" "$NAV_RAILS"
  fi
fi

echo ""
echo "[7/8] Raw Overlays Bypassing DisplayFeatureSubScreen (lib/)"
if [ -d "lib" ]; then
  OVERLAYS=$(grep -rnE --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "\bOverlayEntry\b|\bshowGeneralDialog\b" lib/ 2>/dev/null || true)
  if [ -n "$OVERLAYS" ]; then
    print_hits "[WARN] Raw OverlayEntry / showGeneralDialog (must manually confine clear of separating hinges):" "$OVERLAYS"
  else
    echo "  [OK] No raw OverlayEntry or showGeneralDialog found"
  fi
fi

echo ""
echo "[8/8] Foldable Widget & Unit Tests (test/)"
if [ -d "test" ]; then
  TEST_DF=$(grep -rln --include='*.dart' --exclude-dir=build --exclude-dir=.dart_tool "displayFeatures" test/ 2>/dev/null || true)
  if [ -n "$TEST_DF" ]; then
    print_hits "[OK] Tests covering displayFeatures:" "$TEST_DF"
  else
    echo "  [WARN] No tests in test/ simulate tester.view.displayFeatures"
  fi
else
  echo "  [SKIP] test/ directory not found"
fi

echo ""
echo "Audit complete."
exit 0
