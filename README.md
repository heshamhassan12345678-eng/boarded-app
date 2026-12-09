# Boarded

A school whiteboard that is easy to use, light on resources, and comes with a main board, a PDF viewer and its own
PowerPoint reader.
**Early beta (0.6.3).** Runs on Android, iOS/iPadOS, Windows, macOS and Linux, installed by sideloading (no app stores).

![The board with the 3-dot menu's tools open: calculator, timer, random name, dice, and a sticky note](docs/screenshots/board-tools.png)

## Status

| | |
|---|---|
| Done | **Drawing:** pen (follows stylus pressure), highlighter, the three erasers (part, lasso, pixel), undo/redo, two-finger zoom and move, pages that keep their drawings, autosave. **Tools:** colours, custom colours and an eyedropper, weight, select (move, resize, duplicate, delete), 20 shapes, arrows, text (English, Arabic and more), and the 3-dot menu: scientific calculator, timer, stopwatch, sticky notes, pictures, random name picker, dice. **Computers:** full screen, one copy at a time, red Exit button |
| Also done | **PDF mode and split screen:** a picker with every PDF on the device (thumbnail and name, search by name), notes on PDFs with the same tools (kept per PDF), a page button and a scroll bar, split screen with the board on either side and a draggable divider |
| Faster (0.4.1) | Writing, moving and zooming a full board, saving, and PDFs use far less time and memory on low-end devices: see [docs/perf.md](docs/perf.md). *Show speed* in the menu shows it on your device |
| New in 0.4.2 | **Page backgrounds:** each page has its own colour (white, cream, greys, black, chalkboard green, navy, or any colour) and paper (lines, squares, dots, graph paper, handwriting lines, isometric), with *Use on every page*. **Eraser size** for the part and pixel erasers. No tools over the PDF chooser until a PDF is open |
| Fixed in 0.4.3 | Straight lines drawn with a mouse keep their corners (a square no longer turns into a blob), also after erasing part of them. Ctrl+Z and Delete no longer change the hidden board while the PDF chooser is open. One less redraw after scrolling a PDF |
| New in 0.5.0 | **Geometry tools that work like real ones:** the ruler button lays a ruler, a protractor, two set squares (45° and 30°/60°) or a compass on the page. Slide them with one finger, turn them with two, and draw perfectly straight lines and arcs along their edges; the compass draws circles |
| New in 0.5.1 | **Hand tool** back (one finger moves the board). **Delete everything** next to undo and redo, after asking; undo brings it back. **PDFs stay centred:** zoom in until the page fills the width, out until you see a whole page and a quarter of the next. In **split screen** each side keeps what was in its middle in the middle. The **lasso eraser** erases exactly what you circle, like the lasso select. Bigger select arrow; the pen and highlighter show their colour in the toolbar. Geometry: the × hangs just outside each tool (it never covers the numbers or the drawing edges), a selection under a tool can be moved, and a closed-up compass's needle can be grabbed |
| New in 0.6.0 | **PowerPoint inside Boarded (experimental):** `.pptx` lessons open in Boarded's own reader (no other app, no internet), one slide at a time with the same tools as PDFs and notes kept for each slide. Text, bullets, Arabic, pictures, all 187 PowerPoint shapes, tables, SmartArt and backgrounds are drawn; animations and video are not, and a chart with no saved picture shows as a labelled box. The chooser lists PDFs and PowerPoints together |
| Fixed in 0.6.1 | **Slides fill the screen** (or their side in split screen), edge to edge, with no zooming in or out. The **ruler is a tool of its own** like the pen and eraser (tap the pen again to draw along it). The length label goes away with its page. *Board on the right* has its own mirrored icon. The first PowerPoint opened says the reader is experimental |
| New in 0.6.2 | **Crash report:** Boarded keeps a small log of what it does (memory, speed, errors; never your drawings or files). If it froze, crashed or met an error last time, it offers *Copy crash report* when it opens again; *Crash report* in the actions menu copies it any time. On Android it also says how the system ended the app, and has **Safe graphics**: the older, simpler drawing engine, for boards that freeze |
| New in 0.6.3 | **Clean slide show:** beside the slide arrows, one button hides every button (and the system's bars on phones and tablets) and picks the pen: a tap goes to the next slide, a line writes. A faint button at the bottom right, or Esc, brings them back. **A PowerPoint's own buttons and links work:** next, back, first, last, a chosen slide, end show and web links. The slide button is just ← → |
| Next | PowerPoint text that shrinks to fit its box as in PowerPoint; opening where you left off, and starting again by itself after a freeze; handwriting that turns into typed text (English and Arabic, with Boarded's own reader or Google's); then 3D shapes in the Shapes panel |

![A PowerPoint slide with bullets, a highlighted line and a wavy pen line written on it, and the ← → slide buttons with the button that hides every button](docs/screenshots/slides.png)

![A ruler turned on squares paper with a line drawn along it and "14.5 cm" showing, a protractor with an arc, and a compass that has drawn a circle](docs/screenshots/geometry.png)

![A chalkboard-green page with squares and white writing; the Page background panel is open](docs/screenshots/board-background.png)

The full plan, with the reasoning and the decisions, is in [docs/PLAN.md](docs/PLAN.md).

## Using it

- **Draw** with one finger, a stylus or the mouse. **Zoom and move** with two fingers; on a computer, scroll to move,
  Ctrl (or Cmd) + scroll to zoom, or drag with the right mouse button. Tap the **100%** pill to go back to 100%.
  The **hand** (under the select arrow) moves the board with one finger, the stylus or the mouse.
- **Erasers:** tap the eraser, then tap it again to choose *Part* (whole strokes and shapes), *Lasso* (draw a loop
  around what should go: everything inside goes, and lines crossing the loop are cut there, like the lasso select) or *Pixel* (rubs out pen, highlighter, shapes and arrows where it touches; text, notes and
  pictures stay whole). *Size* in the same panel sets how big the part and pixel erasers are; each keeps its own
  size. The back end of a stylus erases too.
- **Palm rejection:** once you write with a stylus, fingers move the board instead of drawing, so a resting hand
  leaves no marks. (Restart the app to draw with fingers again; a setting for this comes later.)
- **Tool settings:** tap the chosen tool again. Pen and highlighter: colours, your own colours (+, or the eyedropper
  to pick one from the board) and weight. Text: font, size, colour, bold, italic, underline, strikethrough.
- **Select:** tap something or drag a box to pick whole things, or switch to the lasso in its settings to cut out
  exactly what you circle (lines, shapes and arrows crossing the loop are cut there). Then drag to move, pull the
  corner to resize, or use Duplicate / Delete (also Ctrl+D and the Delete key).
- **Text:** tap the board with the text tool and type; tap elsewhere to finish. Tap text to change it. Arabic is
  written right to left by itself.
- **Shapes and arrows:** pick one of 73 shapes (groups fold: basic, flowchart, callouts, equations, quadrant chart,
  containers, connectors) and drag it out. The *Style* tab sets line colour, weight, dashes and fill. The arrow tool
  has a tip for each end (none, open, triangle, dot, diamond, bar) and solid, dashed or dotted lines.
- **Colours:** every colour can be picked from the board with the eyedropper and made see-through with *Opacity*.
  To change something already drawn, select it and tap the palette button on its bar.
- **Geometry tools** (the ruler button): tap *Ruler*, *Protractor*, *Set square 45°*, *Set square 30°/60°* or
  *Compass* to lay it in the middle of the page; tap it again, or the × just outside one of its corners, to take it away. They lie on the page like
  real ones: one finger slides a tool, two fingers turn it (it clicks into 30°, 45°, 60° and 90°), and they zoom with
  the page. 1 cm on them is one square of the squares paper; on a PDF it is a centimetre of the printed page.
  - **Drawing along them:** with the pen or highlighter, start just outside an edge and draw: the line comes out
    perfectly straight against the edge, and its length shows. The protractor's curved edge draws arcs (the angle
    shows). You can hold the tool with one finger while the pen draws.
  - **Compass:** drag its pencil leg to open it (the radius shows), then drag the round handle on top around the
    needle to draw; a full turn makes a circle. Drag the needle or a leg to move it.
  - The tools are not part of the drawing (the erasers and select leave them alone) and are not saved. While
    something is selected, a finger inside its frame moves the selection, even over a tool.
- **3-dot menu:** calculator, timer, stopwatch, sticky note, insert image, random name, dice. The tools open as small
  windows: drag them by the title bar, close them with ×.
- **Page background** (3-dot menu): the page colour (+ or the eyedropper for any colour), the paper (plain, lines,
  squares, dots, graph paper, handwriting lines, isometric), its size, and the line colour (*Auto* follows the page).
  Each page keeps its own; a new page takes the one before it, and *Use on every page* gives all pages this one.
- **PDFs and PowerPoints:** open the actions menu (grey bar on the right) and choose *PDF & PowerPoint*, or *Split
  screen* to keep the board beside the PDF (drag the bar in the middle to resize). Pick a file from the grid or
  *Open a file...*; write on it
  with any tool, and scroll with two fingers or the mouse wheel. The page always stays in the middle: it moves only
  up and down, zooms in until it fills the width and out until you see a whole page with a quarter of the ones
  around it. In split screen, each side keeps what was in its middle in the middle. Notes are kept for each PDF. On Android, *Allow*
  lets Boarded list every PDF and PowerPoint on the device. Type in the search box to find one by name. The tools
  appear once a file is open.
- **PowerPoints** (`.pptx`, also `.ppsx`, `.potx`, `.pptm`) open one slide at a time, fitted to the screen.
  **Experimental:** Boarded draws the slides itself, so some may not look exactly as in PowerPoint (the app says so
  the first time). Tell us about a slide that looks wrong. The
  **‹ Slide 3 / 20 ›** button, the arrow keys, Page Up/Down, Space and slide clickers turn the slides; tap the number
  to go to a slide. Each slide keeps its own notes and its own undo. Pinch to zoom into a slide; tap the zoom pill
  to fit it again. Slides show their finished state (no animations, video or sound). An old `.ppt` file has to be
  saved as `.pptx` in PowerPoint first, and so does one with a password.
- **Moving through a PDF:** the **‹ Page 3 / 12 ›** button goes a page back or on; tap the number to type the page
  to go to. Drag the scroll bar on the right to move through the whole PDF (a bubble names the page). Page Up/Down
  and the arrow keys turn pages too, and so do slide clickers.
- **Show speed** (actions menu, the grey bar on the right): draws frame times at the top of the screen, to check whether the app keeps up.
- **Computers:** Boarded fills the screen and opens only once. Close it with the red **Exit** button in the 3-dot
  menu (or at the bottom of the actions menu).
- **Undo / redo:** the pills, or Ctrl+Z and Ctrl+Shift+Z (Cmd on a Mac). The bin beside them deletes everything on
  the page (or every note on the PDF) after asking; undo brings it all back.
- Everything is saved automatically on the device.

## Download

Pick your device; each link downloads the newest version apple versions are not recommended so use the upcoming web version.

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
Android updates: from 0.4.0 the APKs are signed with Boarded's own key, so new versions install over old ones and keep your boards. (Coming from 0.3.x or older: uninstall that version once first.)
Many Antiviruses tested may flag this app like Norton but don't worry the app is completely safe.

### How releases are made

GitHub builds every platform and publishes a release when a version tag is pushed: `git tag v0.1.1 && git push --tags`.
**Actions → Build apps → Run workflow** builds everything without publishing.

## Develop

Needs Flutter 3.50.1 (Dart 3.14).

```sh
flutter pub get
flutter test                      # 283 tests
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
assets/icons/*.svg                Material Symbols (Rounded, light) used in the UI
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
PowerPoint shapes: the ECMA-376 preset shape definitions as shipped by [Apache POI](https://poi.apache.org/)
(Apache License 2.0). [Carlito](https://github.com/googlefonts/carlito) (SIL Open Font License) stands in for
Calibri. Reading `.pptx`: [archive](https://pub.dev/packages/archive) and [xml](https://pub.dev/packages/xml).

## Virus total

Android armv8: https://www.virustotal.com/gui/file/459d13a847d2b1be8e13e7abe56982b450aa2d0d01a1b6f9395548dfcac20e7a?nocache=1

## Trivia

Expect bugs alot
