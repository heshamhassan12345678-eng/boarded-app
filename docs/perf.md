# Speed measurements

The benchmarks live in `tool/perf/bench_test.dart`. Run them with:

    flutter test tool/perf/bench_test.dart

They use a full board as a teacher might leave it after a lesson (`tool/perf/boards.dart`):
- 3,000 handwritten pen lines with pressure, about 240,000 points;
- 300 highlighter marks;
- 150 shapes partly rubbed out.

Each number is the median of several runs, on this build machine: an ARM64 Android device with 6 cores and
12 GB, using Flutter's test engine, which draws on the CPU. A low-end tablet is several times slower, so the
**ratios** matter more than the absolute numbers. Drawing times are what the CPU spends; on a device the GPU
does part of that work.

## Baseline (v0.4.0)

| What | Time | Why it lags |
|---|---|---|
| One pen movement while writing, with pressure, 50 / 500 / 2,000 points so far | 0.67 / 1.76 / 1.90 ms | The whole line is rebuilt on every movement, several times per frame with a stylus |
| The same without pressure (finger, mouse) | 0.02 / 0.08 / 0.23 ms | |
| One frame while moving, the whole board in view (25%) | 60.3 ms | Everything is redrawn on every frame of a pan or pinch |
| One frame while moving, zoomed in (300%) | 4.1 ms | |
| Finishing a line on a full board | 3.7 ms | The whole board is recorded again |
| **Autosave of a full board** | **212 ms** | The app freezes about 1 s after every pause in writing |
| PDF page pictures in memory (60 pages, 1,920 px pane) | 234 MB | 8 pages of about 2,400 × 3,200 px are kept |

## After the fixes (v0.4.1)

Ranges are from separate runs on the same machine.

| What | v0.4.0 | v0.4.1 | How |
|---|---|---|---|
| One pen movement while writing, with pressure, 2,000 points so far | 1.9–2.8 ms | **0.05–0.09 ms** | The line grows in place: finished parts are built once, only the newest part is rebuilt (`lib/drawing/live_stroke.dart`) |
| The same without pressure | 0.20–0.23 ms | **0.05–0.07 ms** | |
| One frame while moving or zooming, whole full board in view | 60.3–60.6 ms | **3.8–6.1 ms** | The ink is shown as one picture while moving, drawn sharp again 150 ms after it stops (`ink_snapshot.dart`) |
| The frame after a new line on a full board | about 60 ms (everything again) | **4.7–5.8 ms** | The new line is drawn on top of the picture |
| Finishing a line on a full board (recording) | 2.7–5.4 ms | **0.17–0.91 ms** | Ink kept in chunks; only the changed chunk is recorded again (`ink_chunks.dart`) |
| **Autosave of a full board** | **212–293 ms** | **4.8 ms** | Each item's saved text is made once and reused; after opening, items are prepared a few at a time (`BoardDocument.encode`). PDF notes are saved the same way |
| PDF page pictures in memory (60 pages, 1,920 px pane) | 234 MB | **87 MB** (≤ 3 GB device), **177 MB** (4–6 GB) | A memory budget that follows the device; whole pages at most 2,048 px wide on small devices, and only the visible part drawn sharp when zoomed in (`pdf_pages.dart`) |
| PDF picker pictures | Every tile opened its PDF, several at once, every visit | One PDF at a time, newest tile first; kept on disk, so the next visit opens none (`thumbnails.dart`) | |

Taking the picture used while moving costs about two old frames (129–135 ms here: it covers the screen plus a
quarter on each side). It happens once per gesture, or once things have been still for 150 ms after an erase or
undo, instead of on every frame.

**Not changed:** shapes and arrows partly rubbed out are still drawn on their own layer. 150 of them cost about
4 ms more per full redraw than whole shapes, and full redraws are now rare, so the riskier clip-based drawing was
left for later. If the speed meter shows slow frames right after erasing on a real tablet, this is the next thing
to change.

**Check it on the tablet:** open the actions menu (the grey bar on the right) → **Show speed** draws two graphs at the top of the screen. The upper graph
is the drawing work and the lower graph is the app's own work. Green bars are frames drawn in time; red bars are
frames that took too long (that is the lag).

## Page backgrounds (v0.4.2)

The paper is drawn under the ink on its own layer, so writing never redraws it. It is redrawn only when the page
moves or zooms. Measured on a 1920 × 1080 view; each number is the extra time over a plain page, from two runs.
Differences under about 3 ms are within this machine's noise.

| Paper | 100% zoom | 25% zoom (the farthest out) |
|---|---|---|
| Lines, squares, graph paper, handwriting lines | within noise | within noise |
| Dots | within noise | 18.5–21.2 ms drawn directly; **2.6–2.9 ms** as one picture while moving |
| Isometric | 3.9–8.2 ms | 25.2–26.4 ms drawn directly; **3.0–3.5 ms** as one picture while moving |

How (`lib/drawing/paper.dart`):
- **Only what is on screen.** Only lines that cross the screen are drawn, each family in one call.
- **Skipped when too close.** Lines closer than 4 screen px are skipped, and from 4 to 8 px they fade in. Zoomed far
  out, graph paper's small squares simply disappear instead of turning into a grey blur.
- **Whole pixels, no smoothing.** Straight lines land on whole pixels, so they are drawn without edge smoothing. It
  would change nothing on screen and made squares at 25% cost 10 ms.
- **Dots and isometric become a picture while moving.** Their round dots and slanted lines need smoothing, so they
  use the same picture-while-moving as the ink (`ink_snapshot.dart`), redrawn sharp 150 ms after the page stops.
  - Taking that picture costs 51–68 ms here, once per gesture, and only for these two styles when zoomed far out.
  - The other styles never take a picture, so they use no extra memory.

## Geometry tools (v0.5.0)

The tools are drawn above the ink in a layer of their own, so the ink is never redrawn when a tool moves. The line
being drawn along a tool, and its label, have a layer of their own too: drawing along a ruler redraws only that
line, not the ruler. Nothing is redrawn while nothing moves (tested).

Measured on a 1280 × 800 view with the CPU drawing of the test machine. A blank frame and a frame with the tools
are timed back to back 41 times; each number is the median difference, from two runs.

| What is drawn | 100% zoom | 400% zoom |
|---|---|---|
| The ruler alone | 1.4–1.6 ms | |
| The protractor alone | 1.6–1.9 ms | |
| A set square alone | 1.0–1.7 ms | |
| The compass alone | 0.4 ms | |
| All five at once | 5.1–5.6 ms (7.8 ms before the cache below) | 3.5–3.7 ms |

How (`lib/geometry/geometry_painter.dart`):
- **Marks made once.** The tick marks of each tool are one path and its numbers one picture, made once for each
  density (every mm, every 5 mm, every cm) and drawn through the tool's position and turn.
- **Fewer marks when crowded.** mm marks are left out when they would be under 3 px apart, and numbers when they
  would overlap.

Run: `flutter test tool/perf/bench_test.dart --plain-name geometry`.

## Slides (PowerPoint)

Boarded draws PowerPoint slides itself. CI checks how close it comes to LibreOffice drawing the same test
decks (`tool/slides/references.sh`, `tool/slides/fidelity_test.dart`): both pictures are made grey and
averaged over 4 × 4 blocks at 320 px wide, and the score is 1 − the mean difference.

First run (2026-12-08, CI 48067917477, Carlito for Calibri): every slide 0.987–1.000 (text with bullets
0.987, Arabic 0.990, tables 0.996, shapes 0.997–0.998). **Minimum: 0.98.** The test decks are mostly white,
so a slide missing its title would score about 0.99: the minimum catches whole parts gone or misplaced, and
the side-by-side pictures CI keeps (artifact *slides-fidelity*) show the rest. Known differences: LibreOffice
does not make a table style's header text bold (PowerPoint and Boarded do).

With Carlito bundled (0.6.0), every test slide scores 0.990 or more (text with bullets 0.994).

**Speed** (dev box, median of 9, `flutter test tool/perf/bench_test.dart --plain-name slides`): reading a test
deck 22–36 ms (done once, away from the screen's thread); drawing one slide 1920 px wide 4–10 ms (text 7.0,
table 5.2, pictures 9.9, shapes 3.9). A slide is drawn once per size into the same page cache as PDF pages,
never while ink is being drawn; pictures are decoded at the size they are shown, and those of other slides are
let go.
