# Boarded App

A school whiteboard that is easy to use, light on resources, and comes with a main board and a PDF viewer.
**Very early beta (0.1.0).** Runs on Android, iOS/iPadOS, Windows, macOS and Linux, installed by sideloading (no app stores).

![The main board on a tablet](docs/screenshots/board-tablet.png)

## Status

| | |
|---|---|
| Done | The concept's layout: toolbar with the tool art, the chosen pen/marker grows and takes its colour, zoom and undo/redo pills, page switcher (no page before page 1; a new page after the last), actions menu on the right edge with **PDF mode** |
| Next | Drawing (pen, highlighter, three erasers, undo/redo, two-finger zoom and pan), then tool panels, geometry tools and PDF mode |

The full plan, with the reasoning and the open questions, is in [docs/PLAN.md](docs/PLAN.md).

## Install a build

Open **Actions → Build apps → Run workflow** (or push a `v*` tag, which also makes a pre-release).
Each run produces:

| Platform | File | Install |
|---|---|---|
| Android | `BoardedApp-<version>-android-arm64-v8a.apk` (almost every phone and tablet), `-armeabi-v7a.apk` (older 32-bit ARM devices), `-x86_64.apk` (emulators, Chromebooks) | Allow installing unknown apps for your file manager or browser, then open the APK |
| iOS / iPadOS | `BoardedApp-<version>-ios-unsigned.ipa` | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), which sign it with your Apple ID |
| Windows | `BoardedApp-<version>-windows-x64.zip`, or `-windows-arm64.zip` for ARM PCs (Snapdragon) | Unzip, run `boarded.exe`; SmartScreen: More info → Run anyway |
| macOS | `BoardedApp-<version>-macos.dmg` | Drag to Applications; the first time, right-click the app → Open |
| Linux | `BoardedApp-<version>-linux-x64.tar.gz`, or `-linux-arm64.tar.gz` for ARM (Raspberry Pi 4/5 64-bit, ARM laptops) | Unpack, run `BoardedApp/boarded` (needs GTK 3) |

## Develop

Needs Flutter 3.50.1 (Dart 3.14).

```sh
flutter pub get
flutter test                      # 24 tests
flutter analyze
dart format lib test
flutter run                       # on a connected device or this desktop
SCREENSHOT=1 flutter test test/screenshot_test.dart --update-goldens   # refresh docs/screenshots
```

Android release builds are signed with `android/key.properties` and the keystore when the file exists.
CI writes both from the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and
`ANDROID_KEY_ALIAS`. Without them it falls back to the debug key.

## Layout

```
lib/
  app.dart, theme.dart            app and colours
  board/                          board screen, pages, page switcher, actions menu
  tools/                          tools, toolbar, tinting, palette (generated)
  widgets/                        pills, icon buttons
assets/tools/*.svg                pen, marker, eraser, ruler (tintable, traced from the art)
assets/icons/*.svg                Material Symbols used in the UI
design/                           concept sketches, cut-out masters, palette, 48 px icons
tool/assets/                      asset pipeline and its checks (Python)
.github/workflows/                CI (every push) and Build apps (all six platforms)
```

## Assets

The tool art and icons were made from the original `Assets` folder by a reproducible pipeline:

```sh
pip install -r tool/assets/requirements.txt
python tool/assets/build_assets.py        # cut-outs, palette, concept images
python tool/assets/svg_tools.py           # tool SVGs (measured with measure.py / fit_shapes.py)
tool/assets/fetch_icons.sh                # Material Symbols
python -m unittest tool/assets/test_assets.py
```

See [design/README.md](design/README.md) for what each step does and how it was checked.

## Credits

Icons: [Material Symbols](https://fonts.google.com/icons) by Google, Apache License 2.0.
PDF rendering: [pdfrx](https://pub.dev/packages/pdfrx) (PDFium). SVG: [flutter_svg](https://pub.dev/packages/flutter_svg).
