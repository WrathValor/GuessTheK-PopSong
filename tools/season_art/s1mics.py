# S1 DEBUT title mics (board 140c): the board's mic SVG drawn at 8x and scaled down.
# python s1mics.py <outdir>  ->  MicS1{Normal,Gold,Rainbow,VIP}.png (96x120, mic in a 48x60 box)
import sys, pathlib
from PIL import Image, ImageDraw

INK = "#1E1B2E"
LOOKS = {"Normal": ("#FF9EC4", "#FFE07A"), "Gold": ("#FF9EC4", "#FFF6D6"),
         "Rainbow": ("#B9A6FF", "#FFE07A"), "VIP": ("#B9A6FF", "#FF9EC4")}
U = 2 * 8  # px per SVG unit while drawing (final 2 px/unit)
OX = 4     # the 40-wide viewBox centred in 48

def p(x, y):
    return ((x + OX) * U, y * U)

def draw(body, head):
    im = Image.new("RGBA", (48 * U, 60 * U), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    sw = 4 * U
    # body (trapezoid, round-joined ink outline)
    pts = [p(14, 26), p(26, 26), p(23, 56), p(17, 56)]
    d.polygon(pts, fill=body)
    d.line(pts + [pts[0]], fill=INK, width=sw, joint="curve")
    for q in pts:
        d.ellipse((q[0] - sw / 2, q[1] - sw / 2, q[0] + sw / 2, q[1] + sw / 2), fill=INK)
    # band
    d.rounded_rectangle((*p(12, 25), *p(28, 31)), radius=2 * U, fill=INK)
    # head
    c, r = p(20, 15), 12 * U
    d.ellipse((c[0] - r - sw / 2, c[1] - r - sw / 2, c[0] + r + sw / 2, c[1] + r + sw / 2), fill=INK)
    d.ellipse((c[0] - r + sw / 2, c[1] - r + sw / 2, c[0] + r - sw / 2, c[1] + r - sw / 2), fill=head)
    # grill (clipped to the head's inside)
    grill = Image.new("RGBA", im.size, (0, 0, 0, 0))
    g = ImageDraw.Draw(grill)
    lw = 2 * U
    for a, b in [((14, 9), (14, 21)), ((20, 6), (20, 24)), ((26, 9), (26, 21)), ((10, 15), (30, 15))]:
        g.line([p(*a), p(*b)], fill=INK, width=lw)
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).ellipse((c[0] - r, c[1] - r, c[0] + r, c[1] + r), fill=255)
    im.paste(grill, (0, 0), Image.composite(grill, Image.new("RGBA", im.size), mask).split()[3])
    # shine dot
    s, sr = p(15, 10), 2.5 * U
    d.ellipse((s[0] - sr, s[1] - sr, s[0] + sr, s[1] + sr), fill="#FFFFFF")
    return im.resize((96, 120), Image.LANCZOS)

out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
for name, (body, head) in LOOKS.items():
    draw(body, head).save(out / f"MicS1{name}.png")
print("ok")
