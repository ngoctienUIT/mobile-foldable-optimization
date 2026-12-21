# Visual Matrix Testing

A clean analyzer and passing widget tests do not show that a screen looks right. Most real defects (a title across the crease, a gradient cut off beside the rail, a sheet under the status strip) only show in a picture. This renders the real app in every posture on one simulator and takes about a second per picture.

## Run it

1. Copy [../examples/viewport_matrix_main.dart](../examples/viewport_matrix_main.dart) to `tool/` in the target project and fill in its TODOs: the import, the app setup, and one entry per screen, dialog and sheet.
2. Run it on a simulator, never on someone's own device: installing a debug build can replace the app there and sign the user out.
   ```bash
   flutter run -t tool/viewport_matrix_main.dart -d <simulator id>
   ```
   It ends with `MATRIX_DONE errors=<n> dir=<path>`. On an iOS simulator that path opens directly on the Mac; on Android use `adb exec-out run-as <package> cat <file>`. `errors.txt` in the same folder lists each Flutter error with the screen and posture it happened on. `MissingPluginException ... fold_geometry` there means the iOS bridge is not registered in `AppDelegate`.
3. Make one contact sheet per screen and look at every one:
   ```bash
   python3 <skill dir>/scripts/viewport_sheet.py sheet <png dir> sheets/
   ```
4. Repeat with `--dart-define=MATRIX_TEXT_SCALE=1.6`, then with `--dart-define=MATRIX_KEYBOARD=true`.
5. Remove `tool/viewport_matrix_main.dart` when done, or leave it out of the commit, unless the team wants to keep it.

## Prove that portrait phones did not change

Run the same harness on the original code (`git worktree add ../before <base commit>`) and compare:

```bash
python3 <skill dir>/scripts/viewport_sheet.py diff before/ after/ | grep phone_portrait
```

`identical` is the goal. Explain every other line: clocks, animations and random content differ by a fraction of a percent, a layout change by much more. Without this check, "phones are unaffected" is a guess.

## What to look for

| In the picture | Usual cause |
|---|---|
| Title, button or card across the crease | The page is not in `FoldablePage`, or uses `spansHinge: true` without placing its own columns |
| Gradient or coloured bar stops short of the edge | Backdrop not in `SideBleed` / `SideBleedBox`, or a nested `Navigator` narrower than the window clips it |
| Backdrop ends below the content | `Stack` without `fit: StackFit.expand` |
| Content under the right-hand strip on the Duo cover | Sheet without `useSafeArea: true`, or a custom route without `FoldableOverlay` |
| Empty column | Two columns chosen while one has no data; fall back to `single` |
| Lines of text over 80 characters wide | No width cap |
| Yellow and black stripes in short windows | Fixed-height `Column`; see "Short windows" in [layout_migration_patterns.md](./layout_migration_patterns.md) |
| Right after opening, wrong after rotating | Layout decided from the size at open time |

## Traps in the harness itself

- **`View.of(context)` reports the simulator**, not the simulated viewport. Code that reads it directly, like `FoldableOrientationPolicy`, is not exercised here; the widget tests cover that.
- **`localToGlobal` is scaled**, because the app sits in a `FittedBox`. Overlays that mix global coordinates with `MediaQuery` sizes look misplaced in the pictures only. Confirm on a full-size simulator before changing the code.
- **The iOS fold bridge still reports the simulator's own geometry.** Use a slab iPhone simulator so that nothing is added to the simulated hinge.
- **Local stub servers drop requests.** An app that opens many connections at startup overflows Python's default listen backlog of 5 and looks as if data were missing. Set `request_queue_size = 256`, and check that the original build behaves the same with that stub before blaming the change.
- **Entrance animations** need a longer `_settle`, or pictures catch them half way.

Finish on real postures: iPhone Duo simulator (open, close, rotate, fold, Split View) and an Android foldable emulator. The matrix does not exercise the native bridge.
