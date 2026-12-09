# Boarded: plan (v2)

> "A school board app that is made to be easy to use, light in resources and has some handy features
> like a main board and a pdf viewer." Very early beta. The concept sketches are in [`design/concept/`](../design/concept).

Status: **M1–M4, your extra requests, M6 (PDF mode + split screen), the first two improvement steps (0.4.1: speed + PDF navigation; 0.4.2: page backgrounds + eraser size), the 0.4.3 fixes, the geometry tools (0.5.0), your 0.5.1 requests, PowerPoint inside Boarded (I3, 0.6.0), the 0.6.1 fixes, the crash report (0.6.2) and the clean slide show with working PowerPoint buttons (0.6.3) are done.** Next, in your order (2026-12-09): PowerPoint text that shrinks to fit, opening where you left off and restarting after a freeze (every platform), handwriting to typed text (Boarded's own reader or Google's, chosen in settings), then 3D shapes; M7 waits for the changes you want to make to it; the web version (M8) comes after M7. Answers to the open questions are in section 5.

## 1. What the concept asks for

Two modes, the same controls in both:

| | Main board | PDF mode |
|---|---|---|
| Surface | White pages | A PDF's pages, scrolled with two fingers |
| Getting there | Opens on start | Actions menu → **PDF mode** → picker of all PDFs on the device → tap one |
| Leaving | n/a | Actions menu → **PDF mode** again returns to the board |

Every control in the annotated sketch, with what it does:

| Control (where) | Concept says | Status |
|---|---|---|
| Toolbar (left) | select, hand, pen, marker, eraser, ruler, text, shapes, arrow, more | **M2**: buttons and selection; tools work from M3 on |
| Select | "Choose from lasso select or part select" | M4 |
| Pen | Settings: standard colours (6 × 4), custom colours (+, eyedropper), weight | M3 drawing, M4 panel |
| Marker | Settings: 6 highlighter inks, custom colours, weight, **Smart Drawing** | M3 drawing, M4 panel, M7 Smart Drawing |
| Chosen pen or marker | "becomes a bit bigger and gets colored the chosen color" | **M2** done |
| Eraser | "Choose from the three eraser types": **part** (removes a whole stroke or shape it touches), lasso, pixel | M3 |
| Ruler | "contains geometric tools" | **M5a** done (0.5.0) |
| Text | Settings bar: font (Inter), size (16), colour, bold, italic, underline, strikethrough | M4 |
| Shapes | "Choose shape to add": 12 flat shapes + "All shapes", **plus 3D shapes**: cube, cuboid, cylinder, cone, sphere, pyramid, triangular prism, drawn as line drawings with dashed hidden edges, the way they are drawn in maths class | M4 (flat), M5 (3D) |
| Arrow | Settings: thickness (100%), tip (2 styles), colour | M4 |
| More (now **3 dots**) | Scientific calculator, timer, stopwatch, sticky notes, insert image, random name picker, dice. Plain white icons | M4 |
| Zoom (bottom left) | "Shows how much you are zoomed in or out" | **M2** shows 100%; live from M3 |
| Undo / redo (bottom left) | "Undo or redo action" | **M2** buttons; history from M3 |
| Page switcher (bottom right) | "If no page before does nothing; if no page after makes a new one" | **M2** done and tested |
| Actions menu (right edge) | Handle on the right edge; first item **PDF mode** | **M2** handle and menu; PDF from M6 |
| Gestures | "Zoom in or out with two fingers and move with two fingers" | M3 |
| PDF picker | "Shows all PDFs on the device"; tile = thumbnail + name | M6 |
| Split screen (actions menu) | Your request: board on the left or right half, PDF picker then the PDF on the other half, draggable divider, pens and every tool usable on both sides | M6 |

## 2. Decisions and why

**Flutter 3.50, one codebase for Android, iOS/iPadOS, Windows, macOS and Linux.** It is the only toolkit that
builds natively for all six from one codebase. Its GPU renderer (Impeller) and its stylus input (pressure, tilt,
palm rejection by pointer kind) suit a drawing app. Measured here: `flutter analyze` and `flutter test` run
on the ARM tablet itself, and release builds run on GitHub Actions.

**Light on resources.** These choices follow from that goal:
- Vector strokes and a `CustomPainter`. Finished strokes are recorded once into a cached `Picture` per page; only
  the stroke being drawn repaints. No per-frame work while idle, and no background services.
- Strokes are point lists (x, y, pressure) in page coordinates. The pen width follows pressure; the marker is
  one path at the highlighter opacity, so a stroke never darkens where it crosses itself.
- Erasers stay vector: *part* removes whole strokes it touches, *lasso* removes what it encloses, and *pixel* cuts
  strokes where it rubs. Undo and export stay exact, and files stay small.
- Undo/redo is a command list per page (add, remove, change).
- Boards are saved as JSON in the app's folder, with a debounced autosave. There is no database.
- PDF pages render (pdfrx / PDFium) only while visible, at screen resolution. Annotations are saved next to each PDF's
  identity (path + size + date), not inside the PDF.
- Icons are 13 small SVGs instead of a 34 MB icon-font package. Tool art is 4 SVGs of about 1 KB each.
- Size, measured on the first builds: one APK per processor type, since a single APK for all three is 61.5 MB (native code is
  stored uncompressed). The arm64 APK is about 22 MB, 6 MB of it the PDF engine. iOS 9.4 MB, Linux 12.5 MB, Windows 14.8 MB (zipped).
  Measured split APKs: arm64-v8a 22 MB, armeabi-v7a 18 MB, x86_64 24 MB.
  Budget from M3 on: arm64 APK under 30 MB, drawing at the screen's refresh rate on a mid-range tablet.

**Sideload only, on every platform** (no stores):

| Platform | File | How to install |
|---|---|---|
| Android | `.apk` per processor: arm64-v8a (almost all devices), armeabi-v7a (older 32-bit), x86_64 | Allow "install unknown apps" for your browser or file manager, open the APK. From 0.4.0 every APK is signed with Boarded's own key, so new versions install over old ones and keep the boards (from 0.3.x or older, uninstall once). |
| iOS / iPadOS | unsigned `.ipa` | AltStore or Sideloadly re-signs it with your Apple ID. A free Apple ID must refresh every 7 days (AltStore does it automatically). |
| Windows | `Setup.exe` for x64 or arm64 (Inno Setup: per-user install without admin, Start menu, uninstaller; C++ runtime included), or a portable `.zip` | Run the setup. SmartScreen: More info → Run anyway (the app is not code-signed). |
| macOS | `.dmg` (universal: Intel + Apple silicon) | Drag to Applications. First start: open once, then System Settings → Privacy & Security → Open Anyway (not notarized). |
| Linux | `.deb` for amd64 or arm64 (installs to /opt/boarded, menu entry, `boarded` command), or `.tar.gz` for other distros | `sudo apt install ./boarded_….deb`. The tar.gz: unpack, run `Boarded/boarded` (needs GTK 3). |

**"Show all PDFs on the device"** differs by platform:
- **Android**: walk shared storage once the user grants *All files access*. That's allowed for sideloaded apps; the Play Store would refuse it.
- **Desktop**: scan Documents, Downloads and Desktop, with folders adjustable in settings.
- **iOS/iPadOS**: apps cannot see other apps' files. The picker shows the app's own PDF library plus an **Import** tile
  (Files app). The app's folder is also visible in the Files app, so you can drop PDFs into it.

## 3. Milestones

Each milestone ends with green CI and installable builds for all six platforms.

| | Milestone | Done when |
|---|---|---|
| M1 ✅ | Assets usable | Cut-outs have no halo, SVGs match the art (IoU ≥ 0.995), tint model reproduces the yellow marker. `tool/assets/test_assets.py` 9/9 |
| M2 ✅ | App shell + builds | Concept layout, page rules, tool choice + tint, actions menu. 24 tests. CI + build workflow for 6 platforms |
| M3 ✅ | Drawing | Pen (pressure), marker, 3 erasers, undo/redo (pills and Ctrl/Cmd+Z), two-finger zoom/pan with live zoom %, mouse wheel and trackpad, pages keep their content, autosave with crash-safe writes. Built as one reusable surface so PDF pages and split screen use the same tools. 82 tests |
| M4 ✅ | Tools | Pen and highlighter panels (24 + 6 colours, custom colours, eyedropper, weight); select (tap, box, lasso) with move, resize, duplicate, delete; 20 flat shapes with fill; arrows (weight, one or both ends, colour); text (Inter / Noto Sans Arabic, right-to-left, size, colour, B I U S); 3-dot menu: scientific calculator, timer, stopwatch, sticky notes, insert image, random name picker, dice. Computers: one copy at a time, full screen, red Exit. Smoother white icons. 142 tests |
| M4+ ✅ | Before M5 (your requests, 0.3.1–0.3.2) | Pixel eraser cuts shapes and arrows; lasso cuts out what it circles; original coloured tool art; hand tool removed; 73 shapes in 7 folding groups; shape line colour, weight, solid/dashed/dotted, fill colour; arrow tips per end (none, open, triangle, dot, diamond, bar); sticky note colours; every colour with an eyedropper and opacity; a Style button that restyles what is selected. 172 tests |
| I1 ✅ | Improvements 1 (0.4.1) | Speed on low-end devices, measured before and after ([perf.md](perf.md)): the line being written grows in place, the ink is one picture while moving, saving reuses each item's text, PDF pictures stay within a memory budget, picker pictures one at a time and kept on disk; *Show speed* switch. PDF page button with *Go to page*, PDF scroll bar, picker search and scroll bar. Design: [specs/2026-12-06-improvements-design.md](superpowers/specs/2026-12-06-improvements-design.md) |
| I2 ✅ | Improvements 2 (0.4.2) | Board backgrounds per page (3-dot menu → *Page background*): colour, and plain / lines / squares / dots / graph paper / handwriting lines / isometric, size and line colour, *Use on every page*; board format 4. Paper fixed to the page, crisp, skipped when too dense; dots and isometric are one picture while moving ([perf.md](perf.md)). Outlines get a light edge on dark pages. Your additions: **eraser size** (part and pixel, each its own) and no tools over the PDF chooser until a PDF is open |
| F ✅ | Fixes (0.4.3) | Straight mouse lines keep their corners (the finished line stays within half a pixel of the one drawn; erasing and lasso cuts keep the rest in place); keys do nothing to the hidden board behind the PDF chooser; no extra PDF redraw after scrolling; screenshots repeat exactly. README: Android updates need no uninstall (checked: one signing certificate, rising version codes) |
| I3 ✅ | PowerPoint (0.6.0) | `.pptx` inside Boarded with its own reader (no other app, offline): theme colours, placeholders through layout and master, all 187 DrawingML preset shapes from their definitions, text with bullets, numbering and Arabic, pictures (decoded at their shown size), tables with their styles, SmartArt, fallbacks; one slide at a time, filling the screen (no zoom since 0.6.1), `‹ Slide 3 / 20 ›`, keys and clickers, notes and undo per slide; PDFs and PowerPoints in one chooser with badges; split screen. CI compares every test slide with LibreOffice (all ≥ 0.99, minimum 0.98, see [perf.md](perf.md)). Plan: [plans/2026-12-08-v0.6.0-powerpoint.md](superpowers/plans/2026-12-08-v0.6.0-powerpoint.md) |
| M5a ✅ | Geometry tools (0.5.0) | Ruler, protractor, set squares 45° and 30°/60°, compass that behave like real ones: laid on the page from the ruler button, slid with one finger and turned with two (clicking into 30°/45°), drawn along in perfectly straight lines and arcs with the length or angle shown, held with a finger while the pen draws; the compass opens with its pencil leg and draws with its handle. 1 cm = one default square; on PDFs a printed cm. Design: [specs/2026-12-07-geometry-design.md](superpowers/specs/2026-12-07-geometry-design.md), speed in [perf.md](perf.md) |
| Q ✅ | Your requests (0.5.1, 2026-12-08) | Hand tool back; *Delete everything* (asks, one undo step); PDFs always centred left to right, zoom from 1.5 pages tall to the page width, zooming from the fingers' height; panes keep their middle (left to right) when they change size, the top stays (so the on-screen keyboard moves nothing); lasso eraser cuts like the lasso select; select arrow 20% bigger; pen and highlighter always tinted. Geometry fixes: × just outside each tool, a selection under a tool moves first, the nearer of needle and pencil wins on a closed-up compass |
| M5b | 3D shapes (after handwriting and the PDF fixes) | Cube, cuboid, cylinder, cone, sphere, pyramid, prism in the Shapes panel; turnable in 3D with a handle, hidden edges dashed |
| M6 ✅ | PDF + split screen | Picker grid (thumbnail + name), PDF mode with the same tools, annotations kept per PDF, per-platform discovery. **Split screen** (actions menu): the board takes the side you choose (left or right), the other side shows the PDF picker and then the PDF; a draggable divider sets the split; the same toolbar works on both sides |
| M7 | Polish | Smart Drawing (shape recognition), export PNG/PDF, settings (including drawing with fingers after a stylus), tested on a tablet |
| M8 | Web version (after M7, your request 2026-12-08) | Boarded in a browser, nothing to install, at a free GitHub Pages link (heshamhassan12345678-eng.github.io/boarded-app) that each release updates. Same board, tools, PDFs and PowerPoints as the apps. Boards and notes are kept inside the browser on that computer; PDFs and PowerPoints open with an *Open file* button or by dragging them in, and the recent ones stay listed in the chooser. Works offline once opened and can be added to the home screen or desktop like an app. Stylus pressure, mouse and touch as in the apps. Work: the file and saving code gets a browser version next to today's (21 places use device files), the PDF reader's web build, slides read without a second thread, and a Pages step in the release workflow |

## 4. Choices I made where the concept is silent (easy to change)
- Drawing: one finger draws, two fingers zoom and move. **After a stylus is used, fingers only move the board**
  (palm rejection) until the app restarts; a setting to change this comes in M7.
- The back end of a stylus erases whole strokes.
- Erasers: tap the eraser again to open the three types; the panel closes when you draw.
- Tools not built yet (now only the ruler) say when they arrive, and meanwhile move the board.
- Tapping the chosen tool again opens its settings; the shapes grid opens on the first tap (a shape has to be chosen).
- Text starts at size 28, not the concept's 16: 16 px is too small to read on a board across a classroom.
- Shapes are drawn in the pen's colour and weight.
- The 3-dot menu does not change the chosen tool. Its tools open as small windows over the board (drag by the title
  bar, × closes); menus always open above them. On small screens the windows shrink to fit.
- Calculator: degrees by default (as at school), a DEG/RAD switch. Timer: presets 1, 3, 5, 10 minutes and ±30 s;
  it rings and turns red at zero. Sticky notes are yellow and open ready to type. Inserted pictures arrive selected.
  The name picker skips names already picked until everyone has had a turn (can be switched off); the class list
  is kept on the device.
- On computers, Exit is in the 3-dot menu and also at the bottom of the actions menu.
- The right-edge swipe no longer opens the actions menu (it would fight with drawing near the edge); the grey handle does.
- Autosave one second after the last change and whenever the app goes to the background. A board that cannot be
  read, or was saved by a newer version, is kept aside instead of being overwritten.
- The pen is chosen when the app opens, in black.
- The page switcher shows "2 / 3" between the arrows (the sketch shows arrows only), and the previous arrow is dimmed on page 1.
- The highlighter is drawn at 40.5% opacity: the opacity the reference panel itself uses, measured from it.
- The zoom pill resets to 100% when tapped (from M3).
- Releases are published on the repository's Releases page when a `v*` tag is pushed, as normal releases (not pre-releases) so the "latest release" link always works.

## 5. Your answers (2026-12-04)
- **More (9 dots)**: a few tools, including a calculator, with a plain white icon. The calculator uses the Material Symbols
  `calculate` icon (`assets/icons/calculator.svg`); the coloured calculator art stays in `design/raster` only.
  Proposed companions, to confirm or swap: **timer/stopwatch**, **sticky note**, **insert image**.
- **Part eraser**: removes a whole stroke or a whole shape.
- **Shapes**: also 3D shapes (listed in the table above).
- **Repository**: public, so GitHub Actions builds cost nothing.
- **Split screen** (2026-12-05): a draggable divider; the toolbar and every tool work on both the board and the PDF side.
- **More menu** (2026-12-05): 3-dot icon; calculator (scientific), timer, stopwatch, sticky notes, insert image, random name picker, dice.
- **Text languages** (2026-12-05): English, Arabic and more. The app ships Inter (Latin, Greek, Cyrillic) and Noto Sans Arabic (right-to-left typing); other scripts use the device's own fonts.
- **Name**: the app is called **Boarded**. **Icon**: your design, cleaned up and fitted for every platform (`design/icon/`).
- **Computers** (2026-12-05): Windows, macOS and Linux open Boarded only once (starting it again brings the open window
  forward), fill the whole screen, and close with a red **Exit** button in the menu on the left (the 3-dot menu).
  Done natively in each platform's runner, without extra plugins.
- **Toolbar** (2026-12-05): the white icons use the Rounded, lighter Material Symbols (the default ones looked
  chunky). A smoother redraw of the pen, highlighter, eraser and ruler was tried in 0.3.0 and taken back at your
  request: they are your original coloured art again.
- **Pixel eraser** (2026-12-05): rubs out pen, highlighter, shapes, lines and arrows where it passes; text, sticky
  notes and pictures stay whole (the part eraser removes them). Shapes and arrows keep the rubbed parts as cuts, so
  they stay shapes (crisp when resized, arrow heads kept).
- **Lasso select** (2026-12-05): chooses exactly what is inside the loop; lines, shapes and arrows crossing it are cut
  there. Text, notes and pictures move whole when mostly inside. Selecting by tapping or dragging a box still picks
  whole things. A cut is undone together with the first change to it, and put back if you let go without changing it.
- **Hand tool** (2026-12-05): removed from the toolbar. **Brought back on 2026-12-08** (under the select arrow):
  one finger moves the board; on a PDF it scrolls up and down.
- **Shapes** (2026-12-05): every group from your Zoom screenshots except UML, BPMN and entity relationship: basic
  shapes, flowchart, callouts, equations, quadrant chart, containers and connectors (73 in all, drawn by Boarded, not
  copied). The panel has Shapes and Style tabs; groups fold, Basic shapes is open at first.
- **Styles** (2026-12-05): shapes have their own line colour, weight, solid / dashed / dotted line and fill colour;
  arrows have a tip for each end (none, open arrow, triangle, dot, diamond, bar) and a line style; sticky notes have
  8 colours (chosen while typing) and any other colour.
- **Every colour** (2026-12-05): pen, highlighter, shape lines and fills, arrows, text and sticky notes can take a
  colour picked from the board (eyedropper) and have their opacity set (5–100%). Selected things change through the
  **Style** button on the selection bar. Boards are now format 3 (colours carry their opacity); older boards open
  unchanged, and older versions of the app will not open new boards.
- **Installer** (2026-12-05): no separate installer; the per-system installers stay (Windows setup, Mac dmg, Linux .deb).
- **Android signing key** (2026-12-05): made; GitHub builds sign every APK with it, so new versions install over old ones (from 0.4.0). A backup is in your *Boarded app/signing-key* folder.
- A free Apple ID means 7-day iOS installs. AltStore refreshes them; a paid developer account would remove the limit.
- Unsigned Windows and macOS builds show a warning on first start (instructions above).
- The Android signing key must not be lost (backup: *Boarded app/signing-key*): without it, new APKs cannot install
  over old ones.

## 7. PDF mode as built (0.4.0)
- Picker: recent PDFs, then every PDF found (Android: the whole device once "All files access" is allowed; computers:
  Documents, Downloads, Desktop; iPhone/iPad: Boarded's own folder), as thumbnails with names, and *Open a PDF...*
  (the system file dialog; on phones and tablets the file is copied into Boarded so it stays available).
- A PDF opens fitted to the width; pages are drawn by PDFium as sharp as the zoom needs, and only a few are kept in
  memory. Every tool works on it. Notes are saved one second after a change, per PDF (recognised by its contents, so
  a copy of the same PDF shows the same notes), with the place you were reading.
- Split screen: board left or right, the divider drags between 20% and 80%. Undo, zoom, keys, sticky notes and
  pictures go to the side touched last. The actions menu also swaps sides, shows the board or the PDF alone, or
  goes back to the picker.
