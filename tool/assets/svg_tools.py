"""Write design/tools-traced/{pen,marker,eraser,ruler}.svg: faithful traces of the original art.

The app draws its own smoother versions (draw_tools.py -> assets/tools/).

    python tool/assets/svg_tools.py

Every number comes from measure.py / fit_shapes.py on design/raster (coordinates are
the raster's pixels, so the SVG lines up with it 1:1). test_assets.py checks the
result against the rasters.

Tinting: elements whose id starts with "tint" take the colour the user picks.
  pen:    tint-stripe, tint-cap                -> the chosen colour
  marker: tint-body                            -> the chosen colour
          tint-highlight / tint-collar / tint-tip -> chosen colour x 1.064 / x 0.93 / x 1.08
The shading factors were measured on the white and the yellow marker art.
The fill written in the file is the untinted (white tool) look.
"""
from __future__ import annotations

import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "design", "tools-traced")


def svg(name: str, w: int, h: int, body: str, note: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">\n'
        f"  <!-- Boarded {name}. {note} -->\n{body}</svg>\n"
    )


def tick(cx: float, w: float, y0: float, y1: float) -> str:
    r = w / 2
    return f'    <rect x="{cx - r:.2f}" y="{y0:.2f}" width="{w:.2f}" height="{y1 - y0:.2f}" rx="{r:.2f}"/>\n'


def pen() -> str:
    body = (
        # body with the cone; runs on to x=326.18 where the grey shaft colour starts
        '  <path fill="#EAEAEC" d="M0 8.06H149C219.39 8.06 309.37 96.72 323.5 108.03H326.4V149.95H323.5'
        'C267.32 194.9 193.97 247.38 149 247.38H0Z"/>\n'
        '  <rect id="tint-stripe" fill="#FEFEFE" x="107.23" y="8.06" width="41.63" height="239.32"/>\n'
        '  <rect fill="#808080" x="326.18" y="108.03" width="103.5" height="41.92"/>\n'
        '  <path id="tint-cap" fill="#FEFEFE" d="M429.4 108.03H430.4C472.72 108.03 475.9 109.47 475.9 128.53V135.45'
        'C475.9 146.33 464.28 149.95 429.4 149.95Z"/>\n'
    )
    return svg("pen", 483, 255, body, "tint-stripe and tint-cap take the chosen pen colour.")


def marker() -> str:
    top = "M0 7.95H86C115.25 7.95 151.03 70.75 182 70.75H319.75A22.25 23.25 0 0 1 342 94"
    body = (
        f'  <path id="tint-body" fill="#ECECEE" d="{top}V191.26A22.75 25 0 0 1 319.25 216.26H182'
        'C150.01 216.26 109.42 278.19 86 278.19H0Z"/>\n'
        f'  <path id="tint-highlight" fill="#FBFBFC" d="{top}V119.12H176C139.85 119.12 108.1 59.69 84 59.69H0Z"/>\n'
        '  <rect id="tint-collar" fill="#DDDDDF" x="341.79" y="102.2" width="16.69" height="82.99"/>\n'
        '  <path id="tint-tip" fill="#FEFDFD" d="M358.28 102.2H437.13L464.55 171.23Q470.09 185.19 455.09 185.19H358.28Z"/>\n'
    )
    return svg("marker", 472, 286, body,
               "tint-body takes the chosen colour; tint-highlight, tint-collar and tint-tip take it x1.064, x0.93 and x1.08.")


def eraser() -> str:
    t, b, split = 7.82, 204.35, 78.71
    dots = "".join(f'    <circle cx="{x}" cy="{y}" r="9.2"/>\n' for x, y in
                   [(119.97, 41.5), (119.94, 115.66), (119.94, 171.5), (270.95, 41.5), (270.9, 115.64), (270.92, 171.42)])
    dashes = "".join(f'    <rect x="162.8" y="{cy - 8.1:.2f}" width="66.6" height="16.2" rx="8.1"/>\n'
                     for cy in (41.38, 79.4, 116.0, 170.96))
    body = (
        f'  <rect fill="#FEC940" x="0" y="{t}" width="79.75" height="{b - t:.2f}"/>\n'
        f'  <rect fill="#FED862" x="0" y="{t}" width="79.75" height="{split - t:.2f}"/>\n'
        f'  <rect fill="#CBB072" x="79.75" y="{t}" width="{312.2 - 79.75:.2f}" height="{b - t:.2f}"/>\n'
        f'  <rect fill="#E5CD9B" x="79.75" y="{t}" width="{312.2 - 79.75:.2f}" height="{split - t:.2f}"/>\n'
        '  <path fill="#FD5A5B" d="M312.2 7.82H360.8C425.96 7.82 439.3 21.34 439.3 87.32V126.85'
        'C439.3 190.4 425.35 204.35 361.8 204.35H312.2Z"/>\n'
        f'  <g fill="#947C4C">\n{dots}{dashes}  </g>\n'
    )
    return svg("eraser", 444, 212, body, "Fixed colours.")


def ruler() -> str:
    short, long_ = (185.3, 245.4), (135.5, 245.4)
    ticks = [(35.68, 20.86, short), (105.32, 23.91, long_), (167.34, 19.81, short), (225.98, 20.13, short),
             (285.56, 23.1, long_), (345.96, 19.87, short), (404.0, 19.89, short), (461.7, 22.99, long_),
             (518.9, 19.59, short), (574.3, 19.24, short), (630.7, 22.85, long_)]
    body = (
        '  <path fill="#FED449" d="M0 7.95H592.05C653.55 7.95 674.05 30.83 674.05 99.45V170.56'
        'C674.05 257.49 669.7 262.06 587.05 262.06H0Z"/>\n'
        '  <g fill="#9A7834">\n' + "".join(tick(cx, w, y0, y1) for cx, w, (y0, y1) in ticks) + "  </g>\n"
    )
    return svg("ruler", 682, 270, body, "Fixed colours.")


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, make in (("pen", pen), ("marker", marker), ("eraser", eraser), ("ruler", ruler)):
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8") as f:
            f.write(make())
        print("svg", name)


if __name__ == "__main__":
    main()
