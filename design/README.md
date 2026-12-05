# Design assets

Everything here was made from the original `Assets` and `Sketch and concept` folders by `tool/assets/`.
Rebuild with the commands in the main README. `python -m unittest tool/assets/test_assets.py` checks the results (it also runs in CI).

## What was wrong with the originals

The tool art (pen, marker, eraser, ruler, calculator) was AI-generated and saved as screenshots: zoomed, JPEG-compressed,
on a dark or white background, with stray lines at the edges. The icons were fine (Material Symbols PNGs), except
`png.png`, `png(1).png` and `png(2).png`, which are fully transparent: 0 visible pixels, so there was nothing to fix.

## raster/: clean cut-outs (masters, not shipped in the app)

| File | Source | Size |
|---|---|---|
| `pen.png`, `marker.png`, `eraser.png` | `file_0000…65d0….png`: the lossless original behind the screenshots | 483×255, 472×286, 444×212 |
| `highlighter-yellow.png` | `file_0000…8f50….png` | 468×282 |
| `ruler.png` | `Screenshot_…23-48-07…jpg` (only source) | 682×270 |
| `calculator.png` | `1795717187567.jpg`; kept as a master only: in the app the calculator gets a plain white icon (`../assets/icons/calculator.svg`) | 519×722 |

How the background was removed. Each edge pixel is a blend `P = a·F + (1−a)·B` of the object colour F and the
background B:
- B is the median of the crop's border.
- Only background connected to the border can become transparent, so light details inside an object stay solid
  (the calculator's button rims would otherwise turn see-through).
- F comes from the nearest pixel far enough inside to be unaffected by the background: 2 px for the crisp PNGs,
  4 px for the blurry JPEGs.
- a is the projection of `P−B` onto `F−B`. The output colour is F, so edges stay clean on any background.
- Soft edges are limited to 3 px, the widest real anti-aliasing measured in the sources. Anything further out was glow or noise.
- Only the largest connected shape is kept. Tools that run off the left edge keep that edge flat and solid.

Checks: transparent background, edge colour within 20/441 of the object (the first attempt was 200–330, a dark halo),
one shape and no specks, 4 px margin, native resolution. Preview: `previews/cutouts-on-three-backgrounds.png`.

## ../assets/tools/: the SVGs the app uses

Since 2026-12-05 the app draws a smoother redraw of the art (`draw_tools.py`), because the
traced tools looked chunky in the toolbar: the same tools coming out of the bar's left edge,
with slimmer bodies, smooth curves, and light and shade laid over the colours so a chosen
colour still looks round. `AppToolArt` in `test_assets.py` checks it (shape, left edge,
shading, tinting).

## tools-traced/: exact traces of the original art

Drawn by `svg_tools.py` from numbers measured on the cut-outs:
- `measure.py`: sub-pixel edges and colour regions.
- `fit_shapes.py`: corners fitted as elliptical arcs or squircle-like Béziers, sweeps (pen cone, marker shoulders, highlight band) as cubic Béziers, with 0.2–0.6 px mean error (1.4 px on the blurry ruler).
- `measure_details.py`: tick, dot, dash and collar positions, taken at the half-tone colour boundaries.

| SVG | Outline overlap with the art (IoU) | Mean colour error /441 |
|---|---|---|
| pen | 0.995 | 1.2 |
| marker | 0.999 | 1.3 |
| eraser | 0.998 | 2.7 |
| ruler | 0.999 | 3.5 |

The first, eyeballed attempt scored 0.953–0.962 IoU, with a colour error of 40.7 on the eraser.

**Tinting.** Elements whose id starts with `tint-` take the colour the user picks; the app's `ToolTint` does this while parsing.
- `pen.svg`: `tint-stripe` and `tint-cap` take the chosen colour.
- `marker.svg`: `tint-body` takes the chosen colour; `tint-highlight` ×1.064, `tint-collar` ×0.93 and `tint-tip` ×1.08.

The marker factors were measured on the white and the yellow art. They reproduce the yellow highlighter within 3–10/441
(`previews/tinting.png`: the top row is the tinted SVG next to the original yellow art).

## palette.json → lib/tools/palette.dart (generated)

- **Pen:** the 24 standard colours sampled from the reference colour panel (6 rows of 4), plus its 2 custom colours.
  Default pen colour: black.
- **Highlighter:** the reference panel shows the inks at one opacity over its dark background. Highlighter inks are fully
  saturated, so the opacity is the smallest one that keeps every ink in range: **0.405**. The inks are then
  `#F2FD16 #9BFA51 #6AFFF0 #BE92FC #F99FE1 #FEC474`.

## icons/ (48 px) and ../assets/icons/ (24 px)

Official Material Symbols SVGs (Outlined, weight 400), fetched by `fetch_icons.sh`. Rendered at 1000 px, the 48 px set
matches the PNGs in `Assets` with IoU 0.997–1.000, so they are the same glyphs, now as vectors.

## concept/

The concept sketches with metadata removed: overview, main board, annotated tools, PDF mode, actions menu.
The browser screenshot (`…17-45-20…`) is left out because it shows open tabs; the same content is in `tools-annotated.jpg`.
The Zoom reference screenshots used for colours and layout are not in the repository (they show a personal meeting window).
