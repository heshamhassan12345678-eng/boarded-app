# Improvements before step 5 (geometry): design

Date: 2026-12-06. Status: waiting for the owner's approval.

## Why

Boarded is used on low-end school tablets. It lags while writing, while moving or zooming the board,
and in PDF mode (the owner named all three). Lessons often come as PowerPoint files, and these must
open **inside Boarded**, never handed to another app, so a teacher can write on them like on a PDF. Boards
need paper backgrounds, such as lines for writing or squares for maths. Long PDFs need quicker ways to move
around: a page button, scroll bars and search.

## Goals

1. **Speed.** No visible lag while writing, moving/zooming, or reading PDFs on a low-end tablet. This is
   proven with measured before/after numbers, plus a speed meter the owner can switch on with the device in hand.
2. **PDF navigation.**
   - A page button `‹ Page 3 / 12 ›` replaces the board's next/new-page control whenever a PDF is shown. Tapping
     the number opens "Go to page".
   - Scroll bars in the PDF chooser and in PDF mode.
   - Search for a PDF by its name in the chooser.
3. **Board backgrounds.** Each page has its own colour and style (plain, lines, squares and more).
4. **PowerPoint inside Boarded.** `.pptx` files open in Boarded's own reader, one slide at a time, with the
   same tools as PDFs and notes saved for each slide.

## Non-goals

- Playing animations, transitions, video or sound. Each slide shows its finished state.
- Editing the slides themselves or saving back to `.pptx`. Notes are Boarded's own, like on PDFs.
- Old binary `.ppt` files. Boarded shows a clear message asking for `.pptx`.
- Word, Excel, Keynote files.
- Export (PNG/PDF), which stays in step 7.

## Anti-goals (failure even if it "works")

- Opening slides through any other app, website or service. No internet is needed.
- Making lines look worse to gain speed. Smoothing, anti-aliasing and pressure look stay the same, and this
  is pixel-checked.
- Breaking existing boards or PDF notes. Old files open unchanged.
- A much bigger download. The app may grow by at most about 2 MB in total.

## Decisions made by the owner

- **PowerPoint.**
  - Opens inside the app with Boarded's own reader; external apps were explicitly refused.
  - One slide at a time, filling the screen like presenting.
  - ‹ › and the page button change slides.
  - Notes are kept per slide.
- **Background.** Each page has its own, with a "Use on every page" button.
- **Lag.** Seen while writing, while moving or zooming, and in PDF mode. The device was not named.
- **PDF page button.** Replaces "next page" in PDF mode, shows the page, and tapping it changes the page.
- **Scroll bars.** In the PDF chooser and in PDF mode.
- **Search.** By PDF name in the chooser.

## Approaches considered

**PowerPoint**

| Approach | Trade-off | Verdict |
|---|---|---|
| A. Boarded reads `.pptx` itself: unzip, parse the XML, draw each slide with Flutter's canvas | Works on all 6 platforms, offline, small, and slides become pictures the existing tools can write on. Fidelity is good for school slides (text, pictures, shapes, tables, backgrounds) but not perfect: charts use their saved picture, and fonts are stand-ins. | **Chosen** |
| B. Convert with PowerPoint, LibreOffice or Keynote when installed (computers only) | Exact look, but uses an external app and does nothing on tablets. | Refused by the owner |
| C. `offline_document_viewer` package (PPTXjs in a WebView) | Read-only widget with no slide pictures, so the notes and tools can't sit on it. No Linux, about 6 MB, version 0.1.0 by one person. | Rejected |
| D. Online conversion service | Needs internet and sends school files out. | Rejected |
| E. Tell teachers to "Save as PDF" | Already works, but it is not PowerPoint support. | Kept only as a tip |

**Speed:** measure first, then fix the measured causes. Lowering drawing quality was rejected under the
anti-goals.

## Design

### Part 1: Speed (release v0.4.1)

**Causes found in the code (2026-12-06)**

1. **Writing.**
   - Every pointer move builds a new `Stroke`, so its cached `Path` (an `Expando` keyed by the stroke) misses.
     The whole line is rebuilt from its first point on every move, which costs O(n) per move and O(n²) per line.
   - Pressure lines (`_outline`) make 6 points per input point, which makes this worse.
2. **Moving or zooming.**
   - `_InkPainter` replays one Picture holding every item on every frame, with no culling of off-screen items.
   - Each finished line re-records the whole Picture.
3. **Cut shapes and arrows.** Each item with cuts gets its own `saveLayer` with `BlendMode.clear` on every
   frame, which means one offscreen pass per item. This is slow on weak GPUs.
4. **PDF memory.**
   - Page pictures are drawn at widths of [480, 960, 1600, 2400, 3200]. On a common tablet at fit width a page
     is about 2,400 px wide: 2400 × 3394 × 4 B ≈ 33 MB each.
   - `keep: 8` allows about 260 MB, or about 460 MB at 3200 px. That is heavy for a 2–3 GB device.
5. **PDF chooser.**
   - Each thumbnail opens the whole PDF, with no limit on how many open at once.
   - Thumbnails live only in memory, so they are redone every session.

**Measure.**
- Add `test/perf/` benchmarks, tagged so they don't slow the normal test run. They use generated big boards:
  - 3,000 pen lines with pressure;
  - 300 highlighter lines;
  - 150 shapes and arrows with cuts;
  - 10 pictures;
  - a 60-page fake PDF.
- They time:
  - one live-line update at 50, 500 and 2,000 points;
  - a full frame at fit zoom and at 3× zoom;
  - adding one line to a full board;
  - the peak memory of PDF page pictures while scrolling 60 pages.
- Record the numbers before and after each fix in `docs/perf.md`. Compare on the same machine; absolute CI
  times are noisy.

**Fixes** (each is kept only if it measurably helps, and each passes a pixel check against the old drawing)

1. **Live line grows in place.** Keep a growing Path for the line being drawn. For pressure lines, freeze
   finished chunks and rebuild only the last few segments. The committed line is built exactly as today, so the
   pixel check compares the live and committed looks.
2. **Draw only what is on screen.**
   - Use a grid index (cells of about 512 page units mapped to items), recorded as one Picture per cell, so
     adding a line re-records one cell, not the board.
   - If moving is still slow when measured, add raster tiles:
     - while only panning, reuse tiles;
     - while pinching, scale the last tiles;
     - redraw sharp about 150 ms after the fingers stop;
     - cap tile memory (about 48 MB on low-memory devices).
3. **Cuts without extra layers.** Build a clip path once per item: its box minus the cut areas, joined with
   `Path.combine(difference, …)`. Cache it and draw the item clipped. Keep `saveLayer` only where the pixel
   check shows a difference.
4. **PDF pictures within a memory budget.**
   - Count bytes (w × h × 4), not pages.
   - The budget depends on device memory (Android `ActivityManager.MemoryInfo.totalMem` via the existing
     `boarded/storage` channel, or a new one; elsewhere a conservative default). For example: 96 MB at ≤ 3 GB,
     192 MB at ≤ 6 GB, otherwise 320 MB.
   - Full-page width is capped at 2,048 px on low-memory devices. When zoomed beyond the cap, draw only the
     visible part sharp, using pdfrx `render(x:, y:, width:, height:, fullWidth:, fullHeight:)`.
   - Keep cheap 480 px copies of nearby pages so scrolling never shows blank pages.
   - Cancel renders of pages that scrolled away (`cancellationToken`).
5. **Chooser thumbnails.**
   - A queue: one at a time, visible tiles first, and tiles that scroll away are dropped.
   - A disk cache in app support `thumbs/`, keyed by path + size + modified time, 240 px PNG.
   - The memory cache stays.
6. **Speed meter.** A "Show speed" switch in the 3-dot menu turns Flutter's `PerformanceOverlay` on. It is off
   by default and remembered in settings, so the owner can check on their own tablet.

### Part 2: PDF navigation (release v0.4.1)

**Page button**
- Shown at the bottom right of the PDF pane, in PDF mode or on the PDF side of split screen. The board side
  keeps its own PageSwitcher.
- It reads `‹  Page 3 / 12  ›`. The current page is the page under the middle of the pane (`layout.pageAt`).
- ‹ and › scroll, animated, to the top of the previous or next page.
- Tapping the middle opens "Go to page": a number field with the numeric keyboard, "of 12", and Go or Enter.
  Out-of-range numbers show a hint and are not accepted.
- Keys: `pdf-page-prev`, `pdf-page`, `pdf-page-next`, `pdf-goto-field`, `pdf-goto-go`.
- The keyboard and slide clickers work: PageUp and PageDown, and ↑ / ↓ when nothing is being typed.

**Scroll bar in PDF mode**
- A custom bar on the right of the PDF pane, because the pane is a zoom/pan view, not a ScrollView.
- Thumb length = visible height / document height.
- Dragging the thumb scrolls. Tapping the track jumps there.
- A bubble shows "Page 7" while dragging.
- It is thin at rest and widens while touched, at least 44 px wide to touch.
- It sits left of the grey 3-dot menu handle wherever they would overlap.

**Scroll bar in the chooser**
- `Scrollbar(thumbVisibility: true, interactive: true)` on the grid, thick enough for fingers.

**Search in the chooser**
- A field at the top filters the recent and the on-device lists by file name, without the extension.
- Matching ignores case. Arabic is normalised:
  - أ إ آ ٱ → ا
  - ة → ه
  - ى → ي
  - tashkeel and tatweel are removed
- Words separated by spaces must all match.
- A clear (×) button empties the field. When nothing matches, it says "No files match "…"".

### Part 3: Board backgrounds (release v0.4.2)

**Model**
- `BoardPage.background = {colour, style, size, lineColour}`. The board format moves to version 4, and a
  missing background means white and plain.
- An older app opening a version-4 board already sets it aside safely instead of overwriting it.
- New pages take the current page's background.

**Styles**
- plain
- lines (ruled)
- squares
- dots
- graph paper (small squares, darker every 5th)
- handwriting lines (4-line school ruling)
- isometric (triangle grid, useful for 3D in step 5)

A size slider sets the spacing (default 40 page units).

**Colours**
- Page colours: white (default), cream, light grey, dark grey, black, chalkboard green, navy, then "+" and
  the eyedropper.
- The page colour has **no opacity slider**, since nothing lies behind the page. This is the one exception to
  "every colour has opacity", and it is stated in the panel.
- Pattern lines have colour + opacity. They default to grey-blue on light pages and white at 25% on dark ones,
  and follow the page colour unless the teacher picked a line colour.

**Where**
- 3-dot menu → "Page background" opens a panel with colours, styles, size, line colour and "Use on every page".

**Drawing**
- A `SurfaceBackground` (the hook PDF mode already uses) paints the colour and only the visible lines.
- Patterns are anchored to the page, so they move and zoom with the ink.
- Lines closer than 4 screen px are skipped, with a fade at 4–8 px, so zooming out stays fast.

**Dark pages**
- The eraser ring, lasso and box outlines and the selection handles get a contrasting edge, so they show on
  any colour.
- The eyedropper can pick the page colour.

**Undo:** background changes are not undo steps (they work like zoom; *builder's call*, easy to change).

### Part 3b: Eraser size (owner's addition for v0.4.2)

Asked for on 2026-12-06 together with the go-ahead for v0.4.2: "being able to change the eraser size".

- The eraser panel gets a **Size** slider under the three eraser types. It shows the size in screen pixels
  (the eraser's diameter), from 8 to 160 px.
- The part eraser and the pixel eraser each keep their own size: making the pixel eraser big to wipe an area
  must not make the part eraser start removing whole strokes over that area. The slider changes the chosen
  eraser's size; the lasso eraser has no size, so the slider is hidden for it.
- The defaults are today's sizes (part 20 px, pixel 28 px), so nothing changes until a teacher moves the slider.
- Sizes stay on screen whatever the zoom, as now. The ring shown while erasing follows the size. The back of a
  stylus (the part eraser) uses the part eraser's size.
- Like the pen's weight, the size is kept while the app is open, not between sessions.

*Builder's calls:* separate sizes per eraser, the range, keeping the panel's "choose and close" behaviour (the
slider works on the eraser already chosen, and the panel stays open while it moves).

### Part 4: PowerPoint inside Boarded (release v0.5.0)

**Files**
- `.pptx`, `.ppsx`, `.potx`, `.pptm` open (macros are ignored).
- `.ppt` shows: "This is an old PowerPoint file (.ppt). Open it in PowerPoint and save it as .pptx."

**Chooser**
- It lists PDFs and PowerPoints together, with a small PDF/PPT badge on each tile.
- A PowerPoint thumbnail is its first slide, drawn by Boarded's reader.
- The device scan, "Open a file…" and search include PowerPoint files.
- The menu entry becomes "PDF & PowerPoint". In split screen, the document side can be either kind.

**Reader** (`lib/slides/`, pure Dart plus Flutter's canvas)

*Libraries*
- `archive` (unzip) and `xml` (parse) are already in the lock file as transitive dependencies; they become
  direct ones.

*Parsing*
- `presentation.xml` gives the slide size and order, skipping hidden slides. Each slide is then read with its
  layout, master and theme through the relationship files.
- Parsing runs in `Isolate.run` and returns a plain slide model. Drawing (vector work) runs on the UI thread
  into a Picture.

*Inheritance and theme*
- Placeholders take their position and text styles from the layout, then the master, then the presentation
  defaults.
- Theme colours (`schemeClr`) apply `lumMod`, `lumOff`, `tint`, `shade` and `alpha`. Theme fonts (`+mj`/`+mn`)
  are resolved.

*Drawn*

| Part | Details |
|---|---|
| Backgrounds | solid, gradient, picture; inherited |
| Shapes | preset shapes, mapped to Boarded's 73 shapes where they match, otherwise drawn from DrawingML preset geometry; custom geometry paths |
| Fills | solid, gradient, picture, none |
| Outlines | width, dash, arrowheads mapped to Boarded's tips |
| Layout | rotation, flips, groups |
| Pictures | png, jpg, gif, bmp, webp, with crop; decoded at the needed size |
| Text | paragraphs and runs: size, bold, italic, underline, strike, colour, font, alignment, right-to-left; bullets and numbering, indents, line and paragraph spacing, vertical anchor, insets, shrink-to-fit scale, wrapping |
| Tables | grid, merged cells, fills, borders, text |
| SmartArt | from the drawing PowerPoint saves with it (`dsp:drawing`) |
| Charts, equations, embedded objects | their saved fallback picture (`mc:AlternateContent`), otherwise a labelled grey box |
| Video and sound | their poster picture |
| EMF/WMF pictures | their fallback if any, otherwise a labelled box |

*Fonts*
- Calibri → Carlito (metric-compatible, OFL, so lines wrap like in PowerPoint). Bundled only if the size budget
  allows; *builder's call*.
- Everything else → Inter for Latin and Noto Sans Arabic for Arabic, both already bundled.

**Viewing**
- One slide at a time, fitted to the pane on grey.
- Pinch zooms inside the slide, and the zoom pill resets to fit.
- The same page button reads `‹ Slide 3 / 20 ›`, and tapping it opens "Go to slide".
- Keys: ← → ↑ ↓, PageUp, PageDown and Space (slide clickers). There is no swipe, because two fingers already
  pan.

**Notes**
- Each slide has its own notes and undo history, like board pages.
- They are saved through the existing notes store under the file's fingerprint as
  `{format: boarded-slide-notes, slides: [...]}`.

**Shared plumbing**
- `PdfSource` becomes `DocumentSource`: page sizes + `renderPage(index, width)`.
- Slides use the same budgeted picture cache from Part 1, so memory stays bounded.

**Fidelity check**
- Test decks are generated with python-pptx: text, bullets, Arabic, tables, pictures, shapes, groups,
  gradients, placeholders and themes.
- In CI only, LibreOffice draws reference pictures of the same decks. Boarded's slides are compared to them
  with a similarity score per slide, and a minimum score is set.
- LibreOffice is never shipped and never used by the app.
- The owner's own lesson decks, if provided, are tested locally and kept out of the public repo.

## Order and releases

- v0.4.1 = Parts 1 + 2.
- v0.4.2 = Parts 3 and 3b.
- v0.5.0 = Part 4.

Each release gets:
- tests, analysis and format;
- CI, then the build on all platforms by hand before tagging;
- a tagged release;
- the README and the plan updated;
- all 13 links checked.

Step 5 (geometry) follows.

## Left to the builder

- Exact cell, tile and budget sizes, set from the measurements.
- Whether raster tiles (Part 1, fix 2) are needed after the per-cell Pictures.
- Whether Carlito fits the 2 MB budget.
- Exact pattern line colours and handwriting-line proportions.
- How each rare DrawingML feature degrades, as long as nothing crashes and a box marks what can't be drawn.

## Risks

- **Real-world decks vary widely.** Some will look different from PowerPoint. Fallback pictures and the
  similarity check limit this, and the owner's decks are the real test.
- **Device memory detection** is not available on every platform, so the defaults are conservative.
- **Speed is only proven on a real low-end tablet.** The speed meter and the owner's check close that gap.
