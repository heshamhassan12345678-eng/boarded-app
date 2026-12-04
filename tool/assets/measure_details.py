"""Measure the small inner details used in svg_tools.py.

    python tool/assets/measure_details.py

Ruler ticks, eraser dots and dashes, and the marker collar: positions and sizes are read
where the colour crosses half-way between the detail and its surroundings (sub-pixel).
"""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from build_assets import label  # noqa: E402
from measure import edges  # noqa: E402


def load(name: str):
    with Image.open(os.path.join(ROOT, "design", "raster", name + ".png")) as im:
        a = np.asarray(im.convert("RGBA"), dtype=np.float64)
    return a[..., :3], a[..., :3].mean(2), a[..., 3] / 255.0


def crossings(line: np.ndarray, split: float) -> list[float]:
    f = line - split
    idx = np.nonzero(f[:-1] * f[1:] < 0)[0]
    return [round(float(i + 0.5 - f[i] / (f[i + 1] - f[i])), 2) for i in idx]


def blobs(rgb, alpha, target, tol):
    """Bounding boxes of the regions close to `target` colour (x0, x1, y0, y1, pixels)."""
    m = (np.sqrt(((rgb - np.array(target)) ** 2).sum(2)) < tol) & (alpha > 0.99)
    lab = label(m)
    out = []
    for i in np.unique(lab[m]):
        ys, xs = np.nonzero(lab == i)
        if len(ys) >= 30:
            out.append((int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max()), len(ys)))
    return sorted(out)


def main() -> None:
    rgb, lum, alpha = load("ruler")
    split = (180 + 109) / 2  # luminance of the ruler body and of a tick
    print("ruler ticks: x edges at y=230 ->", crossings(lum[230], split))
    for x0, x1, *_ in blobs(rgb, alpha, (150, 120, 40), 60):
        cx = (x0 + x1 + 1) / 2
        print(f"  tick at x~{cx:.1f}: y edges {crossings(lum[:, int(cx)], split)}")

    rgb, lum, alpha = load("eraser")
    top = ((229 + 205 + 155) / 3 + (148 + 124 + 76) / 3) / 2      # light band vs. dot colour
    bottom = ((202 + 175 + 113) / 3 + (148 + 124 + 76) / 3) / 2  # dark band vs. dot colour
    print("eraser dots/dashes: x edges at y=41 ->", crossings(lum[41], top), " y=171 ->", crossings(lum[171], bottom))
    for x in (120, 196, 271):
        print(f"  column {x}: y edges (light band) {crossings(lum[:, x], top)[:4]}  (dark band) {crossings(lum[:, x], bottom)}")
    print("  blobs:", blobs(rgb, alpha, (148, 124, 76), 45))

    _, _, alpha = load("marker")
    print("marker collar column x=350 top/bottom:", edges(alpha, 350), " tip x=400:", edges(alpha, 400))


if __name__ == "__main__":
    main()
