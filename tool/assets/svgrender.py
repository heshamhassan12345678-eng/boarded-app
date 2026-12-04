"""Render SVG files to RGBA arrays with headless Firefox.

Each SVG is drawn once on black and once on white. From the two renders we
recover exact straight alpha and colour:
    alpha = 1 - (white - black) / 255
    rgb   = black / alpha
All SVGs of one call go on a single page, so a call costs two Firefox runs.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import tempfile

import numpy as np
from PIL import Image

PAD = 16


def _shot(items: list[tuple[str, int, int]], bg: str, workdir: str) -> list[np.ndarray]:
    width = max(w for _, w, _ in items) + 2 * PAD
    y = PAD
    boxes = []
    html = [
        "<!DOCTYPE html><html><head><style>"
        f"html,body{{margin:0;padding:0;overflow:hidden;background:{bg}}}"
        "img{position:absolute;display:block}"
        "</style></head><body>"
    ]
    for i, (svg, w, h) in enumerate(items):
        path = os.path.join(workdir, f"item{i}.svg")
        with open(path, "w", encoding="utf-8") as f:
            f.write(svg)
        html.append(f'<img src="file://{path}" style="left:{PAD}px;top:{y}px;width:{w}px;height:{h}px">')
        boxes.append((PAD, y, w, h))
        y += h + PAD
    html.append("</body></html>")
    page = os.path.join(workdir, f"page_{bg.strip('#')}.html")
    with open(page, "w", encoding="utf-8") as f:
        f.write("".join(html))
    out = os.path.join(workdir, f"shot_{bg.strip('#')}.png")
    subprocess.run(
        ["firefox", "--headless", "--screenshot", out, f"--window-size={width},{y}", "file://" + page],
        check=True, capture_output=True, timeout=240,
    )
    shot = np.asarray(Image.open(out).convert("RGB"), dtype=np.float32)
    return [shot[y0:y0 + h, x0:x0 + w] for x0, y0, w, h in boxes]


def render_rgba(items: list[tuple[str, int, int]]) -> list[tuple[np.ndarray, np.ndarray]]:
    """items: (svg_text, width_px, height_px). Returns (rgb float 0..255, alpha 0..1) per item."""
    workdir = tempfile.mkdtemp(prefix="svgrender_", dir=os.environ.get("TMPDIR"))
    try:
        blacks = _shot(items, "#000000", workdir)
        whites = _shot(items, "#ffffff", workdir)
    finally:
        shutil.rmtree(workdir, ignore_errors=True)
    result = []
    for b, w in zip(blacks, whites):
        alpha = np.clip(1.0 - (w - b).mean(axis=2) / 255.0, 0.0, 1.0)
        safe = np.where(alpha > 0.004, alpha, 1.0)[..., None]
        rgb = np.clip(b / safe, 0, 255)
        result.append((rgb, alpha))
    return result
