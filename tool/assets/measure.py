"""Measure the tool cut-outs in design/raster so the SVGs can be drawn to match.

    python tool/assets/measure.py pen|marker|eraser|ruler

Prints: silhouette top/bottom edge per column (sub-pixel), colour clusters with
their bounding boxes, and per-row/column runs of a chosen cluster.
"""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
K = {"pen": 4, "marker": 4, "eraser": 7, "ruler": 2}


def load(name: str):
    a = np.asarray(Image.open(os.path.join(ROOT, "design", "raster", name + ".png")).convert("RGBA"), dtype=np.float64)
    return a[..., :3], a[..., 3] / 255.0


def edges(alpha: np.ndarray, x: int) -> tuple[float, float] | None:
    """Sub-pixel top and bottom of the silhouette in column x (where alpha crosses 0.5)."""
    col = alpha[:, x]
    idx = np.nonzero(col > 0.5)[0]
    if not len(idx):
        return None
    t, b = idx[0], idx[-1]
    top = t - (col[t] - 0.5) / max(col[t] - col[t - 1], 1e-6) + 0.5 if t > 0 else 0.0
    bot = b + (col[b] - 0.5) / max(col[b] - col[b + 1], 1e-6) + 0.5 if b + 1 < len(col) else float(len(col))
    return float(top), float(bot)


def kmeans(px: np.ndarray, k: int, iters: int = 30) -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(0)
    centers = px[rng.choice(len(px), k, replace=False)]
    for _ in range(iters):
        lab = np.argmin(((px[:, None] - centers[None]) ** 2).sum(-1), axis=1)
        centers = np.array([px[lab == i].mean(0) if (lab == i).any() else centers[i] for i in range(k)])
    return centers, lab


def main(name: str) -> None:
    rgb, a = load(name)
    h, w = a.shape
    print(f"{name}: {w}x{h}")
    step = max(1, w // 40)
    print("column: top..bottom")
    for x in list(range(0, w, step)) + [w - 6, w - 5]:
        e = edges(a, x)
        if e:
            print(f"  x={x:4d}: {e[0]:7.2f} .. {e[1]:7.2f}")
    solid = a > 0.999
    centers, lab = kmeans(rgb[solid], K[name])
    full = np.full(a.shape, -1)
    full[solid] = lab
    print("colour clusters:")
    for i, c in enumerate(centers):
        ys, xs = np.nonzero(full == i)
        print(f"  {i}: #{int(c[0]):02X}{int(c[1]):02X}{int(c[2]):02X} n={len(ys):6d} bbox x {xs.min()}..{xs.max()} y {ys.min()}..{ys.max()}")
    np.save(os.path.join(os.environ.get("TMPDIR", "/tmp"), f"{name}_clusters.npy"), full)


if __name__ == "__main__":
    main(sys.argv[1])
