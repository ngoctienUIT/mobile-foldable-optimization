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

echo "============================================================"
echo " Android Foldable & Large-Screen Audit: $(pwd)"
echo "============================================================"

MANIFESTS=$(find . -path '*/src/main/AndroidManifest.xml' -not -path '*/build/*' 2>/dev/null || true)
GRADLE_FILES=$(find . -maxdepth 4 \( -name 'build.gradle' -o -name 'build.gradle.kts' -o -name 'libs.versions.toml' \) -not -path '*/build/*' 2>/dev/null || true)
SRC_DIRS=$(find . -type d \( -path '*/src/main/java' -o -path '*/src/main/kotlin' \) -not -path '*/build/*' 2>/dev/null || true)
RES_DIRS=$(find . -type d -path '*/src/main/res' -not -path '*/build/*' 2>/dev/null || true)
TEST_DIRS=$(find . -type d \( -path '*/src/test/*' -o -path '*/src/androidTest/*' \) -not -path '*/build/*' 2>/dev/null || true)

search_src() {
  local pattern="$1"
  if [ -z "$SRC_DIRS" ]; then return 0; fi
  grep -rnE --include='*.kt' --include='*.java' "$pattern" $SRC_DIRS 2>/dev/null || true
}

search_res() {
  local pattern="$1"
  if [ -z "$RES_DIRS" ]; then return 0; fi
  grep -rnE --include='*.xml' "$pattern" $RES_DIRS 2>/dev/null || true
}

echo ""
echo "[1/10] AndroidManifest.xml (Resizability, Orientation & API 36/37)"
if [ -n "$MANIFESTS" ]; then
  for manifest in $MANIFESTS; do
    echo "  Checking $manifest:"
    SCREEN_ORIENT=$(grep -n "screenOrientation" "$manifest" || true)
    if [ -n "$SCREEN_ORIENT" ]; then
      print_hits "screenOrientation lock found (ignored on sw>=600dp in API 36/37):" "$SCREEN_ORIENT" 1
    else
      echo "    [OK] No screenOrientation lock"
    fi

    if grep -q 'resizeableActivity="false"' "$manifest"; then
      warn "resizeableActivity=\"false\" found in $manifest"
    elif grep -q 'resizeableActivity="true"' "$manifest"; then
      echo "    [OK] resizeableActivity=\"true\" present"
    else
      warn "Missing explicit android:resizeableActivity=\"true\" in $manifest"
    fi

    ASPECT=$(grep -nE "maxAspectRatio|minAspectRatio" "$manifest" || true)
    if [ -n "$ASPECT" ]; then
      print_hits "Aspect ratio restriction found:" "$ASPECT" 1
    fi

    OPT_OUT=$(grep -n "PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY" "$manifest" || true)
    if [ -n "$OPT_OUT" ]; then
      print_hits "Temporary API 36 opt-out found (removed/ignored in API 37):" "$OPT_OUT" 1
    fi

    if grep -q 'windowSoftInputMode="adjustResize"' "$manifest"; then
      echo "    [OK] windowSoftInputMode=\"adjustResize\" present"
    else
      warn "Consider android:windowSoftInputMode=\"adjustResize\" on main <activity> in $manifest"
    fi

    CONFIG=$(grep -n "configChanges" "$manifest" || true)
    if [ -n "$CONFIG" ]; then
      echo "    [INFO] configChanges declared (ensure layout & state react to size updates):"
      echo "$CONFIG" | sed 's/^/      /'
    fi
  done
else
  echo "  [SKIP] No src/main/AndroidManifest.xml found"
fi

echo ""
echo "[2/10] Gradle SDK Target & Adaptive Dependencies"
if [ -n "$GRADLE_FILES" ]; then
  TARGET_SDK=$(grep -rnE "targetSdk(Version)?\s*[= ]\s*[0-9]+" $GRADLE_FILES 2>/dev/null || true)
  if [ -n "$TARGET_SDK" ]; then
    print_hits "targetSdk declarations:" "$TARGET_SDK" 0
    LOW_SDK=$(echo "$TARGET_SDK" | awk -F'[^0-9]+' '{for (i=NF; i>=1; i--) if ($i ~ /^[0-9]+$/) { if ($i < 36) print $0; break }}' || true)
    if [ -n "$LOW_SDK" ]; then
      print_hits "targetSdk < 36 detected (plan upgrade for Android 16/17 API 36/37):" "$LOW_SDK" 1
    fi
  fi

  WINDOW_DEP=$(grep -rnE "androidx\.window|window-core|window-testing" $GRADLE_FILES 2>/dev/null || true)
  if [ -n "$WINDOW_DEP" ]; then
    echo "  [OK] Jetpack WindowManager dependency found"
  else
    warn "No androidx.window dependency found in Gradle files"
  fi

  ADAPTIVE_DEP=$(grep -rnE "material3-adaptive|adaptive-layout|adaptive-navigation|slidingpanelayout" $GRADLE_FILES 2>/dev/null || true)
  if [ -n "$ADAPTIVE_DEP" ]; then
    echo "  [OK] Adaptive layout dependency found"
  else
    warn "No Material 3 Adaptive or SlidingPaneLayout dependency found"
  fi
else
  echo "  [SKIP] No Gradle files found"
fi

echo ""
echo "[3/10] Runtime Orientation Locks & Hardware Sniffing"
if [ -n "$SRC_DIRS" ]; then
  REQ_ORIENT=$(search_src "requestedOrientation\s*=")
  CONF_ORIENT=$(search_src "Configuration\.ORIENTATION_(PORTRAIT|LANDSCAPE)")
  MODEL_SNIFF=$(search_src "Build\.(MODEL|DEVICE|MANUFACTURER)")
  print_hits "requestedOrientation assignment (verify physical shortestSide >= 600dp policy):" "$REQ_ORIENT" 1
  print_hits "Configuration.ORIENTATION_* check (prefer WindowWidthClass / BoxWithConstraints):" "$CONF_ORIENT" 1
  print_hits "Build.MODEL/DEVICE check (never branch layout on hardware model):" "$MODEL_SNIFF" 1
  if [ -z "$REQ_ORIENT" ] && [ -z "$CONF_ORIENT" ] && [ -z "$MODEL_SNIFF" ]; then
    echo "  [OK] No runtime orientation locks or hardware sniffing"
  fi
else
  echo "  [SKIP] No src/main/{java,kotlin} found"
fi

echo ""
echo "[4/10] Static / Non-Reactive Sizing & Phone Ratios"
if [ -n "$SRC_DIRS" ]; then
  DISP_METRICS=$(search_src "resources\.displayMetrics|windowManager\.defaultDisplay|getRealSize\(")
  SCREEN_RATIO=$(search_src "(widthDp|screenWidthDp|widthPixels)\s*/\s*(360|375|390|393|412|414)\b")
  print_hits "resources.displayMetrics / defaultDisplay (prefer WindowMetricsCalculator or LocalWindowInfo):" "$DISP_METRICS" 1
  print_hits "Hardcoded phone-width ratio scaling (use bounded reference width):" "$SCREEN_RATIO" 1
  if [ -z "$DISP_METRICS" ] && [ -z "$SCREEN_RATIO" ]; then
    echo "  [OK] No static displayMetrics or hardcoded phone-ratio scaling found"
  fi
else
  echo "  [SKIP] No source directories found"
fi

echo ""
echo "[5/10] Jetpack WindowManager FoldingFeature & isSeparating"
if [ -n "$SRC_DIRS" ]; then
  FOLD_HITS=$(search_src "FoldingFeature|WindowInfoTracker|FoldPaneConfiner|ProvideFoldableState")
  if [ -n "$FOLD_HITS" ]; then
    echo "  [OK] FoldingFeature handling found ($(echo "$FOLD_HITS" | wc -l | tr -d ' ') references)"
    if ! echo "$FOLD_HITS" | grep -q "isSeparating" && [ -z "$(search_src "isSeparating")" ]; then
      warn "FoldingFeature used without isSeparating (flat physical hinges like Surface Duo may be ignored)"
    fi
  else
    warn "No Jetpack WindowManager FoldingFeature handling found"
  fi
else
  echo "  [SKIP] No source directories found"
fi

echo ""
echo "[6/10] Adaptive Navigation Chrome"
if [ -n "$SRC_DIRS" ] || [ -n "$RES_DIRS" ]; then
  BOTTOM_NAV="$(search_src "\b(NavigationBar|BottomNavigation|BottomNavigationView)\b")$(search_res "BottomNavigationView")"
  ADAPTIVE_NAV="$(search_src "\b(NavigationSuiteScaffold|NavigationRail|NavigationRailView|usesNavigationRail)\b")$(search_res "NavigationRailView")"
  if [ -n "$BOTTOM_NAV" ] && [ -z "$ADAPTIVE_NAV" ]; then
    print_hits "Bottom navigation found without NavigationSuiteScaffold/NavigationRail adaptation:" "$BOTTOM_NAV" 1
  elif [ -n "$BOTTOM_NAV" ] || [ -n "$ADAPTIVE_NAV" ]; then
    echo "  [OK] Adaptive navigation chrome detected"
  else
    echo "  [INFO] No bottom navigation bar detected"
  fi
fi

echo ""
echo "[7/10] Dialogs, Bottom Sheets & Popups"
if [ -n "$SRC_DIRS" ]; then
  POPUPS=$(search_src "\b(PopupWindow|DropdownMenu|ExposedDropdownMenuBox)\b")
  MODALS=$(search_src "\b(AlertDialog|ModalBottomSheet|BottomSheetDialog|DialogFragment)\b" | wc -l | tr -d ' ')
  print_hits "PopupWindow / DropdownMenu sites (verify hinge & inset clearance):" "$POPUPS" 0
  HALF_SHEETS=$(search_src "rememberModalBottomSheetState\(" | grep -v "skipPartiallyExpanded" || true)
  print_hits "rememberModalBottomSheetState without skipPartiallyExpanded (opens half hidden on landscape phones):" "$HALF_SHEETS" 0
  echo "  [INFO] Modal / Dialog call sites to review for maxWidth (440/480dp) & scrollability: ${MODALS:-0}"
fi

echo ""
echo "[8/10] Edge-to-Edge & WindowInsets"
if [ -n "$SRC_DIRS" ]; then
  EDGE=$(search_src "enableEdgeToEdge|setDecorFitsSystemWindows")
  HARD_BAR=$(search_res "(status_bar_height|navigation_bar_height)")
  if [ -n "$EDGE" ]; then
    echo "  [OK] Edge-to-edge setup found"
  else
    warn "enableEdgeToEdge() not found (required/default on Android 15+/16/17)"
  fi
  print_hits "Hardcoded system bar dimen lookups in XML (prefer WindowInsets):" "$HARD_BAR" 1
fi

echo ""
echo "[9/10] Motion & Reduced-Motion Accessibility"
if [ -n "$SRC_DIRS" ]; then
  ANIM_COUNT=$(search_src "\b(animateDpAsState|AnimatedContent|AnimatedVisibility|TransitionManager|ObjectAnimator)\b" | wc -l | tr -d ' ')
  REDUCE=$(search_src "areAnimatorsEnabled|ANIMATOR_DURATION_SCALE|reduceMotionEnabled")
  if [ "${ANIM_COUNT:-0}" -gt 0 ] && [ -z "$REDUCE" ]; then
    warn "Layout animations found ($ANIM_COUNT) without reduced-motion checks (ValueAnimator.areAnimatorsEnabled)"
  else
    echo "  [OK] Animations: ${ANIM_COUNT:-0}, reduced-motion checks present or not needed"
  fi
fi

echo ""
echo "[10/10] Foldable & Multi-Size Tests"
if [ -n "$TEST_DIRS" ]; then
  TEST_FOLD=$(grep -rnE --include='*.kt' --include='*.java' "WindowLayoutInfoPublisherRule|FoldingFeature|DeviceConfigurationOverride|FoldableBreakpoints" $TEST_DIRS 2>/dev/null || true)
  if [ -n "$TEST_FOLD" ]; then
    echo "  [OK] Foldable test references found ($(echo "$TEST_FOLD" | wc -l | tr -d ' ') hits)"
  else
    warn "No foldable/posture tests found in test/ or androidTest/"
  fi
else
  echo "  [SKIP] No test/ or androidTest/ directories found"
fi

echo ""
echo "Audit complete. Warnings: $WARN_COUNT"
exit 0
