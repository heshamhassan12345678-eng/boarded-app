"""Checks every processed asset must pass.

Run:  RASTER_DIR=... SVG_DIR=... python -m unittest tool/assets/test_assets.py -v
Defaults point at the repo's design/raster and design/tools-traced folders; the art the
app draws (assets/tools, from draw_tools.py) has its own checks in AppToolArt.
"""
from __future__ import annotations

import os
import re
import sys
import unittest
import xml.etree.ElementTree as ET
from collections import deque

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

RASTER_DIR = os.environ.get("RASTER_DIR", os.path.join(ROOT, "design", "raster"))
SVG_DIR = os.environ.get("SVG_DIR", os.path.join(ROOT, "design", "tools-traced"))
APP_ART_DIR = os.path.join(ROOT, "assets", "tools")

# name -> does the art run off the left edge (tools sticking out of the toolbar)?
RASTERS = {
    "pen": True,
    "marker": True,
    "highlighter-yellow": True,
    "eraser": True,
    "ruler": True,
    "calculator": False,
}
# svg name -> raster it is traced from
SVGS = {"pen": "pen", "marker": "marker", "eraser": "eraser", "ruler": "ruler"}
TINTABLE = {"pen", "marker"}


def load_rgba(name: str) -> np.ndarray:
    with Image.open(os.path.join(RASTER_DIR, name + ".png")) as img:
        return np.asarray(img.convert("RGBA"), dtype=np.float32)


def shift(a: np.ndarray, dy: int, dx: int, fill) -> np.ndarray:
    """out[y, x] = a[y - dy, x - dx]; uncovered cells get `fill`."""
    out = np.full_like(a, fill)
    h, w = a.shape[:2]
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
    return out


def erode(mask: np.ndarray, r: int) -> np.ndarray:
    out = mask.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            out &= shift(mask, dy, dx, False)
    return out


def nearest_interior_colour(rgb: np.ndarray, interior: np.ndarray, iterations: int = 10) -> np.ndarray:
    known = interior.copy()
    col = np.where(known[..., None], rgb, 0.0)
    for _ in range(iterations):
        acc = np.zeros_like(col)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)):
            k = shift(known, dy, dx, False)
            acc += np.where(k[..., None], shift(col, dy, dx, 0.0), 0.0)
            cnt += k
        new = (~known) & (cnt > 0)
        col[new] = acc[new] / cnt[new][:, None]
        known |= new
    return col


def components(mask: np.ndarray) -> list[int]:
    """Sizes of 8-connected components, largest first."""
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    sizes = []
    ys, xs = np.nonzero(mask)
    for y0, x0 in zip(ys.tolist(), xs.tolist()):
        if seen[y0, x0]:
            continue
        seen[y0, x0] = True
        q = deque([(y0, x0)])
        n = 0
        while q:
            y, x = q.popleft()
            n += 1
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < h and 0 <= xx < w and mask[yy, xx] and not seen[yy, xx]:
                        seen[yy, xx] = True
                        q.append((yy, xx))
        sizes.append(n)
    return sorted(sizes, reverse=True)


class RasterAssets(unittest.TestCase):
    def test_background_is_transparent(self):
        for name, flush_left in RASTERS.items():
            with self.subTest(name):
                a = load_rgba(name)[..., 3]
                corners = [a[0, -1], a[-1, -1]] + ([] if flush_left else [a[0, 0], a[-1, 0]])
                self.assertTrue(all(c == 0 for c in corners), f"corners not transparent: {corners}")

    def test_no_background_fringe(self):
        """Semi-transparent edge pixels must carry the object's colour, not a blend with the old background."""
        for name in RASTERS:
            with self.subTest(name):
                img = load_rgba(name)
                rgb, a = img[..., :3], img[..., 3] / 255.0
                interior = erode(a >= 0.999, 2)
                ref = nearest_interior_colour(rgb, interior)
                semi = (a > 0.1) & (a < 0.9)
                self.assertGreater(semi.sum(), 50, "edges are not anti-aliased")
                d = np.sqrt(((rgb[semi] - ref[semi]) ** 2).sum(axis=1))
                self.assertLess(d.mean(), 20, f"mean fringe {d.mean():.1f}")
                self.assertLess(np.percentile(d, 95), 60, f"p95 fringe {np.percentile(d, 95):.1f}")

    def test_single_clean_shape(self):
        """One object, no specks or stray lines left from the screenshot."""
        for name in RASTERS:
            with self.subTest(name):
                a = load_rgba(name)[..., 3]
                sizes = components(a > 0.05 * 255)
                stray = sum(sizes[1:])
                self.assertLessEqual(stray, 0.0005 * sizes[0], f"stray pixels: {sizes[1:10]}")

    def test_tight_crop(self):
        """Exactly PAD px of empty margin around the outermost pixel, and the visible
        shape within PAD + EDGE + 1 px of each edge (anti-aliasing is at most EDGE px)."""
        from build_assets import EDGE, PAD
        for name, flush_left in RASTERS.items():
            with self.subTest(name):
                a = load_rgba(name)[..., 3]
                h, w = a.shape
                ys, xs = np.nonzero(a > 0)
                self.assertEqual((ys.min(), h - 1 - ys.max(), w - 1 - xs.max()), (PAD, PAD, PAD), "margin")
                vy, vx = np.nonzero(a > 0.5 * 255)
                limit = PAD + EDGE + 1
                self.assertLessEqual(max(vy.min(), h - 1 - vy.max(), w - 1 - vx.max()), limit, "visible shape too far in")
                if flush_left:
                    self.assertEqual(xs.min(), 0)
                    rows = a[:, 3] > 0.5 * 255
                    self.assertGreaterEqual((a[rows, 0] > 0.5 * 255).mean(), 0.95, "gap at the cut-off left edge")
                else:
                    self.assertEqual(xs.min(), PAD, "margin")
                    self.assertLessEqual(vx.min(), limit, "visible shape too far in")

    def test_keeps_source_resolution(self):
        """Masters stay at the lossless source's native size: >= 400 px wide covers a 64 px icon at 3x with headroom."""
        for name in RASTERS:
            with self.subTest(name):
                with Image.open(os.path.join(RASTER_DIR, name + ".png")) as img:
                    self.assertGreaterEqual(img.width, 400)
                    self.assertGreaterEqual(img.height, 200)


class SvgAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import svgrender
        cls.svg = {}
        for n in SVGS:
            with open(os.path.join(SVG_DIR, n + ".svg"), encoding="utf-8") as f:
                cls.svg[n] = f.read()
        cls.ref = {n: load_rgba(r) for n, r in SVGS.items()}
        items = [(cls.svg[n], cls.ref[n].shape[1], cls.ref[n].shape[0]) for n in SVGS]
        tinted = [(cls.tint(cls.svg[n]), cls.ref[n].shape[1], cls.ref[n].shape[0]) for n in TINTABLE]
        out = svgrender.render_rgba(items + tinted)
        cls.rendered = dict(zip(SVGS, out[:len(SVGS)]))
        cls.rendered_tinted = dict(zip(TINTABLE, out[len(SVGS):]))

    @staticmethod
    def tint(svg: str) -> str:
        style = '<style>[id^="tint"],[id^="tint"] *{fill:#ff0000 !important}</style>'
        return re.sub(r"(<svg[^>]*>)", r"\1" + style, svg, count=1)

    def test_structure(self):
        for name, text in self.svg.items():
            with self.subTest(name):
                root = ET.fromstring(text)
                self.assertTrue(root.get("viewBox"), "missing viewBox")
                self.assertNotIn("href", text, "external references")
                ids = [e.get("id") for e in root.iter() if e.get("id")]
                if name in TINTABLE:
                    self.assertTrue(any(i.startswith("tint") for i in ids), "no tint element")

    def test_silhouette_matches_source(self):
        for name in SVGS:
            with self.subTest(name):
                _, alpha = self.rendered[name]
                ref_a = self.ref[name][..., 3] / 255.0
                a, b = alpha > 0.5, ref_a > 0.5
                iou = (a & b).sum() / (a | b).sum()
                self.assertGreaterEqual(iou, 0.97, f"IoU {iou:.4f}")

    def test_colours_match_source(self):
        for name in SVGS:
            with self.subTest(name):
                rgb, alpha = self.rendered[name]
                ref = self.ref[name]
                both = erode((alpha > 0.99) & (ref[..., 3] > 254), 2)
                err = np.sqrt(((rgb[both] - ref[..., :3][both]) ** 2).sum(axis=1))
                self.assertLess(err.mean(), 12, f"mean colour error {err.mean():.1f}")
                self.assertLess(np.percentile(err, 90), 30, f"p90 colour error {np.percentile(err, 90):.1f}")

    def test_tint_recolours_without_changing_shape(self):
        for name in TINTABLE:
            with self.subTest(name):
                rgb0, a0 = self.rendered[name]
                rgb1, a1 = self.rendered_tinted[name]
                self.assertLess(np.abs(a0 - a1).max(), 0.02, "tinting changed the shape")
                opaque = a0 > 0.99
                changed = (np.abs(rgb0 - rgb1).sum(axis=2) > 60) & opaque
                self.assertGreater(changed.sum() / opaque.sum(), 0.03, "tint changes almost nothing")


class AppToolArt(unittest.TestCase):
    """The smoother toolbar art the app draws (draw_tools.py)."""

    @classmethod
    def setUpClass(cls):
        import draw_tools
        import svgrender
        cls.make = draw_tools.TOOLS
        cls.svg, cls.size = {}, {}
        for n in cls.make:
            with open(os.path.join(APP_ART_DIR, n + ".svg"), encoding="utf-8") as f:
                cls.svg[n] = f.read()
            box = ET.fromstring(cls.svg[n]).get("viewBox").split()
            cls.size[n] = (int(float(box[2])), int(float(box[3])))
        names = list(cls.make)
        tinted = [n for n in names if n in TINTABLE]
        out = svgrender.render_rgba(
            [(cls.svg[n], *cls.size[n]) for n in names]
            + [(SvgAssets.tint(cls.svg[n]), *cls.size[n]) for n in tinted]
        )
        cls.rendered = dict(zip(names, out[:len(names)]))
        cls.rendered_tinted = dict(zip(tinted, out[len(names):]))

    def test_files_are_what_the_script_draws(self):
        for name, make in self.make.items():
            with self.subTest(name):
                self.assertEqual(self.svg[name], make(), "run python tool/assets/draw_tools.py")

    def test_structure(self):
        for name, text in self.svg.items():
            with self.subTest(name):
                root = ET.fromstring(text)
                self.assertEqual(self.size[name][0], draw_tools_width(), "every tool is the same width")
                self.assertNotIn("href", text, "external references")
                ids = [e.get("id") for e in root.iter() if e.get("id")]
                self.assertEqual(any(i.startswith("tint") for i in ids), name in TINTABLE)

    def test_comes_out_of_the_left_edge(self):
        for name, (_, alpha) in self.rendered.items():
            with self.subTest(name):
                h = alpha.shape[0]
                left = alpha[:, 0] > 0.99
                self.assertGreater(left.sum(), 0.5 * h, "the left edge is cut flat, as if behind the bar")
                self.assertLess(alpha[:, -1].max(), 0.01, "room on the right")
                self.assertLess(max(alpha[0].max(), alpha[-1].max()), 0.01, "room above and below")

    def test_round_not_flat(self):
        # Light along the top and shade along the bottom: the middle column of the
        # body is lighter near the top than near the bottom.
        for name, (rgb, alpha) in self.rendered.items():
            with self.subTest(name):
                col = 20
                rows = np.nonzero(alpha[:, col] > 0.99)[0]
                top, bottom = rows.min(), rows.max()
                upper = rgb[top + (bottom - top) // 4, col].sum()
                lower = rgb[bottom - 2, col].sum()
                self.assertGreater(upper, lower + 20, f"top {upper:.0f} vs bottom {lower:.0f}")

    def test_tint_recolours_without_changing_shape(self):
        for name, (rgb1, a1) in self.rendered_tinted.items():
            with self.subTest(name):
                rgb0, a0 = self.rendered[name]
                self.assertLess(np.abs(a0 - a1).max(), 0.02, "tinting changed the shape")
                opaque = a0 > 0.99
                changed = (np.abs(rgb0 - rgb1).sum(axis=2) > 60) & opaque
                self.assertGreater(changed.sum() / opaque.sum(), 0.03, "tint changes almost nothing")


def draw_tools_width() -> int:
    import draw_tools
    return draw_tools.WIDTH


if __name__ == "__main__":
    unittest.main()
