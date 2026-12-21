# Native Platform Bridges (Android, iOS & Expo)

React Native does not expose hinge geometry natively. Use lightweight, deduplicated native modules emitting discrete `foldGeometryChanged` events — **never** stream continuous `hinge.angle`.

---

## 1. Expo Config (`app.json`)

```json
{
  "expo": {
    "orientation": "default",
    "ios": {
      "supportsTablet": true
    }
  }
}
```

## 2. Android Setup (`AndroidManifest.xml` & `FoldGeometryModule.kt`)

### `android/app/src/main/AndroidManifest.xml`
- Set `android:resizeableActivity="true"` on **both** `<application>` and the main `<activity>`.
- Set `android:windowSoftInputMode="adjustResize"`.
- Include full `android:configChanges="keyboard|keyboardHidden|orientation|screenLayout|screenSize|smallestScreenSize|uiMode|density"`.
- **Remove** `android:screenOrientation="portrait"` and any `maxAspectRatio`/`minAspectRatio` or API 36 `PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`.
- On **Android 16/17 (API 36/37)**, the OS ignores orientation/resizability/aspect locks on displays with `smallestWidth >= 600dp`.

### `FoldGeometryModule.kt` (`androidx.window:window:1.4.0`)

```kotlin
package com.yourapp.foldable

import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.LifecycleEventListener
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReactContextBaseJavaModule
import com.facebook.react.bridge.ReactMethod
import com.facebook.react.bridge.WritableMap
import com.facebook.react.modules.core.DeviceEventManagerModule
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class FoldGeometryModule(private val reactContext: ReactApplicationContext) :
    ReactContextBaseJavaModule(reactContext), LifecycleEventListener {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var collectorJob: Job? = null
    private var lastSignature: String = ""
    private var lastPayload: WritableMap? = null

    override fun getName() = "FoldGeometryModule"

    init {
        reactContext.addLifecycleEventListener(this)
    }

    @ReactMethod fun addListener(eventName: String) {}
    @ReactMethod fun removeListeners(count: Int) {}

    @ReactMethod
    fun getCurrentFoldGeometry(promise: Promise) {
        promise.resolve(lastPayload?.copy() ?: Arguments.createMap())
    }

    override fun onHostResume() {
        val activity = reactContext.currentActivity ?: return
        collectorJob?.cancel()
        collectorJob = scope.launch {
            WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).collect { info ->
                val density = activity.resources.displayMetrics.density.takeIf { it > 0f } ?: 1f
                val list = Arguments.createArray()
                val sig = StringBuilder()
                for (f in info.displayFeatures.filterIsInstance<FoldingFeature>()) {
                    val type = if (f.occlusionType == FoldingFeature.OcclusionType.FULL) "hinge" else "fold"
                    val state = if (f.state == FoldingFeature.State.HALF_OPENED) "postureHalfOpened" else "postureFlat"
                    val x = f.bounds.left / density
                    val y = f.bounds.top / density
                    val w = f.bounds.width() / density
                    val h = f.bounds.height() / density
                    sig.append("$type:$state:$x,$y,$w,$h|")
                    list.pushMap(Arguments.createMap().apply {
                        putString("type", type)
                        putString("state", state)
                        putDouble("x", x.toDouble())
                        putDouble("y", y.toDouble())
                        putDouble("width", w.toDouble())
                        putDouble("height", h.toDouble())
                    })
                }
                val signature = sig.toString()
                if (signature == lastSignature) return@collect
                lastSignature = signature
                val payload = Arguments.createMap().apply {
                    putArray("displayFeatures", list)
                }
                lastPayload = payload
                reactContext
                    .getJSModule(DeviceEventManagerModule.RCTDeviceEventEmitter::class.java)
                    .emit("foldGeometryChanged", payload.copy())
            }
        }
    }

    override fun onHostPause() {
        collectorJob?.cancel()
    }

    override fun onHostDestroy() {
        collectorJob?.cancel()
        scope.cancel()
        reactContext.removeLifecycleEventListener(this)
    }
}
```

Register `FoldGeometryModule` in a `ReactPackage` (`FoldGeometryPackage.kt`) and add it to `MainApplication.getPackages()`.

---

## 3. iOS Setup (`Info.plist`, `project.pbxproj`, `FoldGeometryModule.swift`/`.m`)

### `Info.plist` & `project.pbxproj`
- Enable all 4 orientations in `UISupportedInterfaceOrientations`. iPhones, iPhone Duo included, read this array; only iPads read the `~ipad` one, so a full `~ipad` list does not help them.
- Remove `<key>UIRequiresFullScreen</key><true/>`.
- Verify `UIApplicationSceneManifest` (`UIScene` lifecycle).
- Set `TARGETED_DEVICE_FAMILY = "1,2";` across Debug/Release/Profile.
- **CRITICAL**: Register **both** `FoldGeometryModule.swift` and `FoldGeometryModule.m` in `ios/*.xcodeproj/project.pbxproj`.

### `FoldGeometryModule.m`

```objc
#import <React/RCTBridgeModule.h>
#import <React/RCTEventEmitter.h>

@interface RCT_EXTERN_MODULE(FoldGeometryModule, RCTEventEmitter)
RCT_EXTERN_METHOD(getCurrentFoldGeometry:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
@end
```

### `FoldGeometryModule.swift`

Key safety rules:
- Guard iOS 27.1+ APIs (`UIHingeInteraction`, `reservedRegions`, `verticalBarEdge`) with `#if compiler(>=6.4)` and `if #available(iOS 27.1, *)`.
- **Never stream continuous `hinge.angle`**: emit only when discrete `hingeStatus` or layout payload changes.
- Assign `observerView = observer` **before** `view.addSubview(observer)` and set `observer.onLayout` **after** registration so synchronous UIKit callbacks cannot recurse.
- Filter centered occlusions within `15%` of horizontal center and separate slab phones (`shortestSide < 450 || longestSide / shortestSide > 1.7`).

```swift
import React
import UIKit

@MainActor
private final class FoldObserverView: UIView {
    var onLayout: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); onLayout?() }
    override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); onLayout?() }
    override func didMoveToWindow() { super.didMoveToWindow(); onLayout?() }
}

@objc(FoldGeometryModule)
final class FoldGeometryModule: RCTEventEmitter {
    private var hasListeners = false
    private weak var observedView: UIView?
    private var observerView: FoldObserverView?
    private var hingeInteraction: AnyObject?
    private var traitRegistration: Any?
    private var hingeStatus: String = "unknown"
    private var lastPayload: [String: Any]?

    override static func requiresMainQueueSetup() -> Bool { true }
    override func supportedEvents() -> [String]! { ["foldGeometryChanged"] }

    override func startObserving() {
        hasListeners = true
        DispatchQueue.main.async { [weak self] in self?.attachIfNeeded() }
    }

    override func stopObserving() {
        hasListeners = false
        DispatchQueue.main.async { [weak self] in self?.detach() }
    }

    @objc func getCurrentFoldGeometry(
        _ resolve: @escaping RCTPromiseResolveBlock,
        rejecter reject: @escaping RCTPromiseRejectBlock
    ) {
        DispatchQueue.main.async { [weak self] in
            resolve(self?.lastPayload ?? ["hingeStatus": "unknown", "regions": []])
        }
    }

    @MainActor
    private func attachIfNeeded() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let view = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController?.view else {
            return
        }
        if let current = observedView, current === view, observerView != nil { return }
        detach()
        observedView = view

        let observer = FoldObserverView(frame: view.bounds)
        observerView = observer
        view.addSubview(observer)

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { [weak self] _, update in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let status = update.hinge.map { Self.statusName($0.status) } ?? "unknown"
                    guard status != self.hingeStatus else { return }
                    self.hingeStatus = status
                    self.emit()
                }
            }
            observer.addInteraction(interaction)
            hingeInteraction = interaction

            traitRegistration = observer.registerForTraitChanges(
                UITraitCollection.systemTraitsAffectingVerticalBarEdge
            ) { [weak self] (_: FoldObserverView, _) in
                MainActor.assumeIsolated { self?.emit() }
            }
        }
        #endif

        observer.onLayout = { [weak self] in MainActor.assumeIsolated { self?.emit() } }
        emit(force: true)
    }

    @MainActor
    private func detach() {
        if let observer = observerView {
            if let interaction = hingeInteraction as? UIInteraction { observer.removeInteraction(interaction) }
            if #available(iOS 17.0, *), let reg = traitRegistration as? UITraitChangeRegistration {
                observer.unregisterForTraitChanges(reg)
            }
            observer.onLayout = nil
            observer.removeFromSuperview()
        }
        hingeInteraction = nil
        traitRegistration = nil
        observerView = nil
        observedView = nil
    }

    @MainActor
    private func emit(force: Bool = false) {
        guard let view = observerView else { return }
        var regions: [[String: Any]] = []
        var occlusionEdge: String?
        var traitEdge: String?

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            traitEdge = Self.edgeName(view.traitCollection.verticalBarEdge)
            for (kind, isDiv) in [(UIView.ReservedRegion.Kind.division, true), (.occlusion, false)] {
                for r in view.reservedRegions(kind: kind, options: [.includeInactive]) {
                    let f = r.frame
                    if !isDiv, r.isActive, f.width > 0, f.height > 0, view.bounds.width > 0,
                       abs(f.midX - view.bounds.midX) > view.bounds.width * 0.15, occlusionEdge == nil {
                        occlusionEdge = f.midX >= view.bounds.midX ? "right" : "left"
                    }
                    regions.append([
                        "division": isDiv, "active": r.isActive,
                        "x": Double(f.origin.x), "y": Double(f.origin.y),
                        "width": Double(f.width), "height": Double(f.height),
                    ])
                }
            }
        }
        #endif

        let insets = view.safeAreaInsets
        let stripEdge: String? = insets.left >= 24 && insets.right < 24 ? "left"
            : insets.right >= 24 && insets.left < 24 ? "right" : nil
        let shortest = min(view.bounds.width, view.bounds.height)
        let longest = max(view.bounds.width, view.bounds.height)
        let isSlab = shortest > 0 && (shortest < 450 || (longest / shortest) > 1.7)

        var payload: [String: Any] = ["hingeStatus": hingeStatus, "regions": isSlab ? [] : regions]
        if !isSlab, let edge = stripEdge ?? occlusionEdge ?? traitEdge {
            payload["verticalBarEdge"] = edge
        } else if isSlab, view.bounds.width > view.bounds.height, let o = view.window?.windowScene?.interfaceOrientation {
            if o == .landscapeLeft { payload["cameraEdge"] = "right" }
            else if o == .landscapeRight { payload["cameraEdge"] = "left" }
        }

        if !force, let lastPayload, NSDictionary(dictionary: lastPayload).isEqual(to: payload) { return }
        lastPayload = payload
        if hasListeners { sendEvent(withName: "foldGeometryChanged", body: payload) }
    }

    #if compiler(>=6.4)
    @available(iOS 27.1, *)
    private static func statusName(_ s: UIHinge.Status) -> String {
        switch s {
        case .closed: return "closed"
        case .partiallyOpen: return "partiallyOpen"
        case .fullyOpen: return "fullyOpen"
        default: return "unknown"
        }
    }

    @available(iOS 27.1, *)
    private static func edgeName(_ e: UIVerticalBarEdge) -> String? {
        switch e {
        case .leading: return "leading"
        case .trailing: return "trailing"
        default: return nil
        }
    }
    #endif
}
```

---

## 4. Verification & Testing Matrix

```bash
plutil -lint ios/*/Info.plist
grep -n "FoldGeometryModule" ios/*.xcodeproj/project.pbxproj
```

- **Android Emulators (API 36/37)**: **Resizable**, **7.6" Fold-in**, **6.7" Flip**, and **Tablet/Desktop**. Use **Extended Controls (`...`) → Virtual Sensors → Hinge Angle** or the toolbar posture selector.
- **iOS Simulators (Xcode 27.1+)**: **iPhone Duo Simulator** (*Open / Close / Rotate / Fold* + Split View Home Indicator drag) and **iOS Resizable Simulator**.
