# Android Manifest, Gradle & API 36/37 Setup

## 1. `AndroidManifest.xml` Checklist

In `app/src/main/AndroidManifest.xml`:

1. Enable resizability on **both** `<application>` and the main `<activity>`:
   ```xml
   <application
       android:resizeableActivity="true"
       ...>
       <activity
           android:name=".MainActivity"
           android:resizeableActivity="true"
           android:windowSoftInputMode="adjustResize"
           ... />
   </application>
   ```
2. **Remove** `android:screenOrientation="portrait"` (or any fixed orientation), `android:maxAspectRatio`, and `android:minAspectRatio`.
3. **Remove** the temporary API 36 compatibility opt-out (`android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`) — Android 17 (API 37) removes and ignores it.
4. **Configuration changes & state survival**:
   - Recommended default for Jetpack Compose / ViewModel apps: let Android recreate on config changes when backed by `ViewModel` + `SavedStateHandle` + `rememberSaveable` (so localized resources & density reload cleanly).
   - If your app embeds heavy GL/map/video surfaces that must not recreate, declare `android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|density|uiMode|keyboard|keyboardHidden"` and ensure every layout reads dynamic window size and `WindowInfoTracker`.

## 2. Android 16 (API 36) & Android 17 (API 37) Large-Screen Mandate

On displays with `smallestWidth >= 600dp` (tablets, unfolded foldables, Desktop Windowing, DeX):
- The OS **ignores** `screenOrientation`, `resizeableActivity="false"`, `minAspectRatio`, `maxAspectRatio`, and `setRequestedOrientation()`.
- Apps fill the available window with no pillarboxing/letterboxing.
- Edge-to-edge is enforced; always call `enableEdgeToEdge()` and consume `WindowInsets` dynamically.

| API Level | Behavior on `sw >= 600dp` | Opt-out Property |
|---|---|---|
| API 36 (Android 16) | Orientation, resizability, and aspect locks ignored | Temporary opt-out allowed (`PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`) |
| API 37 (Android 17) | Locks ignored unconditionally | Removed & ignored |

## 3. Gradle Dependencies (`gradle/libs.versions.toml` & `build.gradle.kts`)

```toml
[versions]
window = "1.4.0"
adaptive = "1.1.0"
adaptiveNavSuite = "1.3.1"
slidingPane = "1.2.0"

[libraries]
androidx-window = { module = "androidx.window:window", version.ref = "window" }
androidx-window-testing = { module = "androidx.window:window-testing", version.ref = "window" }
androidx-compose-adaptive = { module = "androidx.compose.material3.adaptive:adaptive", version.ref = "adaptive" }
androidx-compose-adaptive-layout = { module = "androidx.compose.material3.adaptive:adaptive-layout", version.ref = "adaptive" }
androidx-compose-adaptive-navigation = { module = "androidx.compose.material3.adaptive:adaptive-navigation", version.ref = "adaptive" }
androidx-compose-adaptive-nav-suite = { module = "androidx.compose.material3:material3-adaptive-navigation-suite", version.ref = "adaptiveNavSuite" }
androidx-slidingpanelayout = { module = "androidx.slidingpanelayout:slidingpanelayout", version.ref = "slidingPane" }
```

In `app/build.gradle.kts`:

```kotlin
dependencies {
    implementation(libs.androidx.window)
    implementation(libs.androidx.compose.adaptive)
    implementation(libs.androidx.compose.adaptive.layout)
    implementation(libs.androidx.compose.adaptive.navigation)
    implementation(libs.androidx.compose.adaptive.nav.suite)
    // Optional for Views/XML projects:
    // implementation(libs.androidx.slidingpanelayout)

    androidTestImplementation(libs.androidx.window.testing)
}
```

## 4. Emulator & Verification Matrix

Test across **API 36 and API 37** using Android Studio emulators:
- **Resizable (Experimental)**: drag continuously across phone, foldable, tablet, and desktop (`>= 1200dp` / DeX).
- **7.6" Fold-in with outer display**: folded cover screen, flat inner screen, and **half-opened book posture**.
- **6.7" Horizontal Fold-in (Flip)**: open portrait and **half-opened tabletop/flex posture**.
- **Tablet / Desktop Windowing**: `1280 × 800`, `1366 × 1024`, `1440 × 900`.

Posture controls:
- **Android Studio UI**: **Extended Controls (`...`) → Virtual Sensors → Hinge Angle** or the emulator toolbar posture selector (`Folded`, `Half-opened`, `Flat`).

From the command line (checked on an Android 17 `Pixel 10 Pro Fold` image):

```bash
emulator -avd <name> -read-only -no-snapshot &          # leaves the AVD's own data untouched
adb shell cmd device_state print-states                 # ids differ per device
adb shell cmd device_state state 1                      # here 0 closed, 1 half-opened, 2 opened; `state reset` ends it
adb shell cmd window user-rotation lock 1               # 0 portrait, 1 landscape; `free` ends it
adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard   # closing locks the screen
adb shell dumpsys SurfaceFlinger --display-id           # inner and cover display ids
adb exec-out screencap -p -d <display id> > shot.png    # without -d a warning is mixed into the PNG
```

- `settings put system user_rotation` and `adb emu fold` / `unfold` had no visible effect on that image.
- Run this order with a page, then again with a sheet open: opened, half-opened, half-opened and rotated, closed, reopened. The last picture must match the first.
- For a moment after closing, the window still reports the inner fold with the cover's size. Judge the settled layout, not the first frame.
- **"App isn't responding" right after installing** is usually `dex2oat` using the whole emulator. Read `adb shell dumpsys dropbox --print data_app_anr`: total CPU near 100% and a main thread in state `R` mean overload, not a hang. Wait until `/proc/loadavg` drops below 3 and repeat.

Target **Google Play Adaptive App Quality Tier 2**: no letterboxing, no compat mode, full state preservation across fold/unfold/resize, and keyboard/stylus/mouse support.
