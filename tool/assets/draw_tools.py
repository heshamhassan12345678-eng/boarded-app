"""Write the toolbar art the app uses: assets/tools/{pen,marker,eraser,ruler}.svg.

    python tool/assets/draw_tools.py

Redrawn on 2026-12-05 (the owner found the traced art chunky): smooth curves, a
slimmer body, and shading laid over the colours so every tool looks round.
The faithful traces of the original art stay in design/tools-traced/ (svg_tools.py).

Every tool comes out of the toolbar's left edge (x = 0 is cut flat) and is 160
units wide, drawn 44 px wide in the app (52 px when chosen).

Tinting: elements whose id starts with "tint" take the colour the user picks
(lib/tools/tool_tint.dart has the factors):
  pen:    tint-stripe (band), tint-cap (ink tip)  -> the chosen colour
  marker: tint-body -> the chosen colour; tint-collar x0.93; tint-tip x1.08
Shading (white and black at low opacity) is drawn on top and is never tinted,
so it shapes whatever colour is chosen. The fills in the file are the untinted look.
"""
from __future__ import annotations

import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "assets", "tools")

WIDTH = 160
LIGHT = 'fill="#FFFFFF" fill-opacity="{a}"'
DARK = 'fill="#000000" fill-opacity="{a}"'


def svg(name: str, h: int, body: str, note: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH} {h}" width="{WIDTH}" height="{h}">\n'
        f"  <!-- Boarded {name}. {note} -->\n{body}</svg>\n"
    )


def light(a: float) -> str:
    return LIGHT.format(a=a)


def dark(a: float) -> str:
    return DARK.format(a=a)


def pen() -> str:
    # Barrel y 8..48 (11 px), a smooth shoulder into the cone, a metal nib, an ink tip.
    body = (
        '  <path fill="#E8EAED" d="M0 8H86C100 8 110 16 124 21.5V34.5C110 40 100 48 86 48H0Z"/>\n'
        '  <rect id="tint-stripe" fill="#C4C8CE" x="54" y="8" width="15" height="40"/>\n'
        # metal nib and the ink tip
        '  <path fill="#AEB3BA" d="M123 21.2L141 25.4V30.6L123 34.8Z"/>\n'
        f'  <path {light(0.45)} d="M123 21.2L141 25.4V27.2L123 25.6Z"/>\n'
        '  <path id="tint-cap" fill="#5F6368" d="M140 25.2L151.5 27.1C153.5 27.5 153.5 28.5 151.5 28.9L140 30.8Z"/>\n'
        # round: light along the top, shade along the bottom (over the band too)
        f'  <path {light(0.55)} d="M0 12.5H86C95 12.5 102 15 110 18.6L107.5 21.4C100 18.6 93 17 86 17H0Z"/>\n'
        f'  <path {dark(0.16)} d="M0 39H86C98 39 108 35.5 124 31.5V34.5C110 40 100 48 86 48H0Z"/>\n'
    )
    return svg("pen", 56, body, "tint-stripe and tint-cap take the chosen pen colour.")


def marker() -> str:
    # A wide cap end, a smooth shoulder to the barrel, a collar and a chisel tip.
    body = (
        '  <path id="tint-body" fill="#E8EAED" d="M0 6H58C68 6 74 14 82 14H112C115 14 117 16 117 19V45'
        'C117 48 115 50 112 50H82C74 50 68 58 58 58H0Z"/>\n'
        '  <rect id="tint-collar" fill="#C9CCD1" x="116" y="19" width="8" height="26" rx="1.5"/>\n'
        '  <path id="tint-tip" fill="#F8F9FA" d="M123 21H139C140.5 21 141.6 21.8 142.2 23.2L150.6 40'
        'C151.4 41.6 150.4 43 148.6 43H123Z"/>\n'
        # round: light along the top, shade along the bottom; a little shade on the tip's slope
        f'  <path {light(0.5)} d="M0 10H58C66 10 71 18 80 18H112V22.5H80C70 22.5 66 15 58 15H0Z"/>\n'
        f'  <path {dark(0.15)} d="M0 47H58C66 47 70 42 80 42H117V45C117 48 115 50 112 50H82C74 50 68 58 58 58H0Z"/>\n'
        f'  <path {dark(0.12)} d="M123 35H148.1L150.6 40C151.4 41.6 150.4 43 148.6 43H123Z"/>\n'
    )
    return svg("marker", 64, body,
               "tint-body takes the chosen colour; tint-collar and tint-tip take it x0.93 and x1.08.")


def eraser() -> str:
    # A pink rubber block in a paper sleeve.
    body = (
        '  <path fill="#F28B82" d="M0 9H138C144 9 148 13 148 19V35C148 41 144 45 138 45H0Z"/>\n'
        f'  <path {light(0.35)} d="M140 11.5C144 12.6 146 15.2 146 19V35C146 38.8 144 41.4 140 42.5Z"/>\n'
        '  <path fill="#FDD663" d="M0 6H92C95 6 97 8 97 11V43C97 46 95 48 92 48H0Z"/>\n'
        '  <rect fill="#F29900" fill-opacity="0.55" x="0" y="20" width="97" height="5"/>\n'
        '  <rect fill="#F29900" fill-opacity="0.55" x="0" y="29" width="97" height="5"/>\n'
        # round: light along the top, shade along the bottom
        f'  <path {light(0.45)} d="M0 9.5H92C93.6 9.5 94.5 10.4 94.5 12V14H0Z"/>\n'
        f'  <path {light(0.4)} d="M97 12.5H138C141 12.5 143 13.4 144 15V17H97Z"/>\n'
        f'  <path {dark(0.14)} d="M0 40H97V43C97 46 95 48 92 48H0Z"/>\n'
        f'  <path {dark(0.14)} d="M97 38H148C147.6 42 144 45 138 45H97Z"/>\n'
    )
    return svg("eraser", 54, body, "Fixed colours.")


def ruler() -> str:
    # A yellow ruler with fine ticks along its lower edge, every 4th one long.
    ticks = []
    for i in range(12):
        x = 10 + i * 11.6
        long_ = i % 4 == 1
        y0 = 22 if long_ else 29
        ticks.append(f'    <rect x="{x - 1.4:.1f}" y="{y0}" width="2.8" height="{38 - y0}" rx="1.4"/>\n')
    body = (
        '  <path fill="#FDD663" d="M0 6H146C151 6 154 9 154 14V30C154 35 151 38 146 38H0Z"/>\n'
        f'  <path {light(0.5)} d="M0 9.5H146C148.5 9.5 150.2 10.6 150.6 12.6V14H0Z"/>\n'
        f'  <path {dark(0.10)} d="M0 33H154V30C154 35 151 38 146 38H0Z"/>\n'
        '  <g fill="#9A6A00" fill-opacity="0.75">\n' + "".join(ticks) + "  </g>\n"
    )
    return svg("ruler", 44, body, "Fixed colours.")


TOOLS = {"pen": pen, "marker": marker, "eraser": eraser, "ruler": ruler}


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, make in TOOLS.items():
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8") as f:
            f.write(make())
        print("svg", name)


if __name__ == "__main__":
    main()
