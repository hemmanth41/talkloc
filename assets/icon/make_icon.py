"""App icon built from the user's pencil sketch.

Solid cream letter H on deep green. Everything from the sketch sits INSIDE the
letter body: ring (top-left stem) -> dotted trail down -> signal node with
sound waves at the crossbar -> dotted line across the crossbar -> pin with
sound waves in the lower-right stem.
"""
import math
import pathlib

BG = "#0A4F45"      # deep green background and dark details
CREAM = "#FBFAF7"   # the letter H
ORANGE = "#E4571A"  # pin, waves, nodes (strong enough on cream)

# --- letter geometry on a 1024 canvas ---------------------------------------
L, R, T, B = 297, 727, 262, 762
STEM = 150
BAR_T, BAR_B = 478, 578
BAR_MID = (BAR_T + BAR_B) // 2          # 528
LEFT_X = L + STEM // 2                  # 372, centre line of the left stem
RIGHT_X = R - STEM // 2                 # 652, centre line of the right stem


def arc(cx, cy, r, a0, a1):
    """Arc from angle a0 to a1 (degrees, anticlockwise from +x, y up),
    drawn clockwise on screen."""
    x0 = cx + r * math.cos(math.radians(a0))
    y0 = cy - r * math.sin(math.radians(a0))
    x1 = cx + r * math.cos(math.radians(a1))
    y1 = cy - r * math.sin(math.radians(a1))
    return f"M {x0:.1f} {y0:.1f} A {r} {r} 0 0 1 {x1:.1f} {y1:.1f}"


def glyph():
    g = []

    # the H itself
    g.append(f'<rect x="{L}" y="{T}" width="{STEM}" height="{B-T}" rx="18" fill="{CREAM}"/>')
    g.append(f'<rect x="{R-STEM}" y="{T}" width="{STEM}" height="{B-T}" rx="18" fill="{CREAM}"/>')
    g.append(f'<rect x="{L+STEM-10}" y="{BAR_T}" width="{R-L-2*STEM+20}" height="{BAR_B-BAR_T}" fill="{CREAM}"/>')

    # 1. ring with dot, top of the left stem
    ring_y = 345
    g.append(f'<circle cx="{LEFT_X}" cy="{ring_y}" r="34" fill="none" stroke="{BG}" stroke-width="13"/>')
    g.append(f'<circle cx="{LEFT_X}" cy="{ring_y}" r="10" fill="{ORANGE}"/>')

    # 2. dotted trail down the left stem
    for y in (412, 440, 468, 496):
        g.append(f'<circle cx="{LEFT_X}" cy="{y}" r="7" fill="{BG}"/>')

    # 3. signal node at the crossbar, with a fan of sound waves pointing right
    g.append(f'<circle cx="{LEFT_X}" cy="{BAR_MID}" r="13" fill="{ORANGE}"/>')
    for r, half in ((40, 34), (66, 30), (92, 24)):
        g.append(
            f'<path d="{arc(LEFT_X, BAR_MID, r, half, -half)}" fill="none" '
            f'stroke="{ORANGE}" stroke-width="12" stroke-linecap="round"/>'
        )

    # 4. dotted line across the crossbar and into the right stem
    for x in (502, 532, 562, 592, 622, RIGHT_X):
        g.append(f'<circle cx="{x}" cy="{BAR_MID}" r="7" fill="{BG}"/>')

    # 5. pin in the lower part of the right stem, waves rising above it
    cy = 676
    for r in (50, 76, 102):
        g.append(
            f'<path d="{arc(RIGHT_X, cy, r, 90 + 34, 90 - 34)}" fill="none" '
            f'stroke="{ORANGE}" stroke-width="12" stroke-linecap="round"/>'
        )
    r = 30
    tip = cy + 70
    g.append(
        f'<path d="M {RIGHT_X} {tip} C {RIGHT_X-18} {tip-26} {RIGHT_X-r} {cy+12} {RIGHT_X-r} {cy} '
        f'A {r} {r} 0 1 1 {RIGHT_X+r} {cy} C {RIGHT_X+r} {cy+12} {RIGHT_X+18} {tip-26} {RIGHT_X} {tip} Z" '
        f'fill="{ORANGE}"/>'
    )
    g.append(f'<circle cx="{RIGHT_X}" cy="{cy}" r="11" fill="{CREAM}"/>')
    return "\n    ".join(g)


def svg(background, scale):
    bg = f'<rect width="1024" height="1024" fill="{BG}"/>' if background else ""
    t = f"translate(512 512) scale({scale}) translate(-512 -512)"
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f"  {bg}\n  <g transform=\"{t}\">\n    {glyph()}\n  </g>\n</svg>\n"
    )


out = pathlib.Path(".")
(out / "icon_foreground.svg").write_text(svg(False, 0.95))  # adaptive layer, transparent
(out / "icon_full.svg").write_text(svg(True, 1.15))         # full square icon
print("written")
