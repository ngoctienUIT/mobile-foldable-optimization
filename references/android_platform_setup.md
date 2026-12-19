# Android Foldable Platform Setup

Flutter's Android embedding automatically surfaces Jetpack WindowManager `FoldingFeature`s in `MediaQuery.displayFeaturesOf(context)`. No custom Kotlin `EventChannel` is required—configure `AndroidManifest.xml` so Android does not letterbox, lock orientation, or restart the `Activity` when folding/unfolding.

## 1. `AndroidManifest.xml` Checklist

In `android/app/src/main/AndroidManifest.xml`:

1. Enable resizing on **both** `<application>` and the main `<activity>`:
   ```xml
   android:resizeableActivity="true"
   ```
2. Include all window/fold configuration flags on the main `<activity>` so folding, unfolding, or entering multi-window does not destroy Flutter state:
   ```xml
   android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
   ```
3. Set soft keyboard resizing on the main `<activity>`:
   ```xml
   android:windowSoftInputMode="adjustResize"
   ```
4. **Remove** `android:screenOrientation="portrait"` (leave unspecified or `"unspecified"`) and any restrictive `android:maxAspectRatio` / `android:minAspectRatio` so Android 12L+ large-screen / foldable compatibility mode does not pillarbox the app.

## 2. Android 16 / 17 (API 36 / 37) Large-Screen Mandate

On Android 16/17 (API 36/37), the OS **ignores** orientation, resizability, and aspect-ratio locks on displays with `smallestWidth >= 600dp` (and Google Play requires targeting API 37). Therefore:
- Enable edge-to-edge in Dart at startup:
  ```dart
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  ```
- Read insets dynamically via `MediaQuery.paddingOf(context)` / `SafeArea` on every edge—never hardcode status bar or cutout heights, as cover and inner displays differ.
- Drive orientation dynamically via `FoldableOrientationPolicy.applyForView(View.of(context))` from `foldable_core.dart`:
  - Slab phones / folded cover screens (`shortestSide < 600dp`): 3-way rotation (`portraitUp`, `landscapeLeft`, `landscapeRight`).
  - Unfolded foldables / tablets (`shortestSide >= 600dp`): 4-way rotation (includes `portraitDown`).

## 3. Emulator & Verification Matrix

Test across **API 36 and API 37** using Android Studio emulators:
- **Resizable (Experimental)**: drag continuously between phone, foldable, tablet, and desktop (`>= 1200dp` / DeX).
- **7.6" Fold-in with outer display**: folded cover screen, flat inner screen, and **half-opened book posture**.
- **6.7" Horizontal Fold-in (Flip)**: open portrait and **half-opened tabletop/flex posture**.
- **Tablet / Desktop mode**: `1280 × 800`, `1366 × 1024`, `1440 × 900` (`context.isLargeScreen == true`).

Posture controls:
- **Android Studio UI**: **Extended Controls (`...`) → Virtual Sensors → Hinge Angle** or the toolbar posture selector (`Folded`, `Half-opened`, `Flat`).
- **ADB** (on supported emulator images):
  ```bash
  adb shell cmd device_state print-states
  adb shell cmd device_state state 2   # half-opened / flat depending on AVD
  ```

Target **Google Play Adaptive App Quality Tier 2** (no letterboxing, no compat mode, state preserved across fold/unfold/resize, keyboard/stylus/mouse friendly).
