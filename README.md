# Mobile Foldable & Large-Screen Optimization Skills

A multi-skill [skills.sh](https://skills.sh) repository providing 4 standalone Agent Skills for auditing, migrating, and optimizing mobile apps for foldable, dual-screen, and large-screen devices (Galaxy Z Fold/Flip/Tri-Fold, Pixel Fold, Surface Duo, iPhone Duo/Fold, iPad, Android tablets, Split View, and DeX).

## Available Skills

| Skill | Platform / Stack | Key Coverage | Install Flag |
|---|---|---|---|
| [flutter-foldable-optimization](./skills/flutter-foldable-optimization/SKILL.md) | Flutter (Dart + Android/iOS) | `DisplayFeature`, `FoldBridgeScope`, `FoldGeometryChannel.swift`, `FoldablePage` route frame, two-column and hinge layouts, adaptive `NavigationRail`, screenshot matrix | `--skill flutter-foldable-optimization` |
| [android-foldable-optimization](./skills/android-foldable-optimization/SKILL.md) | Native Android (Kotlin, Compose & Views) | Jetpack WindowManager `FoldingFeature`, Android 16/17 (API 36/37), `NavigationSuiteScaffold`, `ListDetailPaneScaffold` | `--skill android-foldable-optimization` |
| [ios-foldable-optimization](./skills/ios-foldable-optimization/SKILL.md) | Native iOS (Swift, SwiftUI & UIKit) | iOS 27.1+ `UIHingeInteraction`, `reservedRegions`, `verticalBarEdge`, `UIScene`, `UILayoutGuide`, iPhone Duo | `--skill ios-foldable-optimization` |
| [react-native-foldable-optimization](./skills/react-native-foldable-optimization/SKILL.md) | React Native & Expo (TypeScript) | `useWindowDimensions`, Kotlin/Swift fold bridges, `FoldableProvider`, `FlatList` `numColumns`, adaptive rail | `--skill react-native-foldable-optimization` |

## Installation

Install the specific skill for your platform via [skills.sh](https://skills.sh) (supports Claude Code, Cursor, Codex, Antigravity, Gemini CLI, and other compatible agents):

### List Available Skills

```bash
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --list
```

### Install by Platform (Project-Scoped)

```bash
# Flutter
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill flutter-foldable-optimization

# Native Android (Kotlin / Compose / Views)
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill android-foldable-optimization

# Native iOS (Swift / SwiftUI / UIKit)
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill ios-foldable-optimization

# React Native / Expo
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill react-native-foldable-optimization
```

### Global Install (`-g`)

Add `-g` to any command above (or use the `ngoctienUIT/mobile-foldable-optimization` shorthand) to install across all projects:

```bash
npx skills add https://github.com/ngoctienuit/mobile-foldable-optimization --skill flutter-foldable-optimization -g
npx skills add ngoctienUIT/mobile-foldable-optimization --skill android-foldable-optimization -g
npx skills add ngoctienUIT/mobile-foldable-optimization --skill ios-foldable-optimization -g
npx skills add ngoctienUIT/mobile-foldable-optimization --skill react-native-foldable-optimization -g
```

## Example Prompts

- **Flutter**: *"Audit this Flutter app for foldable readiness and make it adapt when rotated and unfolded, with portrait phones unchanged."*
- **Android**: *"Audit this Android app for API 36/37 resizability, migrate bottom navigation to `NavigationSuiteScaffold`, and handle separating `FoldingFeature`s."*
- **iOS**: *"Prepare this SwiftUI/UIKit app for iPhone Duo with `UIHingeInteraction`, `UIScene`, and hinge-safe `FoldPaneConfiner`."*
- **React Native**: *"Replace `Dimensions.get('window')` with `useWindowDimensions()`, add native fold geometry bridges, and make `FlatList` adaptive across foldables."*

## Repository Structure

```text
.
├── LICENSE
├── README.md
└── skills/
    ├── flutter-foldable-optimization/
    │   ├── SKILL.md
    │   ├── scripts/
    │   │   ├── audit_foldable.sh
    │   │   └── viewport_sheet.py
    │   ├── references/
    │   │   ├── android_platform_setup.md
    │   │   ├── foldable_core.dart
    │   │   ├── foldable_layouts.dart
    │   │   ├── ios_fold_bridge.md
    │   │   ├── layout_migration_patterns.md
    │   │   └── visual_matrix_testing.md
    │   └── examples/
    │       ├── foldable_widget_test_template.dart
    │       └── viewport_matrix_main.dart
    ├── android-foldable-optimization/
    │   ├── SKILL.md
    │   ├── scripts/audit_android_foldable.sh
    │   ├── references/
    │   │   ├── manifest_and_gradle_setup.md
    │   │   ├── foldable_core.kt
    │   │   └── layout_migration_patterns.md
    │   └── examples/FoldableLayoutTestTemplate.kt
    ├── ios-foldable-optimization/
    │   ├── SKILL.md
    │   ├── scripts/audit_ios_foldable.sh
    │   ├── references/
    │   │   ├── xcode_and_plist_setup.md
    │   │   ├── FoldableCore.swift
    │   │   └── layout_migration_patterns.md
    │   └── examples/FoldableLayoutTestsTemplate.swift
    └── react-native-foldable-optimization/
        ├── SKILL.md
        ├── scripts/audit_rn_foldable.sh
        ├── references/
        │   ├── native_platform_bridges.md
        │   ├── foldableCore.tsx
        │   └── layout_migration_patterns.md
        └── examples/foldableLayout.test.tsx
```

## License

[MIT](./LICENSE)
