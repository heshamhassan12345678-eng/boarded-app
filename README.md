# Boarded

A school whiteboard that is easy to use, light on resources, and comes with a main board and a PDF viewer.
**Early beta (0.2.0).** Runs on Android, iOS/iPadOS, Windows, macOS and Linux, installed by sideloading (no app stores).

![Drawing on the board: pen, stylus pressure, highlighter, a cut from the pixel eraser, the eraser types](docs/screenshots/board-drawing.png)

## Status

| | |
|---|---|
| Done | **Drawing:** pen (follows stylus pressure), highlighter, the three erasers (part, lasso, pixel), undo/redo, two-finger zoom and move, pages that keep their drawings, autosave. The concept's layout: toolbar, zoom and undo/redo, page switcher, actions menu |
| Next | Tool panels (colours, weight, select, shapes, arrows, text, the More menu with a calculator), then geometry tools and 3D shapes, then PDF mode with split screen |

The full plan, with the reasoning and the decisions, is in [docs/PLAN.md](docs/PLAN.md).

## Using it

- **Draw** with one finger, a stylus or the mouse. **Zoom and move** with two fingers; on a computer, scroll to move,
  Ctrl (or Cmd) + scroll to zoom, or drag with the right mouse button. Tap the **100%** pill to go back to 100%.
- **Erasers:** tap the eraser, then tap it again to choose *Part* (whole strokes), *Lasso* (draw a loop around what
  should go) or *Pixel* (rubs out only where it touches). The back end of a stylus erases too.
- **Palm rejection:** once you write with a stylus, fingers move the board instead of drawing, so a resting hand
  leaves no marks. (Restart the app to draw with fingers again; a setting for this comes later.)
- **Undo / redo:** the pills, or Ctrl+Z and Ctrl+Shift+Z (Cmd on a Mac).
- Everything is saved automatically on the device.

## Download

Pick your device; each link downloads the newest version.

| Device | Download | Install |
|---|---|---|
| **Windows** (most PCs) | [Installer (x64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-windows-x64-setup.exe) · [portable zip](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-windows-x64.zip) | Run the installer. If SmartScreen warns: **More info → Run anyway**. Remove it in Settings → Apps. |
| **Windows on ARM** (Snapdragon) | [Installer (ARM64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-windows-arm64-setup.exe) · [portable zip](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-windows-arm64.zip) | Same as above. |
| **macOS** (Intel and Apple silicon) | [Disk image (.dmg)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-macos.dmg) | Open it, drag **Boarded** to **Applications**. First launch: open it once, then **System Settings → Privacy & Security → Open Anyway**. |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | [.deb (amd64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/boarded_amd64.deb) | Double-click it, or `sudo apt install ./boarded_amd64.deb`. Start it from the app menu. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | [.deb (arm64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/boarded_arm64.deb) | `sudo apt install ./boarded_arm64.deb` |
| Other Linux | [x64 .tar.gz](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-linux-x64.tar.gz) · [arm64 .tar.gz](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-linux-arm64.tar.gz) | Unpack, run `Boarded/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | [APK (arm64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-android-arm64-v8a.apk) | Open it and allow installing from this source. |
| Older 32-bit Android | [APK (armv7)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-android-armeabi-v7a.apk) | Same. |
| Android emulator, Chromebook | [APK (x86_64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-android-x86_64.apk) | Same. |
| **iPhone / iPad** | [IPA (unsigned)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/Boarded-ios-unsigned.ipa) | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), which sign it with your Apple ID. |

All versions and release notes: [Releases](https://github.com/heshamhassan12345678-eng/boarded-app/releases).
Android updates: uninstall the old version first, until the APKs have a permanent signing key (see Develop).

### How releases are made

GitHub builds every platform and publishes a release when a version tag is pushed: `git tag v0.1.1 && git push --tags`.
**Actions → Build apps → Run workflow** builds everything without publishing.

## Develop

Needs Flutter 3.50.1 (Dart 3.14).

```sh
flutter pub get
flutter test                      # 82 tests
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
assets/tools/*.svg                pen, marker, eraser, ruler (tintable, smooth redraw of the art)
assets/icons/*.svg                Material Symbols (Rounded, light) used in the UI
design/                           concept sketches, cut-out masters, exact traces, palette, 48 px icons
tool/assets/                      asset pipeline and its checks (Python)
.github/workflows/                CI (every push) and Build apps (all six platforms)
```

## Assets

The tool art and icons were made from the original `Assets` folder by a reproducible pipeline:

```sh
pip install -r tool/assets/requirements.txt
python tool/assets/build_assets.py        # cut-outs, palette, concept images
python tool/assets/draw_tools.py          # the toolbar art the app uses
python tool/assets/svg_tools.py           # exact traces of the original art (design/tools-traced)
tool/assets/fetch_icons.sh                # Material Symbols
python -m unittest tool/assets/test_assets.py
```

See [design/README.md](design/README.md) for what each step does and how it was checked.

## Credits

Icons: [Material Symbols](https://fonts.google.com/icons) by Google, Apache License 2.0.
PDF rendering: [pdfrx](https://pub.dev/packages/pdfrx) (PDFium). SVG: [flutter_svg](https://pub.dev/packages/flutter_svg).
