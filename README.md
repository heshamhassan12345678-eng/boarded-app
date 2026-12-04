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

**[Latest release →](https://github.com/heshamhassan12345678-eng/boarded-app/releases/latest)** Installers for Windows (x64, ARM),
macOS, Linux (.deb for x64 and ARM), Android (arm64, armv7, x86_64) and iOS/iPadOS. The release page says which file to pick.

New releases are built by GitHub when a version tag is pushed (`git tag v0.1.1 && git push --tags`).
**Actions → Build apps → Run workflow** builds everything without publishing. Each build produces:

| Platform | File | Install |
|---|---|---|
| Android | `BoardedApp-<version>-android-arm64-v8a.apk` (almost every phone and tablet), `-armeabi-v7a.apk` (older 32-bit ARM devices), `-x86_64.apk` (emulators, Chromebooks) | Allow installing unknown apps for your file manager or browser, then open the APK |
| iOS / iPadOS | `BoardedApp-<version>-ios-unsigned.ipa` | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), which sign it with your Apple ID |
| Windows | `BoardedApp-<version>-windows-x64-setup.exe` or `-arm64-setup.exe` (installer), or the `.zip` to run without installing | Run the setup; SmartScreen: More info → Run anyway. Uninstall in Settings → Apps |
| macOS | `BoardedApp-<version>-macos.dmg` | Drag to Applications. First launch: open once, then System Settings → Privacy & Security → Open Anyway |
| Linux | `boarded-app_<version>_amd64.deb` / `_arm64.deb` for Ubuntu, Debian, Mint, Raspberry Pi OS; `.tar.gz` (x64, arm64) for other distros | `sudo apt install ./boarded-app_…deb`, then start it from the app menu; or unpack the tar.gz and run `BoardedApp/boarded` |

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
