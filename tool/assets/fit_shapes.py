"""Fit the curved parts of the tool art (corners as elliptical arcs, sweeps as cubic Béziers).

    python tool/assets/fit_shapes.py

Prints the parameters used in svg_tools.py. Points come from sub-pixel 50% alpha
crossings of design/raster/*.png, so the fit sees the edge in every direction.
"""
from __future__ import annotations

import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def alpha(name: str) -> np.ndarray:
    a = np.asarray(Image.open(os.path.join(ROOT, "design", "raster", name + ".png")).convert("RGBA"), dtype=np.float64)
    return a[..., 3] / 255.0


def crossings(a: np.ndarray, box: tuple[float, float, float, float]) -> np.ndarray:
    """Sub-pixel points where alpha crosses 0.5, inside box (x0, y0, x1, y1), pixel centres at +0.5."""
    pts = []
    h = a[:, :-1] - 0.5
    hh = a[:, 1:] - 0.5
    ys, xs = np.nonzero(h * hh < 0)
    t = (0.5 - a[ys, xs]) / (a[ys, xs + 1] - a[ys, xs])
    pts.append(np.stack([xs + 0.5 + t, ys + 0.5], 1))
    v = a[:-1] - 0.5
    vv = a[1:] - 0.5
    ys, xs = np.nonzero(v * vv < 0)
    t = (0.5 - a[ys, xs]) / (a[ys + 1, xs] - a[ys, xs])
    pts.append(np.stack([xs + 0.5, ys + 0.5 + t], 1))
    p = np.concatenate(pts)
    x0, y0, x1, y1 = box
    return p[(p[:, 0] >= x0) & (p[:, 0] <= x1) & (p[:, 1] >= y0) & (p[:, 1] <= y1)]


def polyline_dist(pts: np.ndarray, curve: np.ndarray) -> np.ndarray:
    return np.sqrt(((pts[:, None, :] - curve[None]) ** 2).sum(2)).min(1)


def corner_curve(cx, cy, rx, ry, quadrant, lead=30.0):
    """Edge around one rounded corner: straight lead-in, quarter ellipse, straight lead-out."""
    th = np.linspace(0, np.pi / 2, 120)
    sx, sy = {"tr": (1, -1), "br": (1, 1), "tl": (-1, -1), "bl": (-1, 1)}[quadrant]
    arc = np.stack([cx + sx * rx * np.sin(th), cy + sy * ry * np.cos(th)], 1)  # from the top/bottom line to the side
    a0, a1 = arc[0], arc[-1]
    lead_in = np.stack([np.linspace(a0[0] - sx * lead, a0[0], 40), np.full(40, a0[1])], 1)
    lead_out = np.stack([np.full(40, a1[0]), np.linspace(a1[1], a1[1] - sy * lead, 40)], 1)
    return np.concatenate([lead_in, arc, lead_out])


def fit_corner(pts, edge_y, edge_x, quadrant, rmax=70.0):
    """Corner between the horizontal line y=edge_y and vertical line x=edge_x. Returns (rx, ry, mean error)."""
    best = None
    sx, sy = {"tr": (1, -1), "br": (1, 1), "tl": (-1, -1), "bl": (-1, 1)}[quadrant]
    for step, span in ((2.0, None), (0.25, 3.0)):
        rxs = np.arange(1.0, rmax, step) if span is None else np.arange(max(1, best[0] - span), best[0] + span, step)
        rys = np.arange(1.0, rmax, step) if span is None else np.arange(max(1, best[1] - span), best[1] + span, step)
        for rx in rxs:
            for ry in rys:
                c = corner_curve(edge_x - sx * rx, edge_y - sy * ry, rx, ry, quadrant)
                e = polyline_dist(pts, c).mean()
                if best is None or e < best[2]:
                    best = (rx, ry, e)
    return best


def bezier(p0, p1, p2, p3, n=300):
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3


def fit_sweep(pts, p0, p3, d0, d3, lead0=None, lead3=None):
    """Cubic from p0 (tangent d0) to p3 (tangent d3); searches the two handle lengths.
    lead0/lead3 append straight segments so points on the adjoining edges are explained."""
    p0, p3, d0, d3 = map(np.asarray, (p0, p3, d0, d3))
    d0 = d0 / np.hypot(*d0)
    d3 = d3 / np.hypot(*d3)
    span = np.hypot(*(p3 - p0))
    extra = []
    if lead0 is not None:
        extra.append(np.linspace(np.asarray(lead0), p0, 30))
    if lead3 is not None:
        extra.append(np.linspace(p3, np.asarray(lead3), 30))
    best = None
    for step, rng in ((0.04, None), (0.005, 0.05)):
        grid = np.arange(0.02, 1.3, step) if rng is None else None
        a_vals = grid if rng is None else np.arange(best[1] - rng, best[1] + rng, step)
        b_vals = grid if rng is None else np.arange(best[2] - rng, best[2] + rng, step)
        for a in a_vals:
            for b in b_vals:
                c = bezier(p0, p0 + a * span * d0, p3 - b * span * d3, p3)
                e = polyline_dist(pts, np.concatenate([c] + extra)).mean()
                if best is None or e < best[0]:
                    best = (e, a, b)
    e, a, b = best
    return {"p1": (p0 + a * span * d0).round(2).tolist(), "p2": (p3 - b * span * d3).round(2).tolist(), "err": round(e, 3)}


def bezier_corner(edge_y, edge_x, rx, ry, k, quadrant, lead=30.0):
    """Corner drawn as one cubic: k=0.552 is circular, smaller k is a softer 'squircle' entry."""
    sx, sy = {"tr": (1, -1), "br": (1, 1)}[quadrant]
    p0 = np.array([edge_x - sx * rx, edge_y])
    p3 = np.array([edge_x, edge_y - sy * ry])
    p1 = p0 + np.array([sx * k * rx, 0])
    p2 = p3 + np.array([0, sy * k * ry])
    c = bezier(p0, p1, p2, p3, 200)
    lead_in = np.stack([np.linspace(p0[0] - sx * lead, p0[0], 30), np.full(30, p0[1])], 1)
    lead_out = np.stack([np.full(30, p3[0]), np.linspace(p3[1], p3[1] - sy * lead, 30)], 1)
    return np.concatenate([lead_in, c, lead_out])


def fit_bezier_corner(pts, edge_y, edge_x, quadrant, rmax=90.0):
    best = None
    for step_r, step_k, span in ((3.0, 0.05, None), (0.5, 0.01, (4.0, 0.06))):
        if span is None:
            rxs = rys = np.arange(4.0, rmax, step_r)
            ks = np.arange(0.2, 1.0, step_k)
        else:
            rxs = np.arange(best[0] - span[0], best[0] + span[0], step_r)
            rys = np.arange(best[1] - span[0], best[1] + span[0], step_r)
            ks = np.arange(best[2] - span[1], best[2] + span[1], step_k)
        for rx in rxs:
            for ry in rys:
                for k in ks:
                    e = polyline_dist(pts, bezier_corner(edge_y, edge_x, rx, ry, k, quadrant)).mean()
                    if best is None or e < best[3]:
                        best = (round(float(rx), 2), round(float(ry), 2), round(float(k), 3), round(float(e), 3))
    return best


def colour_crossings(name, box, lum_split):
    """Points where luminance crosses lum_split inside the solid part of the cut-out."""
    a = np.asarray(Image.open(os.path.join(ROOT, "design", "raster", name + ".png")).convert("RGBA"), dtype=np.float64)
    lum = a[..., :3].mean(2)
    solid = a[..., 3] > 254
    lum = np.where(solid, lum, np.nan)
    f = (lum - lum_split)
    pts = []
    ys, xs = np.nonzero((f[:-1] * f[1:]) < 0)
    t = -f[ys, xs] / (f[ys + 1, xs] - f[ys, xs])
    pts.append(np.stack([xs + 0.5, ys + 0.5 + t], 1))
    p = np.concatenate(pts)
    x0, y0, x1, y1 = box
    return p[(p[:, 0] >= x0) & (p[:, 0] <= x1) & (p[:, 1] >= y0) & (p[:, 1] <= y1)]


def fit_line(pts):
    """x = a + b*y least squares."""
    b, a = np.polyfit(pts[:, 1], pts[:, 0], 1)
    return round(float(a), 3), round(float(b), 5)


def channel_crossings_x(name, box, channel, split):
    """Median x where a colour channel crosses `split` along rows (vertical colour boundaries)."""
    a = np.asarray(Image.open(os.path.join(ROOT, "design", "raster", name + ".png")).convert("RGBA"), dtype=np.float64)
    c = np.where(a[..., 3] > 254, a[..., channel], np.nan) - split
    ys, xs = np.nonzero(c[:, :-1] * c[:, 1:] < 0)
    t = -c[ys, xs] / (c[ys, xs + 1] - c[ys, xs])
    x = xs + 0.5 + t
    x0, y0, x1, y1 = box
    m = (x >= x0) & (x <= x1) & (ys >= y0) & (ys <= y1)
    return round(float(np.median(x[m])), 2)


def main() -> None:
    pen = alpha("pen")
    top, bot, shaft_t, shaft_b, cap_r = 8.06, 247.38, 108.03, 149.95, 475.9
    print("pen")
    print("  cone top   ", fit_sweep(crossings(pen, (120, 4, 323, 107)), (149.0, top), (323.5, shaft_t), (1, 0), (1, 0.8), lead0=(110, top)))
    print("  cone bottom", fit_sweep(crossings(pen, (120, 151, 323, 251)), (149.0, bot), (323.5, shaft_b), (1, 0), (1, -0.8), lead0=(110, bot)))
    print("  cap top-right    bezier (rx, ry, k, err)", fit_bezier_corner(crossings(pen, (430, 100, 480, 130)), shaft_t, cap_r, "tr", 46))
    print("  cap bottom-right bezier (rx, ry, k, err)", fit_bezier_corner(crossings(pen, (430, 128, 480, 158)), shaft_b, cap_r, "br", 46))
    print("  stripe x", channel_crossings_x("pen", (90, 20, 125, 230), 0, 244), "..", channel_crossings_x("pen", (130, 20, 160, 230), 0, 244))
    print("  shaft x", channel_crossings_x("pen", (315, 112, 335, 146), 0, 180), "..", channel_crossings_x("pen", (420, 112, 440, 146), 0, 191))

    er = alpha("eraser")
    print("eraser")
    print("  top-right    bezier", fit_bezier_corner(crossings(er, (330, 3, 444, 120)), 7.82, 439.3, "tr"))
    print("  bottom-right bezier", fit_bezier_corner(crossings(er, (330, 95, 444, 210)), 204.32, 439.3, "br"))
    print("  yellow|ferrule x", channel_crossings_x("eraser", (60, 10, 100, 200), 2, 105), " ferrule|red x", channel_crossings_x("eraser", (290, 10, 330, 200), 1, 140))
    band = colour_crossings("eraser", (2, 55, 300, 100), 181)
    print("  two-tone split y (median)", round(float(np.median(band[:, 1])), 2), "n", len(band))

    ru = alpha("ruler")
    print("ruler")
    print("  top-right    bezier", fit_bezier_corner(crossings(ru, (560, 3, 682, 150), ), 7.95, 674.05, "tr"))
    print("  bottom-right bezier", fit_bezier_corner(crossings(ru, (560, 120, 682, 268)), 262.06, 674.05, "br"))

    mk = alpha("marker")
    print("marker")
    print("  shoulder top   ", fit_sweep(crossings(mk, (60, 3, 210, 75)), (86.0, 7.95), (182.0, 70.75), (1, 0), (1, 0), lead0=(50, 7.95), lead3=(220, 70.75)))
    print("  shoulder bottom", fit_sweep(crossings(mk, (60, 212, 210, 283)), (86.0, 278.19), (182.0, 216.26), (1, 0), (1, 0), lead0=(50, 278.19), lead3=(220, 216.26)))
    print("  body end top-right   ", fit_corner(crossings(mk, (300, 66, 342, 104)), 70.75, 342.0, "tr", 45))
    print("  body end bottom-right", fit_corner(crossings(mk, (300, 182, 342, 221)), 216.26, 342.0, "br", 45))
    hl = colour_crossings("marker", (0, 30, 345, 140), 244)
    left = np.median(hl[hl[:, 0] < 80][:, 1]); right = np.median(hl[(hl[:, 0] > 200) & (hl[:, 0] < 320)][:, 1])
    print(f"  highlight flat y: left {left:.2f}, right {right:.2f}")
    print("  highlight sweep", fit_sweep(hl[(hl[:, 0] > 60) & (hl[:, 0] < 220)], (84.0, left), (176.0, right), (1, 0), (1, 0), lead0=(60, left), lead3=(220, right)))
    chisel = crossings(mk, (430, 106, 472, 172))
    a, b = fit_line(chisel)
    print(f"  tip chisel: x = {a} + {b}*y ; top y 102.2 -> x {a + b * 102.2:.2f} ; bottom y 185.17 -> x {a + b * 185.17:.2f}")
    print("  collar x", channel_crossings_x("marker", (330, 110, 350, 175), 0, 229), "..", channel_crossings_x("marker", (350, 110, 365, 175), 0, 240))
    v = np.array([a + b * 185.17, 185.17]); u = np.array([b, 1.0]) / np.hypot(b, 1.0); w = np.array([-1.0, 0.0])
    pts = crossings(mk, (430, 160, 472, 190)); best = None
    for d in np.arange(1, 25, 0.25):
        c = bezier(v - d * u, v - d * u + (2 / 3) * d * u, v + d * w - (2 / 3) * d * w, v + d * w)  # quadratic as cubic
        lead = np.concatenate([np.linspace(v - (d + 30) * u, v - d * u, 30), np.linspace(v + d * w, v + (d + 30) * w, 30)])
        e = polyline_dist(pts, np.concatenate([c, lead])).mean()
        if best is None or e < best[1]:
            best = (round(float(d), 2), round(float(e), 3))
    print("  tip bottom-right rounding d, err", best, "vertex", v.round(2).tolist())


if __name__ == "__main__":
    main()
