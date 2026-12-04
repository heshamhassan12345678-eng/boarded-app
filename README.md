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

## Download

Pick your device; each link downloads the newest version.

| Device | Download | Install |
|---|---|---|
| **Windows** (most PCs) | [Installer (x64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-windows-x64-setup.exe) · [portable zip](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-windows-x64.zip) | Run the installer. If SmartScreen warns: **More info → Run anyway**. Remove it in Settings → Apps. |
| **Windows on ARM** (Snapdragon) | [Installer (ARM64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-windows-arm64-setup.exe) · [portable zip](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-windows-arm64.zip) | Same as above. |
| **macOS** (Intel and Apple silicon) | [Disk image (.dmg)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-macos.dmg) | Open it, drag **Boarded App** to **Applications**. First launch: open it once, then **System Settings → Privacy & Security → Open Anyway**. |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | [.deb (amd64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/boarded-app_amd64.deb) | Double-click it, or `sudo apt install ./boarded-app_amd64.deb`. Start it from the app menu. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | [.deb (arm64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/boarded-app_arm64.deb) | `sudo apt install ./boarded-app_arm64.deb` |
| Other Linux | [x64 .tar.gz](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-linux-x64.tar.gz) · [arm64 .tar.gz](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-linux-arm64.tar.gz) | Unpack, run `BoardedApp/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | [APK (arm64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-android-arm64-v8a.apk) | Open it and allow installing from this source. |
| Older 32-bit Android | [APK (armv7)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-android-armeabi-v7a.apk) | Same. |
| Android emulator, Chromebook | [APK (x86_64)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-android-x86_64.apk) | Same. |
| **iPhone / iPad** | [IPA (unsigned)](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest/download/BoardedApp-ios-unsigned.ipa) | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), which sign it with your Apple ID. |

All versions and release notes: [Releases](https://github.com/heshamhassan12345678-eng/boarded-app/releases).
Android updates: uninstall the old version first, until the APKs have a permanent signing key (see Develop).

### How releases are made

GitHub builds every platform and publishes a release when a version tag is pushed: `git tag v0.1.1 && git push --tags`.
**Actions → Build apps → Run workflow** builds everything without publishing.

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
