# Android Foldable Platform Setup

Flutter's Android embedding automatically surfaces Jetpack WindowManager `FoldingFeature`s in `MediaQuery.displayFeaturesOf(context)`. No custom Kotlin `EventChannel` is required—you only need to configure `AndroidManifest.xml` so Android does not letterbox, lock orientation, or restart the `Activity` when folding/unfolding.

## 1. `AndroidManifest.xml` Checklist

In `android/app/src/main/AndroidManifest.xml`:

1. Enable resizing on `<application>` and `<activity>`:
   ```xml
   android:resizeableActivity="true"
   ```
2. Include all window/fold configuration flags on the main `<activity>` so folding, unfolding, or entering multi-window does not destroy Flutter state:
   ```xml
   android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
   ```
3. **Remove** `android:screenOrientation="portrait"` (or `"unspecified"` only) and any restrictive `android:maxAspectRatio` / `android:minAspectRatio` so Android 12L+ large-screen / foldable compatibility mode does not pillarbox the app.

## 2. Dynamic Orientation Policy in Dart

Instead of locking orientation in `AndroidManifest.xml`, use `FoldableOrientationPolicy.applyForView(View.of(context))` from `foldable_core.dart`:
- Slab phones / folded cover screens (`shortestSide < 600dp`): 3-way rotation (`portraitUp`, `landscapeLeft`, `landscapeRight`).
- Unfolded foldables / tablets (`shortestSide >= 600dp`): 4-way rotation (includes `portraitDown`).

## 3. Simulating Postures on Android Emulator

- **Android Studio Resizable / Foldable Emulator**: open **Extended Controls (`...`) → Virtual Sensors → Hinge Angle** or the toolbar posture selector (`Folded`, `Half-opened`, `Flat`).
- **ADB** (on supported emulator images):
  ```bash
  adb shell cmd device_state print-states
  adb shell cmd device_state state 2   # e.g. half-opened / flat depending on AVD
  ```
