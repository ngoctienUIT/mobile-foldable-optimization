# Flutter Foldable & Dual-Screen Optimization

An Agent Skill for auditing, migrating, and optimizing Flutter apps for foldable and dual-screen devices (Galaxy Z Fold/Flip, Pixel Fold, Surface Duo, iPhone Duo/Fold).

## Installation

Install via [skills.sh](https://skills.sh) into your project or globally for Claude Code, Cursor, Codex, Antigravity, Gemini CLI, and other compatible coding agents:

```bash
# Project-scoped (recommended for team sharing)
npx skills add ngoctienUIT/flutter-foldable-optimization

# Explicit GitHub URL
npx skills add https://github.com/ngoctienuit/flutter-foldable-optimization --skill flutter-foldable-optimization

# Global (all projects)
npx skills add ngoctienUIT/flutter-foldable-optimization -g
npx skills add https://github.com/ngoctienuit/flutter-foldable-optimization --skill flutter-foldable-optimization -g
```

## Example Prompts

- *"Audit this Flutter app for foldable and dual-screen readiness."*
- *"Migrate our `BottomNavigationBar` to adapt into a `NavigationRail` on unfolded screens and confine single-pane pages clear of the hinge."*
- *"Add iOS fold geometry bridging (`FoldGeometryChannel.swift`) and widget tests covering book and tabletop postures."*

## Contents

```text
.
├── SKILL.md                                      # Skill definition & 5-phase migration workflow
├── scripts/
│   └── audit_foldable.sh                         # Audits manifests, plists, sizing, hinges, nav, overlays, tests
├── references/
│   ├── android_platform_setup.md                 # AndroidManifest.xml flags & emulator posture commands
│   ├── ios_fold_bridge.md                        # Info.plist, FoldGeometryChannel.swift, AppDelegate wiring
│   ├── foldable_core.dart                        # Zero-dependency breakpoints, orientation, bridge, FoldPaneConfiner
│   └── layout_migration_patterns.md              # Before/After recipes for root, nav, panes, tabletop, overlays
└── examples/
    └── foldable_widget_test_template.dart        # Widget test suite covering all postures & state preservation
```

## License

[MIT](./LICENSE)
