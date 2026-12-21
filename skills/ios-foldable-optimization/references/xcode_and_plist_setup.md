# Xcode, `Info.plist`, `UIScene` & iPhone Duo Setup

## 1. `Info.plist` Checklist

Foldable iPhones (e.g. iPhone Duo) report `UIDevice.current.userInterfaceIdiom == .phone`, and the inner display ignores portrait-only locks in `UISupportedInterfaceOrientations`.

In `<Target>/Info.plist`:
1. Enable all 4 orientations in `UISupportedInterfaceOrientations`. iPhones, iPhone Duo included, read this array; only iPads read `UISupportedInterfaceOrientations~ipad`, so a full `~ipad` list does not help them. Projects without the key in `Info.plist` set it with `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone` in the build settings. Then let `FoldableOrientationPolicy.supportedOrientations(for:)` restrict slab phones / folded outer screens (`shortestSide < 600pt`) to 3-way rotation:
   ```xml
   <key>UISupportedInterfaceOrientations</key>
   <array>
       <string>UIInterfaceOrientationPortrait</string>
       <string>UIInterfaceOrientationPortraitUpsideDown</string>
       <string>UIInterfaceOrientationLandscapeLeft</string>
       <string>UIInterfaceOrientationLandscapeRight</string>
   </array>
   ```
2. **Remove** `<key>UIRequiresFullScreen</key><true/>` so Split View, Stage Manager, and multi-window resizing work cleanly.
3. Verify `UIApplicationSceneManifest` is configured (`UIScene` lifecycle is required on iOS 27+ SDK) pointing to your `SceneDelegate.swift`.

## 2. Xcode Project (`project.pbxproj`)

- Set `TARGETED_DEVICE_FAMILY = "1,2";` across Debug, Release, and Profile configurations so large screens and the Duo inner display do not letterbox.
- **CRITICAL**: Register `FoldableCore.swift` in `project.pbxproj` (`PBXBuildFile`, `PBXFileReference`, `PBXGroup`, and `PBXSourcesBuildPhase`). Creating the `.swift` file on disk alone will **not** compile it in Xcode.
- Replace deprecated `UIScreen.main` with `UIApplication.shared.connectedScenes`:
  ```swift
  private var activeScreen: UIScreen? {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen
  }
  ```

## 3. Native Compiler Guards (iOS 27.1+ APIs)

Guard `UIHingeInteraction`, `reservedRegions`, and `verticalBarEdge` with:
```swift
#if compiler(>=6.4)
if #available(iOS 27.1, *) {
    // ...
}
#endif
```
This keeps the project compiling on both Xcode 27.1+ (verified against Xcode 27.3 / Swift 6.4.4 / iOS 27.3 SDK) and older Xcode toolchains. Check your local toolchain with `swift --version && xcrun --show-sdk-version --sdk iphoneos`.

## 4. Verify Native Wiring

```bash
plutil -lint */Info.plist
grep -n "FoldableCore" *.xcodeproj/project.pbxproj
grep -n "TARGETED_DEVICE_FAMILY" *.xcodeproj/project.pbxproj
```

## 5. Simulator Testing & App Store Connect Assets (iPhone Duo)

- **Xcode 27.1+ / Device Hub**:
  - **iPhone Duo Simulator**: test *Open / Close / Rotate / Fold*; drag the Home Indicator to either side to verify **Split View** asymmetric insets (e.g., `left: 0, right: 84` and reversed).
  - **iOS Resizable Simulator** & **iPhone Mirroring (macOS 27)**: drag continuously across widths and heights.
  - Apple's **App Resizability** check (`xcrun agent skills export`) validates native Swift/ObjC/`Info.plist` resizability.
- **App Store Connect iPhone Duo Screenshots** (PNG/JPEG, **no alpha channel** — flatten RGBA exports before uploading):

| Display | Portrait | Landscape |
|---|---|---|
| Outer (folded) | `1398 × 2034 px` | `2034 × 1398 px` |
| Inner (unfolded) | `2007 × 2853 px` | `2853 × 2007 px` |
