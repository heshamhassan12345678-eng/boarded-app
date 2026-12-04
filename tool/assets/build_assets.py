"""Build Boarded App's assets from the raw files in the original Assets folder.

    python tool/assets/build_assets.py [--src "/mnt/android/Boarded app/Assets"] [--concept "<folder>"]

Writes:
  design/raster/*.png   tool art cut out of its background (masters, not shipped)
  design/palette.json   pen and highlighter colours sampled from the reference panels
  design/concept/*.jpg  concept sketches, metadata stripped
The SVGs in assets/tools/ are drawn by hand from measurements of design/raster
(see measure.py); test_assets.py checks they still match.

How the cut-out works: the tools were drawn on a flat dark background. Each edge
pixel is a blend P = a*F + (1-a)*B of the object colour F and the background B.
B is measured from the region border, F is taken from the nearest solid interior
pixel, and a is the projection of (P-B) onto (F-B). The output keeps F as the
colour, so edges stay clean on any background (no dark halo).
"""
from __future__ import annotations

import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from test_assets import components, erode, nearest_interior_colour, shift  # noqa: E402

DEFAULT_SRC = "/mnt/android/Boarded app/Assets"
DEFAULT_CONCEPT = "/mnt/android/Boarded app/Sketch and concept"

PNG_WHITE = "file_0000000065d082119266d5dbb5acb724.png"   # pen, white marker, eraser (lossless)
PNG_YELLOW = "file_000000008f508211861694694db9215e.png"  # pen, yellow highlighter, eraser (lossless)
RULER_JPG = "Screenshot_2026-11-26-23-48-07-972_com.openai.chatgpt-edit.jpg"
CALC_JPG = "1795717187567.jpg"
PEN_PANEL = "Screenshot_2026-11-27-03-07-53-011_us.zoom.videomeetings-edit.jpg"
MARKER_PANEL = "Screenshot_2026-11-29-19-54-06-656_us.zoom.videomeetings-edit.jpg"

# name, source, crop box (x0, y0, x1, y1) in source pixels, runs off the left edge?, blur radius.
# Left edges: the PNG strip starts at x=176 (that column still blends with the white
# page), the ruler JPEG has a white bar up to x=8.
# Blur radius: how far in from the edge the source still mixes in background. The
# lossless PNGs are crisp (2 px); JPEG blur and ringing reach about 4 px.
CUTOUTS = [
    ("pen", PNG_WHITE, (177, 100, 708, 392), True, 2),
    ("marker", PNG_WHITE, (177, 565, 708, 885), True, 2),
    ("eraser", PNG_WHITE, (177, 1080, 708, 1328), True, 2),
    ("highlighter-yellow", PNG_YELLOW, (177, 565, 704, 885), True, 2),
    ("ruler", RULER_JPG, (9, 215, 717, 520), True, 4),
    ("calculator", CALC_JPG, (230, 120, 830, 920), False, 4),
]

CONCEPT = {  # output name -> source sketch. The browser screenshot (17-45-20) is left out on purpose.
    "overview": "Screenshot_2026-12-04-17-47-09-599_org.mozilla.firefox-edit.jpg",
    "main-board": "Screenshot_2026-12-04-17-44-52-715_org.mozilla.firefox-edit.jpg",
    "tools-annotated": "Screenshot_2026-12-04-17-45-32-563_org.mozilla.firefox-edit.jpg",
    "pdf-mode": "Screenshot_2026-12-04-17-45-48-237_org.mozilla.firefox-edit.jpg",
    "actions-drawer": "Screenshot_2026-12-04-17-47-24-538_org.mozilla.firefox-edit.jpg",
}

PAD = 4


def load_rgb(path: str) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)


def border_background(region: np.ndarray, flush_left: bool) -> tuple[np.ndarray, float]:
    """Median colour and noise of the region's border (the object never touches it, except a cut-off left edge)."""
    parts = [region[0], region[-1], region[:, -1]]
    if not flush_left:
        parts.append(region[:, 0])
    px = np.concatenate(parts)
    bg = np.median(px, axis=0)
    noise = float(np.sqrt(((px - bg) ** 2).sum(axis=1)).std())
    return bg, noise


SOLID = 45.0  # colour distance from the background above which a pixel is object, not background
EDGE = 3      # anti-aliasing in the sources is at most 3 px wide (measured)
LEFT_PAD = 4  # columns replicated on the left of cut-off tools so the cut behaves like continuing object


def cut_out(rgb: np.ndarray, flush_left: bool, blur: int) -> np.ndarray:
    bg, noise = border_background(rgb, flush_left)
    if flush_left:
        rgb = np.concatenate([np.repeat(rgb[:, :1], LEFT_PAD, axis=1), rgb], axis=1)
    dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
    floor = max(6.0, 4.0 * noise)

    # Background is only what connects to the image border. Light details enclosed
    # by the object (e.g. the rim around the calculator buttons) stay opaque.
    outside = border_connected(dist <= SOLID)
    solid = ~outside
    interior = erode(solid, blur)  # colours this deep inside are untouched by the background
    edge = outside & dilate(solid, EDGE)

    colour = nearest_interior_colour(rgb, interior, iterations=14)
    fb = colour - bg
    denom = np.maximum((fb ** 2).sum(axis=2), 40.0 ** 2)
    alpha = np.clip(((rgb - bg) * fb).sum(axis=2) / denom, 0.0, 1.0)
    alpha[interior] = 1.0
    alpha[outside & ~edge] = 0.0          # haze or glow further out than real anti-aliasing
    alpha[outside & (dist < floor)] = 0.0  # sensor/JPEG noise

    # Keep only the main object: drop specks and stray lines from the screenshot.
    alpha[~largest_component(alpha > 0.0)] = 0.0

    out_rgb = np.where(interior[..., None], rgb, colour)
    out = np.dstack([out_rgb, alpha * 255.0])
    return out[:, LEFT_PAD:] if flush_left else out


def dilate(mask: np.ndarray, r: int) -> np.ndarray:
    out = mask.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            out |= shift(mask, dy, dx, False)
    return out


def label(mask: np.ndarray) -> np.ndarray:
    """8-connected component labels (-1 outside the mask). Min-label propagation with pointer jumping."""
    h, w = mask.shape
    labels = np.where(mask, np.arange(h * w, dtype=np.int64).reshape(h, w), -1)
    big = np.int64(h * w + 1)
    while True:
        cur = np.where(mask, labels, big)
        best = cur.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dy or dx:
                    best = np.minimum(best, shift(cur, dy, dx, big))
        flat = np.where(mask, best, -1).ravel()
        valid = flat >= 0
        flat[valid] = flat[flat[valid]]  # jump to the label's own label
        best = flat.reshape(h, w)
        if np.array_equal(best, labels):
            return labels
        labels = best


def largest_component(mask: np.ndarray) -> np.ndarray:
    labels = label(mask)
    ids, counts = np.unique(labels[mask], return_counts=True)
    return labels == ids[np.argmax(counts)]


def border_connected(mask: np.ndarray) -> np.ndarray:
    labels = label(mask)
    edge_ids = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
    edge_ids = edge_ids[edge_ids >= 0]
    return np.isin(labels, edge_ids)


def crop(rgba: np.ndarray, flush_left: bool) -> np.ndarray:
    ys, xs = np.nonzero(rgba[..., 3] > 0)
    h, w = rgba.shape[:2]
    y0, y1 = max(ys.min() - PAD, 0), min(ys.max() + PAD + 1, h)
    x0 = 0 if flush_left else max(xs.min() - PAD, 0)
    x1 = min(xs.max() + PAD + 1, w)
    return rgba[y0:y1, x0:x1]


def bleed(rgba: np.ndarray, iterations: int = 6) -> np.ndarray:
    """Copy edge colours into the transparent area so GPU scaling cannot pull in black."""
    rgb, a = rgba[..., :3], rgba[..., 3]
    filled = nearest_interior_colour(rgb, a > 0, iterations=iterations)
    out = rgba.copy()
    out[..., :3] = np.where((a > 0)[..., None], rgb, filled)
    return out


def build_rasters(src: str) -> None:
    out_dir = os.path.join(ROOT, "design", "raster")
    os.makedirs(out_dir, exist_ok=True)
    for name, file, (x0, y0, x1, y1), flush_left, blur in CUTOUTS:
        region = load_rgb(os.path.join(src, file))[y0:y1, x0:x1]
        rgba = bleed(crop(cut_out(region, flush_left, blur), flush_left))
        img = Image.fromarray(np.clip(np.rint(rgba), 0, 255).astype(np.uint8), "RGBA")
        img.save(os.path.join(out_dir, name + ".png"), optimize=True)
        print(f"raster  {name:20s} {img.width}x{img.height}")


def sample(img: np.ndarray, cx: int, cy: int, r: int = 8) -> list[int]:
    return np.median(img[cy - r:cy + r, cx - r:cx + r].reshape(-1, 3), axis=0).round().astype(int).tolist()


def hexc(c) -> str:
    return "#%02X%02X%02X" % tuple(int(v) for v in c)


def build_palette(src: str) -> None:
    pen = load_rgb(os.path.join(src, PEN_PANEL))
    xs, ys = [42, 122, 202, 282], [100, 180, 260, 340, 420, 500]
    standard = [hexc(sample(pen, x, y)) for y in ys for x in xs]
    custom = [hexc(sample(pen, x, 655)) for x in (202, 282)]

    mk = load_rgb(os.path.join(src, MARKER_PANEL))
    panel = np.array(sample(mk, 330, 250, 4), dtype=float)
    shown = np.array([sample(mk, x, 110) for x in (57, 137, 217, 297)] + [sample(mk, x, 190) for x in (57, 137)], float)
    # The panel shows each highlighter ink at one opacity a over its own background:
    #   shown = a * ink + (1 - a) * panel.
    # Highlighter inks are fully saturated, so a is the smallest opacity that keeps every
    # channel of every ink within 0..255:  ink <= 255  <=>  a >= (shown - panel) / (255 - panel).
    opacity = float(np.clip(((shown - panel) / (255.0 - panel)).max(), 0.2, 1.0))
    inks = np.clip((shown - (1 - opacity) * panel) / opacity, 0, 255).round()
    highlighter = [hexc(c) for c in inks]

    data = {
        "pen": {"standard": standard, "custom_defaults": custom, "default": standard[5]},  # black: the natural whiteboard default
        "highlighter": {"standard": highlighter, "opacity": round(opacity, 3), "default": highlighter[0],
                        "shown_on_panel": [hexc(c) for c in shown], "panel_background": hexc(panel)},
        "ui": {"panel": "#1E1F22", "panel_raised": "#2B2D31", "accent": "#4C8DFF", "board": "#FFFFFF"},
    }
    path = os.path.join(ROOT, "design", "palette.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    write_dart_palette(data)
    print(f"palette pen {len(standard)} colours, highlighter {len(highlighter)} colours at opacity {opacity:.3f}")


def write_dart_palette(data: dict) -> None:
    """lib/tools/palette.dart, generated so the app and design/palette.json never disagree."""
    def colour_list(name: str, values: list[str]) -> str:
        """Laid out the way `dart format` lays it out: one line when it fits in 80 columns."""
        items = [f"Color(0xFF{v[1:]})" for v in values]
        one_line = f"const List<Color> {name} = [{', '.join(items)}];"
        if len(one_line) <= 80:
            return one_line + "\n"
        return f"const List<Color> {name} = [\n" + "".join(f"  {i},\n" for i in items) + "];\n"

    pen, hl = data["pen"], data["highlighter"]
    text = (
        "// GENERATED by tool/assets/build_assets.py from design/palette.json. Do not edit.\n"
        "import 'dart:ui' show Color;\n\n"
        "/// Pen colours, 4 per row as in the reference colour panel.\n"
        + colour_list("penColours", pen["standard"]) + "\n"
        + colour_list("penCustomDefaults", pen["custom_defaults"]) + "\n"
        f"const Color defaultPenColour = Color(0xFF{pen['default'][1:]});\n\n"
        "/// Highlighter inks; drawn at [highlighterOpacity] so the board shows through.\n"
        + colour_list("highlighterColours", hl["standard"]) + "\n"
        f"const Color defaultHighlighterColour = Color(0xFF{hl['default'][1:]});\n\n"
        f"const double highlighterOpacity = {hl['opacity']};\n"
    )
    with open(os.path.join(ROOT, "lib", "tools", "palette.dart"), "w", encoding="utf-8") as f:
        f.write(text)


def build_concept(folder: str) -> None:
    out_dir = os.path.join(ROOT, "design", "concept")
    os.makedirs(out_dir, exist_ok=True)
    for name, file in CONCEPT.items():
        img = Image.open(os.path.join(folder, file)).convert("RGB")  # drops EXIF and ICC metadata
        if img.width > 2400:
            img = img.resize((2400, round(img.height * 2400 / img.width)), Image.LANCZOS)
        img.save(os.path.join(out_dir, name + ".jpg"), quality=88, optimize=True, progressive=True)
        print(f"concept {name:20s} {img.width}x{img.height}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=DEFAULT_SRC)
    ap.add_argument("--concept", default=DEFAULT_CONCEPT)
    args = ap.parse_args()
    build_rasters(args.src)
    build_palette(args.src)
    build_concept(args.concept)


if __name__ == "__main__":
    main()
