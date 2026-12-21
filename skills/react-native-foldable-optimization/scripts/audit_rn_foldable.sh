#!/usr/bin/env bash
set -uo pipefail

PROJECT_ROOT="${1:-.}"
if [ ! -d "$PROJECT_ROOT" ]; then
  echo "Error: directory not found: $PROJECT_ROOT" >&2
  exit 1
fi

cd "$PROJECT_ROOT" || exit 1

WARN_COUNT=0

warn() {
  WARN_COUNT=$((WARN_COUNT + 1))
  echo "  [WARN] $1"
}

print_hits() {
  local label="$1"
  local hits="$2"
  local is_warn="${3:-0}"
  if [ -n "$hits" ]; then
    if [ "$is_warn" = "1" ]; then
      warn "$label"
    else
      echo "  [INFO] $label"
    fi
    echo "$hits" | head -n 15 | sed 's/^/    /'
    local total
    total=$(echo "$hits" | wc -l | tr -d ' ')
    if [ "$total" -gt 15 ]; then echo "    ... and $((total - 15)) more"; fi
  fi
}

# Prints one plist array. iPhones (iPhone Duo included) read the base key and
# only iPads read `~ipad`, so searching the whole file hides a locked iPhone.
plist_array() {
  awk -v key="<key>$2</key>" '
    index($0, key) { on = 1; next }
    on && /<\/array>|<array\/>/ { exit }
    on { print }
  ' "$1"
}

# check_orientations <label> <text holding the orientation names>
check_orientations() {
  local missing="" o
  for o in Portrait PortraitUpsideDown LandscapeLeft LandscapeRight; do
    if ! echo "$2" | grep -qE "UIInterfaceOrientation${o}([^A-Za-z]|\$)"; then missing="$missing $o"; fi
  done
  if [ -n "$missing" ]; then
    warn "$1 is missing:$missing"
  else
    echo "    [OK] $1 has all 4 orientations"
  fi
}

# check_plist_orientations <plist> <pbxproj files>
check_plist_orientations() {
  local key="UISupportedInterfaceOrientations" base ipad generated
  base=$(plist_array "$1" "$key")
  ipad=$(plist_array "$1" "$key~ipad")
  if [ -n "$base" ]; then
    check_orientations "iPhone array $key in $1" "$base"
  else
    # Projects that generate their Info.plist keep the list in build settings.
    generated=$(grep -hE "INFOPLIST_KEY_${key}(_iPhone)? =" $2 /dev/null 2>/dev/null | sort -u || true)
    if [ -n "$generated" ]; then
      while IFS= read -r line; do
        check_orientations "iPhone build setting INFOPLIST_KEY_$key" "$line"
      done <<< "$generated"
    else
      warn "No $key for iPhone in $1 or in the build settings"
    fi
  fi
  if [ -n "$ipad" ]; then check_orientations "iPad array $key~ipad in $1" "$ipad"; fi
}

echo "============================================================"
echo " React Native / Expo Foldable Audit: $(pwd)"
echo "============================================================"

# From the root: the default template keeps App.tsx there.
JS_DIRS=""
if [ -f "package.json" ]; then JS_DIRS="."; fi

search_js() {
  local pattern="$1"
  if [ -z "$JS_DIRS" ]; then return 0; fi
  grep -rnE --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' \
    --exclude-dir=node_modules --exclude-dir=__tests__ --exclude-dir=android --exclude-dir=ios \
    --exclude-dir=build --exclude-dir=dist --exclude-dir=coverage --exclude-dir=.expo "$pattern" $JS_DIRS 2>/dev/null || true
}

echo ""
echo "[1/10] Android Manifest & Expo Config"
MANIFEST="android/app/src/main/AndroidManifest.xml"
if [ -f "$MANIFEST" ]; then
  SCREEN_ORIENT=$(grep -n "screenOrientation" "$MANIFEST" || true)
  print_hits "screenOrientation lock in AndroidManifest.xml:" "$SCREEN_ORIENT" 1
  RESIZE_COUNT=$(grep -c 'resizeableActivity="true"' "$MANIFEST" || true)
  if [ "${RESIZE_COUNT:-0}" -ge 2 ]; then
    echo "  [OK] resizeableActivity=\"true\" present on application and activity"
  else
    warn "Ensure android:resizeableActivity=\"true\" is set on both <application> and <activity>"
  fi
  if grep -q 'windowSoftInputMode="adjustResize"' "$MANIFEST"; then
    echo "  [OK] windowSoftInputMode=\"adjustResize\" present"
  else
    warn "Missing android:windowSoftInputMode=\"adjustResize\" on main <activity>"
  fi
else
  echo "  [SKIP] $MANIFEST not found"
fi

for cfg in app.json app.config.js app.config.ts; do
  if [ -f "$cfg" ]; then
    echo "  Checking $cfg:"
    if grep -qE '"orientation"\s*:\s*"portrait"|orientation:\s*["'\'']portrait["'\'']' "$cfg"; then
      warn "$cfg locks orientation to portrait (use \"default\")"
    else
      echo "    [OK] No portrait orientation lock in $cfg"
    fi
    if grep -qE '"supportsTablet"\s*:\s*false|supportsTablet:\s*false' "$cfg"; then
      warn "$cfg disables iOS tablet/large-screen support (set supportsTablet: true)"
    fi
  fi
done

echo ""
echo "[2/10] iOS Info.plist, Xcode Project & Native Bridge"
PLISTS=$(find ios -maxdepth 3 -name "Info.plist" 2>/dev/null || true)
PBXPROJS=$(find ios -maxdepth 2 -name "project.pbxproj" 2>/dev/null || true)
if [ -n "$PLISTS" ]; then
  for plist in $PLISTS; do
    if grep -q "NSExtension" "$plist"; then continue; fi
    echo "  Checking $plist:"
    check_plist_orientations "$plist" "$PBXPROJS"
    if grep -A1 "UIRequiresFullScreen" "$plist" | grep -q "<true/>"; then
      warn "UIRequiresFullScreen is true in $plist (blocks Split View / multi-window)"
    fi
  done

  for pbx in $PBXPROJS; do
    if grep -qE 'TARGETED_DEVICE_FAMILY = 1;|TARGETED_DEVICE_FAMILY = "1";' "$pbx"; then
      warn "TARGETED_DEVICE_FAMILY is iPhone-only (1) in $pbx; set \"1,2\""
    else
      echo "  [OK] TARGETED_DEVICE_FAMILY supports large screens in $pbx"
    fi
  done

  IOS_BRIDGE=$(find ios -maxdepth 3 -name "*FoldGeometry*.swift" 2>/dev/null || true)
  if [ -n "$IOS_BRIDGE" ]; then
    BASE=$(basename "$(echo "$IOS_BRIDGE" | head -n 1)")
    if [ -n "$PBXPROJS" ] && grep -q "$BASE" $PBXPROJS; then
      echo "  [OK] $BASE is registered in project.pbxproj"
    else
      warn "$BASE exists on disk but is NOT registered in project.pbxproj"
    fi
  else
    warn "No iOS FoldGeometryModule.swift found"
  fi
else
  echo "  [SKIP] No ios/*/Info.plist found"
fi

echo ""
echo "[3/10] Static Dimensions.get('window'|'screen')"
if [ -n "$JS_DIRS" ]; then
  DIMS=$(search_js "Dimensions\.get\(['\"](window|screen)['\"]\)")
  if [ -n "$DIMS" ]; then
    print_hits "Static Dimensions.get() calls (replace with useWindowDimensions()):" "$DIMS" 1
  else
    echo "  [OK] No static Dimensions.get() calls found"
  fi
else
  echo "  [SKIP] No package.json found"
fi

echo ""
echo "[4/10] Hardcoded Scaling Libraries & Device Sniffing"
if [ -n "$JS_DIRS" ]; then
  SCALE_LIBS=$(search_js "react-native-size-matters|react-native-responsive-screen|\b(wp|hp|scale|verticalScale)\(")
  IS_PAD=$(search_js "Platform\.isPad|lockToPortrait")
  HARD_RATIO=$(search_js "width\s*/\s*(360|375|390|393|414)\b")
  print_hits "Scaling helper usage (ensure clamped reference width):" "$SCALE_LIBS" 1
  print_hits "Platform.isPad / lockToPortrait (breaks unfolded foldables & Split View):" "$IS_PAD" 1
  print_hits "Hardcoded phone-width ratio scaling:" "$HARD_RATIO" 1
  if [ -z "$SCALE_LIBS" ] && [ -z "$IS_PAD" ] && [ -z "$HARD_RATIO" ]; then
    echo "  [OK] No static scaling or device-sniffing anti-patterns detected"
  fi
fi

echo ""
echo "[5/10] Fold Geometry Core & Native Bridges"
if [ -n "$JS_DIRS" ]; then
  FOLD_JS=$(search_js "FoldableProvider|useFoldable|isSeparatingFeature|FoldPaneConfiner")
  if [ -n "$FOLD_JS" ]; then
    echo "  [OK] Foldable JS core usage found ($(echo "$FOLD_JS" | wc -l | tr -d ' ') references)"
  else
    warn "No FoldableProvider / useFoldable / FoldPaneConfiner found"
  fi
fi
if [ -d "android" ]; then
  if find android -name "*FoldGeometry*.kt" 2>/dev/null | grep -q .; then
    echo "  [OK] Android FoldGeometry native module found"
  else
    warn "No Android FoldGeometryModule.kt found"
  fi
fi

echo ""
echo "[6/10] Adaptive Navigation Chrome"
if [ -n "$JS_DIRS" ]; then
  BOTTOM_TABS=$(search_js "createBottomTabNavigator|<Tabs\b|Tab\.Navigator")
  RAIL=$(search_js "navigationRailEdge|prefersNavigationRail|NavigationRail")
  if [ -n "$BOTTOM_TABS" ] && [ -z "$RAIL" ]; then
    print_hits "Bottom tabs found without vertical rail adaptation:" "$BOTTOM_TABS" 1
  else
    echo "  [OK] Adaptive navigation chrome present or no bottom tab navigator found"
  fi
fi

echo ""
echo "[7/10] Modals, BottomSheets & Portals"
if [ -n "$JS_DIRS" ]; then
  if [ -n "$(search_js "<Modal\b")" ] && [ -z "$(search_js "supportedOrientations")" ]; then
    print_hits "<Modal> without supportedOrientations (iOS defaults to portrait only):" "$(search_js "<Modal\b")" 1
  fi
  MODALS=$(search_js "<Modal\b|BottomSheet|<Portal\b" | wc -l | tr -d ' ')
  echo "  [INFO] Modal/BottomSheet/Portal sites to review for width caps & tabletop layout: ${MODALS:-0}"
fi

echo ""
echo "[8/10] FlatList numColumns & Image Cache Sizing"
if [ -n "$JS_DIRS" ]; then
  NUM_COLS=$(search_js "numColumns=")
  print_hits "FlatList numColumns sites (ensure key changes when numColumns changes):" "$NUM_COLS" 0
  PIXEL_RATIO=$(search_js "PixelRatio\.get\(\)")
  if [ -n "$PIXEL_RATIO" ] && [ -z "$(search_js "quantizedCacheExtent")" ]; then
    print_hits "PixelRatio.get() found without quantizedCacheExtent:" "$PIXEL_RATIO" 1
  else
    echo "  [OK] No unquantized PixelRatio image sizing detected"
  fi
fi

echo ""
echo "[9/10] Motion & Reduced-Motion Accessibility"
if [ -n "$JS_DIRS" ]; then
  ANIMS=$(search_js "\b(LayoutAnimation|Animated\.timing|withTiming)\b" | wc -l | tr -d ' ')
  REDUCE=$(search_js "isReduceMotionEnabled|useReducedMotion")
  if [ "${ANIMS:-0}" -gt 0 ] && [ -z "$REDUCE" ]; then
    warn "Animations found ($ANIMS) without reduced-motion checks (AccessibilityInfo.isReduceMotionEnabled)"
  else
    echo "  [OK] Animations: ${ANIMS:-0}, reduced-motion checks present or not needed"
  fi
fi

echo ""
echo "[10/10] Foldable Tests"
TEST_FILES=$(find . -maxdepth 5 \( -name '*.test.ts' -o -name '*.test.tsx' -o -name '*.spec.ts' -o -name '*.spec.tsx' \) -not -path '*/node_modules/*' 2>/dev/null || true)
if [ -n "$TEST_FILES" ]; then
  TEST_HITS=$(grep -nE "FoldableBreakpoints|resolvePaneConfinement|FoldableProvider|useWindowDimensions" $TEST_FILES 2>/dev/null || true)
  if [ -n "$TEST_HITS" ]; then
    echo "  [OK] Foldable test references found ($(echo "$TEST_HITS" | wc -l | tr -d ' ') hits)"
  else
    warn "No foldable breakpoint/confinement tests found"
  fi
else
  echo "  [SKIP] No *.test.{ts,tsx} / *.spec.{ts,tsx} files found"
fi

echo ""
echo "Audit complete. Warnings: $WARN_COUNT"
exit 0
