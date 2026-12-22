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
echo " iOS Foldable & Large-Screen Audit: $(pwd)"
echo "============================================================"

PLISTS=$(find . -maxdepth 4 -name "Info.plist" -not -path '*/Pods/*' -not -path '*/DerivedData/*' -not -path '*/.build/*' 2>/dev/null || true)
PBXPROJS=$(find . -maxdepth 4 -name "project.pbxproj" -not -path '*/Pods/*' -not -path '*/DerivedData/*' 2>/dev/null || true)
SWIFT_FILES=$(find . -name "*.swift" -not -path '*/Pods/*' -not -path '*/DerivedData/*' -not -path '*/.build/*' -not -path '*Tests/*' 2>/dev/null || true)
TEST_FILES=$(find . -name "*.swift" -path '*Tests/*' -not -path '*/Pods/*' -not -path '*/DerivedData/*' 2>/dev/null || true)

search_swift() {
  local pattern="$1"
  if [ -z "$SWIFT_FILES" ]; then return 0; fi
  grep -nE "$pattern" $SWIFT_FILES 2>/dev/null || true
}

echo ""
echo "[1/10] Info.plist (Orientations, Fullscreen & UIScene)"
if [ -n "$PLISTS" ]; then
  for plist in $PLISTS; do
    if grep -q "NSExtension" "$plist"; then continue; fi
    echo "  Checking $plist:"
    check_plist_orientations "$plist" "$PBXPROJS"
    if grep -A1 "UIRequiresFullScreen" "$plist" | grep -q "<true/>"; then
      warn "UIRequiresFullScreen is true in $plist (blocks Split View / Stage Manager)"
    fi
    if grep -q "UIApplicationSceneManifest" "$plist" ||
      grep -q "INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES" $PBXPROJS /dev/null 2>/dev/null; then
      echo "    [OK] UIApplicationSceneManifest present (UIScene lifecycle)"
    else
      warn "Missing UIApplicationSceneManifest in $plist (required on iOS 27+ SDK)"
    fi
  done
else
  echo "  [SKIP] No Info.plist found"
fi

echo ""
echo "[2/10] Xcode Project (TARGETED_DEVICE_FAMILY & FoldableCore registration)"
if [ -n "$PBXPROJS" ]; then
  for pbx in $PBXPROJS; do
    if grep -qE 'TARGETED_DEVICE_FAMILY = 1;|TARGETED_DEVICE_FAMILY = "1";' "$pbx"; then
      warn "TARGETED_DEVICE_FAMILY is iPhone-only (1) in $pbx; set \"1,2\""
    else
      echo "  [OK] TARGETED_DEVICE_FAMILY supports iPhone & iPad/large screens in $pbx"
    fi
  done

  CORE_SWIFT=$(find . -maxdepth 5 \( -name "FoldableCore.swift" -o -name "*FoldGeometry*.swift" \) -not -path '*/Pods/*' 2>/dev/null || true)
  if [ -n "$CORE_SWIFT" ]; then
    BASE=$(basename "$(echo "$CORE_SWIFT" | head -n 1)")
    REG=0
    for pbx in $PBXPROJS; do
      if grep -q "$BASE" "$pbx"; then REG=1; fi
    done
    if [ "$REG" -eq 1 ]; then
      echo "  [OK] $BASE is registered in project.pbxproj"
    else
      warn "$BASE exists on disk but is NOT registered in project.pbxproj"
    fi
  else
    warn "No FoldableCore.swift or FoldGeometry*.swift found"
  fi
else
  echo "  [SKIP] No project.pbxproj found"
fi

echo ""
echo "[3/10] Deprecated UIScreen.main & Device Idiom Sniffing"
if [ -n "$SWIFT_FILES" ]; then
  UISCREEN=$(search_swift "UIScreen\.main")
  IDIOM=$(search_swift "userInterfaceIdiom\s*==\s*\.pad|UIDevice\.current\.orientation")
  print_hits "Deprecated UIScreen.main usage (use windowScene.screen or GeometryReader):" "$UISCREEN" 1
  print_hits "userInterfaceIdiom / UIDevice.current.orientation layout check (prefer width/height classes):" "$IDIOM" 1
  if [ -z "$UISCREEN" ] && [ -z "$IDIOM" ]; then
    echo "  [OK] No deprecated UIScreen.main or device-idiom branching"
  fi
else
  echo "  [SKIP] No Swift source files found"
fi

echo ""
echo "[4/10] Hardcoded Orientation Locks"
if [ -n "$SWIFT_FILES" ]; then
  LOCKS=$(search_swift "supportedInterfaceOrientations.*return\s+\.portrait\b|return\s+\.portrait\b")
  if [ -n "$LOCKS" ]; then
    print_hits "Possible portrait-only orientation lock (verify physical shortestSide >= 600 policy):" "$LOCKS" 1
  else
    echo "  [OK] No portrait-only supportedInterfaceOrientations locks detected"
  fi
fi

echo ""
echo "[5/10] iOS 27.1+ Hinge & Reserved Region Handling"
if [ -n "$SWIFT_FILES" ]; then
  HINGE=$(search_swift "UIHingeInteraction|reservedRegions|verticalBarEdge|FoldGeometryMonitor")
  ANGLE=$(search_swift "hinge\.angle|\.hingeAngle")
  if [ -n "$HINGE" ]; then
    echo "  [OK] Fold geometry APIs found ($(echo "$HINGE" | wc -l | tr -d ' ') references)"
    if [ -z "$(search_swift "compiler\(>=6\.4\)|#available\(iOS 27\.1")" ]; then
      warn "iOS 27.1+ hinge APIs used without #if compiler(>=6.4) / #available(iOS 27.1, *) guard"
    fi
  else
    warn "No UIHingeInteraction / reservedRegions / FoldGeometryMonitor found"
  fi
  if [ -n "$ANGLE" ]; then
    print_hits "Continuous hinge.angle reference found (never stream continuous hinge angle):" "$ANGLE" 1
  fi
fi

echo ""
echo "[6/10] Adaptive Navigation Chrome"
if [ -n "$SWIFT_FILES" ]; then
  TABS=$(search_swift "\b(TabView|UITabBarController)\b")
  SPLIT=$(search_swift "\b(NavigationSplitView|UISplitViewController|navigationRailEdge)\b")
  if [ -n "$TABS" ] && [ -z "$SPLIT" ]; then
    print_hits "TabView/UITabBarController found without split/rail adaptation:" "$TABS" 1
  else
    echo "  [OK] Adaptive navigation chrome present or no TabView detected"
  fi
fi

echo ""
echo "[7/10] Sheets, Popovers & Modals"
if [ -n "$SWIFT_FILES" ]; then
  MEDIUM=$(search_swift "presentationDetents\(\[ *\.medium *\]\)|detents = \[ *\.medium\(\) *\]" || true)
  print_hits "Sheets with only a medium detent (it is inactive in landscape on phones; check the full-height layout):" "$MEDIUM" 0
  MODALS=$(search_swift "\.(sheet|popover|fullScreenCover)\(|UIPopoverPresentationController" | wc -l | tr -d ' ')
  echo "  [INFO] Sheet/popover/modal sites to review for maxWidth (440/480pt) & tabletop layout: ${MODALS:-0}"
fi

echo ""
echo "[8/10] Image Rendering & Cache Quantization"
if [ -n "$SWIFT_FILES" ]; then
  RENDER=$(search_swift "\b(ImageRenderer|UIGraphicsImageRenderer|CGImageSourceCreateThumbnailAtIndex)\b")
  if [ -n "$RENDER" ] && [ -z "$(search_swift "quantizedCacheExtent")" ]; then
    print_hits "Dynamic image renderers found (quantize extents during resize to prevent thrashing):" "$RENDER" 1
  else
    echo "  [OK] No unquantized image renderers detected"
  fi
fi

echo ""
echo "[9/10] Motion & Reduced-Motion Accessibility"
if [ -n "$SWIFT_FILES" ]; then
  ANIMS=$(search_swift "\b(withAnimation|UIView\.animate)\b" | wc -l | tr -d ' ')
  REDUCE=$(search_swift "accessibilityReduceMotion|isReduceMotionEnabled")
  if [ "${ANIMS:-0}" -gt 0 ] && [ -z "$REDUCE" ]; then
    warn "Animations found ($ANIMS) without accessibilityReduceMotion / isReduceMotionEnabled checks"
  else
    echo "  [OK] Animations: ${ANIMS:-0}, reduced-motion checks present or not needed"
  fi
fi

echo ""
echo "[10/10] Foldable & Multi-Size Tests"
if [ -n "$TEST_FILES" ]; then
  TEST_HITS=$(grep -nE "FoldGeometry|FoldableBreakpoints|FoldPaneConfiner|navigationRailEdge" $TEST_FILES 2>/dev/null || true)
  if [ -n "$TEST_HITS" ]; then
    echo "  [OK] Foldable test references found ($(echo "$TEST_HITS" | wc -l | tr -d ' ') hits)"
  else
    warn "No foldable breakpoint/posture tests found in *Tests/"
  fi
else
  echo "  [SKIP] No *Tests/ Swift files found"
fi

echo ""
echo "Audit complete. Warnings: $WARN_COUNT"
exit 0
