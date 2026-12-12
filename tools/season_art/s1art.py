# Ranked Season 1 "DEBUT" banners + photocards, in the existing season art style:
# flat pastel fills, thick #1E1B2E outlines, sparkles, the left ~40% of banners kept calm.
# Banners 1200x300; photocards Face 560x668, Photo 512x456, Deco 560x668 (all drawn at 2x).
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = sys.argv[1]
SS = 2
INK = (30, 27, 46, 255)
CREAM = (251, 247, 240, 255)
WHITE = (255, 255, 255, 255)
YEL = (255, 224, 122, 255)
LIL = (185, 166, 255, 255)
BLU = (158, 216, 245, 255)
MINT = (167, 233, 184, 255)
PINK = (255, 158, 196, 255)
RED = (255, 90, 78, 255)
NAVY = (42, 37, 64, 255)
FONT = "C:/Users/mujta/Documents/GitHub/GuessTheK-PopSong/assets/thumbnails/fonts/DelaGothicOne-Regular.ttf"


def hexc(h, a=255):
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))


def gradient(w, h, stops, angle=0.0):
    """stops: [(t, rgba)], angle 0 = left→right, 90 = top→bottom"""
    im = Image.new("RGBA", (w, h))
    px = im.load()
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    span = abs(w * ca) + abs(h * sa)
    off = min(0, w * ca) + min(0, h * sa)
    for y in range(h):
        for x in range(w):
            t = ((x * ca + y * sa) - off) / span
            for i in range(len(stops) - 1):
                if stops[i][0] <= t <= stops[i + 1][0]:
                    k = (t - stops[i][0]) / max(1e-6, stops[i + 1][0] - stops[i][0])
                    px[x, y] = lerp(stops[i][1], stops[i + 1][1], k)
                    break
            else:
                px[x, y] = stops[-1][1] if t > stops[-1][0] else stops[0][1]
    return im


def fast_gradient(w, h, stops, angle=0.0):
    small = gradient(max(2, w // 8), max(2, h // 8), stops, angle)
    return small.resize((w, h), Image.BILINEAR)


def layer(size):
    return Image.new("RGBA", size, (0, 0, 0, 0))


def star_pts(cx, cy, r, inner=0.45, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        rr = r if i % 2 == 0 else r * inner
        a = math.radians(rot + i * 180 / n)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def sparkle_pts(cx, cy, r):
    pts = []
    for i in range(8):
        rr = r if i % 2 == 0 else r * 0.22
        a = math.radians(-90 + i * 45)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def poly(d, pts, fill, w):
    d.polygon(pts, fill=fill)
    d.line(pts + [pts[0]], fill=INK, width=w, joint="curve")


def star(d, cx, cy, r, fill, w):
    poly(d, star_pts(cx, cy, r), fill, w)


def sparkle(d, cx, cy, r, fill=WHITE, w=None):
    poly(d, sparkle_pts(cx, cy, r), fill, w or max(4, int(r * 0.16)))


def circle(d, cx, cy, r, fill, w):
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill, outline=INK, width=w)


def dots(im, step, r, colour, x0=0):
    d = ImageDraw.Draw(im)
    for y in range(step // 2, im.height, step):
        for x in range(x0 + step // 2 + (step // 2 if (y // step) % 2 else 0), im.width, step):
            d.ellipse((x - r, y - r, x + r, y + r), fill=colour)


def beams(im, origins, target_y, colour, spread):
    """soft spotlight cones from points above the art down to target_y"""
    lay = layer(im.size)
    d = ImageDraw.Draw(lay)
    for (ox, oy, tx) in origins:
        d.polygon([(ox - 10 * SS, oy), (ox + 10 * SS, oy), (tx + spread, target_y), (tx - spread, target_y)], fill=colour)
    lay = lay.filter(ImageFilter.GaussianBlur(6 * SS))
    im.alpha_composite(lay)


def rays(im, cx, cy, n, colour, rot=0):
    lay = layer(im.size)
    d = ImageDraw.Draw(lay)
    R = max(im.size) * 2
    for i in range(n):
        a0 = math.radians(rot + i * 360 / n)
        a1 = math.radians(rot + (i + 0.5) * 360 / n)
        d.polygon([(cx, cy), (cx + R * math.cos(a0), cy + R * math.sin(a0)), (cx + R * math.cos(a1), cy + R * math.sin(a1))], fill=colour)
    im.alpha_composite(lay)


def calm_left(im, colour, upto=0.42, fade=0.2):
    """wash the left part back to a flat colour (the photocard + name sit there)"""
    w, h = im.size
    mask = Image.new("L", (w, h))
    md = ImageDraw.Draw(mask)
    a, b = int(w * upto), int(w * (upto + fade))
    for x in range(w):
        v = 255 if x < a else (0 if x > b else int(255 * (b - x) / (b - a)))
        md.line([(x, 0), (x, h)], fill=v)
    flat = Image.new("RGBA", (w, h), colour)
    im.paste(flat, (0, 0), mask)


def ticket(d, x, y, w, h, fill, text, rot_im=None, textfill=INK, size=None, lw=6 * SS):
    """a ticket stub with notched sides and a perforation"""
    r = h * 0.18
    d.rounded_rectangle((x, y, x + w, y + h), radius=int(h * 0.14), fill=fill, outline=INK, width=lw)
    nr = h * 0.14
    for nx in (x, x + w):
        d.ellipse((nx - nr, y + h / 2 - nr, nx + nr, y + h / 2 + nr), fill=(0, 0, 0, 0), outline=INK, width=lw)
    px = x + w * 0.74
    for yy in range(int(y + h * 0.16), int(y + h * 0.84), int(h * 0.12)):
        d.line([(px, yy), (px, yy + h * 0.06)], fill=INK, width=max(2, lw // 2))
    f = ImageFont.truetype(FONT, size or int(h * 0.42))
    tw = d.textlength(text, font=f)
    d.text((x + w * 0.37 - tw / 2, y + h / 2), text, font=f, fill=textfill, anchor="lm")
    d.text((x + w * 0.87, y + h / 2), "★", font=ImageFont.truetype("C:/Windows/Fonts/seguisym.ttf", int(h * 0.36)), fill=textfill, anchor="mm")


def make_ticket(w, h, fill, text, rot, textfill=INK, lw=6 * SS):
    pad = int(h * 0.4)
    t = layer((w + pad * 2, h + pad * 2))
    d = ImageDraw.Draw(t)
    ticket(d, pad, pad, w, h, fill, text, textfill=textfill, lw=lw)
    # punch the notches through
    return t.rotate(rot, resample=Image.BICUBIC, expand=True)


def mic(im, cx, cy, s, rot, head=YEL, body=PINK, lw=6 * SS):
    """a handheld mic: ball head with grille, tapered handle"""
    m = layer((int(s * 1.2), int(s * 2.4)))
    d = ImageDraw.Draw(m)
    w = m.width
    hr = s * 0.42
    hx, hy = w / 2, hr + lw
    # handle
    d.polygon([(hx - s * 0.22, hy + hr * 0.6), (hx + s * 0.22, hy + hr * 0.6), (hx + s * 0.12, hy + s * 1.85), (hx - s * 0.12, hy + s * 1.85)], fill=body, outline=INK)
    d.line([(hx - s * 0.22, hy + hr * 0.6), (hx - s * 0.12, hy + s * 1.85), (hx + s * 0.12, hy + s * 1.85), (hx + s * 0.22, hy + hr * 0.6)], fill=INK, width=lw, joint="curve")
    d.rounded_rectangle((hx - s * 0.27, hy + hr * 0.55, hx + s * 0.27, hy + hr * 0.95), radius=int(s * 0.06), fill=INK)
    # head
    d.ellipse((hx - hr, hy - hr, hx + hr, hy + hr), fill=head, outline=INK, width=lw)
    for k in (-0.45, 0, 0.45):
        d.line([(hx + hr * k, hy - hr * math.sqrt(1 - k * k) + lw), (hx + hr * k, hy + hr * math.sqrt(1 - k * k) - lw)], fill=INK, width=max(2, lw // 2))
    d.line([(hx - hr + lw, hy), (hx + hr - lw, hy)], fill=INK, width=max(2, lw // 2))
    d.ellipse((hx - hr * 0.55, hy - hr * 0.7, hx - hr * 0.25, hy - hr * 0.4), fill=WHITE)
    m = m.rotate(rot, resample=Image.BICUBIC, expand=True)
    im.alpha_composite(m, (int(cx - m.width / 2), int(cy - m.height / 2)))


def lanyard_pass(w, h, fill, text, sub, rot, lw=6 * SS):
    """a backstage pass card on a clip"""
    pad = int(h * 0.3)
    p = layer((w + pad * 2, h + pad * 2))
    d = ImageDraw.Draw(p)
    x, y = pad, pad
    d.rounded_rectangle((x, y, x + w, y + h), radius=int(w * 0.1), fill=fill, outline=INK, width=lw)
    # slot
    d.rounded_rectangle((x + w * 0.35, y + h * 0.07, x + w * 0.65, y + h * 0.13), radius=int(h * 0.02), fill=INK)
    # band
    d.rectangle((x + lw / 2, y + h * 0.58, x + w - lw / 2, y + h * 0.8), fill=INK)
    f = ImageFont.truetype(FONT, int(h * 0.2))
    d.text((x + w / 2, y + h * 0.36), text, font=f, fill=INK, anchor="mm")
    f2 = ImageFont.truetype(FONT, int(min(h * 0.11, w * 0.82 / max(1, len(sub)) * 1.25)))
    d.text((x + w / 2, y + h * 0.69), sub, font=f2, fill=YEL, anchor="mm")
    # clip
    d.rounded_rectangle((x + w * 0.4, y - h * 0.12, x + w * 0.6, y + h * 0.1), radius=int(h * 0.03), fill=(214, 210, 228, 255), outline=INK, width=lw)
    return p.rotate(rot, resample=Image.BICUBIC, expand=True)


def confetti(im, area, n, seed, colours, lw):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = area
    for _ in range(n):
        x, y = rnd.uniform(x0, x1), rnd.uniform(y0, y1)
        c = rnd.choice(colours)
        k = rnd.random()
        s = rnd.uniform(7, 12) * SS
        a = rnd.uniform(0, math.pi)
        if k < 0.5:
            pts = [(x + s * math.cos(a + q), y + s * 0.5 * math.sin(a + q)) for q in (0, math.pi / 2, math.pi, 3 * math.pi / 2)]
            pts = [(x + s * math.cos(a), y + s * math.sin(a)), (x + s * 0.45 * math.cos(a + 1.57), y + s * 0.45 * math.sin(a + 1.57)), (x - s * math.cos(a), y - s * math.sin(a)), (x - s * 0.45 * math.cos(a + 1.57), y - s * 0.45 * math.sin(a + 1.57))]
            poly(d, pts, c, lw)
        else:
            circle(d, x, y, s * 0.5, c, lw)


def finish(im, size):
    return im.resize(size, Image.LANCZOS)


# --------------------------------------------------------------------------- banners
BW, BH = 1200 * SS, 300 * SS


def banner_debut(night=False):
    if night:
        im = fast_gradient(BW, BH, [(0, hexc("2A2540")), (0.5, hexc("3B3360")), (1, hexc("5A3F86"))], 0)
        dots(im, 34 * SS, 2 * SS, (255, 255, 255, 30))
        beams(im, [(BW * 0.55, -40, BW * 0.61), (BW * 0.83, -40, BW * 0.73), (BW * 0.69, -40, BW * 0.67)], BH, (255, 240, 200, 70), 90 * SS)
        calm_left(im, hexc("2A2540"), 0.4, 0.18)
    else:
        im = fast_gradient(BW, BH, [(0, hexc("D9CCFF")), (0.45, hexc("E7DFFF")), (0.75, hexc("FFD2E4")), (1, hexc("FFE9B0"))], 0)
        dots(im, 30 * SS, 3 * SS, (255, 255, 255, 110))
        beams(im, [(BW * 0.55, -40, BW * 0.63), (BW * 0.83, -40, BW * 0.71)], BH, (255, 255, 255, 120), 80 * SS)
        calm_left(im, hexc("D9CCFF"), 0.4, 0.2)
    d = ImageDraw.Draw(im)
    lw = 6 * SS
    # stage floor arc
    d.ellipse((BW * 0.42, BH * 0.8, BW * 0.98, BH * 1.45), fill=(hexc("1E1B2E") if night else hexc("FFF6D6")), outline=INK, width=lw)
    d.ellipse((BW * 0.48, BH * 0.86, BW * 0.92, BH * 1.35), outline=(hexc("FFE07A") if night else hexc("FFB3C7")), width=4 * SS)
    confetti(im, (BW * 0.46, 10 * SS, BW * 0.9, BH * 0.75), 14, 3 if night else 1, [PINK, YEL, BLU, MINT, LIL, WHITE], 4 * SS)
    # the DEBUT ticket
    t = make_ticket(int(300 * SS), int(110 * SS), YEL if night else WHITE, "DEBUT", -8)
    im.alpha_composite(t, (int(BW * 0.5), int(BH * 0.08)))
    mic(im, BW * 0.8, BH * 0.47, 92 * SS, 18, head=(PINK if night else YEL), body=(LIL if night else PINK))
    d = ImageDraw.Draw(im)
    sparkle(d, BW * 0.49, BH * 0.22, 22 * SS)
    sparkle(d, BW * 0.88, BH * 0.2, 18 * SS, YEL)
    sparkle(d, BW * 0.83, BH * 0.86, 16 * SS)
    star(d, BW * 0.52, BH * 0.72, 22 * SS, PINK, 5 * SS)
    return finish(im, (1200, 300))


def banner_premium(night=False):
    if night:
        im = fast_gradient(BW, BH, [(0, hexc("3B2E6E")), (0.55, hexc("4B35A8")), (1, hexc("8C6CF0"))], 0)
        rays(im, BW * 0.76, BH * 0.5, 22, (255, 255, 255, 26), 5)
        calm_left(im, hexc("3B2E6E"), 0.42, 0.18)
    else:
        im = fast_gradient(BW, BH, [(0, hexc("E7DFFF")), (0.5, hexc("D9CCFF")), (1, hexc("B9A6FF"))], 0)
        rays(im, BW * 0.76, BH * 0.5, 22, (255, 255, 255, 60), 5)
        calm_left(im, hexc("E7DFFF"), 0.42, 0.2)
    d = ImageDraw.Draw(im)
    p = lanyard_pass(int(190 * SS), int(240 * SS), WHITE if not night else YEL, "S1", "BACKSTAGE", 7)
    im.alpha_composite(p, (int(BW * 0.78 - p.width / 2), int(BH * 0.5 - p.height / 2)))
    t = make_ticket(int(200 * SS), int(74 * SS), PINK, "DEBUT", 10)
    im.alpha_composite(t, (int(BW * 0.5), int(BH * 0.46)))
    t2 = make_ticket(int(200 * SS), int(74 * SS), BLU if not night else MINT, "VIP", -12)
    im.alpha_composite(t2, (int(BW * 0.84), int(BH * 0.02)))
    d = ImageDraw.Draw(im)
    star(d, BW * 0.6, BH * 0.18, 30 * SS, YEL, 6 * SS)
    star(d, BW * 0.95, BH * 0.8, 24 * SS, WHITE, 5 * SS)
    sparkle(d, BW * 0.5, BH * 0.85, 18 * SS)
    sparkle(d, BW * 0.66, BH * 0.86, 14 * SS, YEL)
    sparkle(d, BW * 0.89, BH * 0.62, 16 * SS)
    return finish(im, (1200, 300))


def banner_holo():
    stops = [(0, hexc("FFD6E8")), (0.2, hexc("FFF1C1")), (0.4, hexc("D4F7DC")), (0.6, hexc("CFEFFF")), (0.8, hexc("E2D6FF")), (1, hexc("FFD6E8"))]
    im = fast_gradient(BW, BH, stops, 20)
    rays(im, BW * 0.74, BH * 0.5, 28, (255, 255, 255, 70), 0)
    calm_left(im, hexc("FBF2FF"), 0.4, 0.22)
    d = ImageDraw.Draw(im)
    # big S1 stamp
    cx, cy, R = BW * 0.74, BH * 0.5, 118 * SS
    d.ellipse((cx - R, cy - R, cx + R, cy + R), fill=WHITE, outline=INK, width=7 * SS)
    d.ellipse((cx - R * 0.82, cy - R * 0.82, cx + R * 0.82, cy + R * 0.82), outline=LIL, width=5 * SS)
    f = ImageFont.truetype(FONT, int(R * 0.9))
    d.text((cx, cy - R * 0.06), "S1", font=f, fill=INK, anchor="mm")
    f2 = ImageFont.truetype(FONT, int(R * 0.15))
    d.text((cx, cy + R * 0.48), "DEBUT VIP", font=f2, fill=hexc("8C6CF0"), anchor="mm")
    for (x, y, r, c) in [(0.58, 0.2, 26, WHITE), (0.9, 0.18, 22, YEL), (0.92, 0.8, 30, WHITE), (0.57, 0.82, 18, PINK), (0.64, 0.6, 14, WHITE)]:
        sparkle(d, BW * x, BH * y, r * SS, c)
    star(d, BW * 0.85, BH * 0.52, 22 * SS, PINK, 5 * SS)
    return finish(im, (1200, 300))


# --------------------------------------------------------------------------- photocards
FW, FH = 560 * SS, 668 * SS
PW, PH = 512 * SS, 456 * SS


def plate_face(bg):
    """the card: full background + the name plate (window area left plain, the Photo covers it)"""
    im = bg
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((60 * SS, 476 * SS, 500 * SS, 634 * SS), radius=34 * SS, fill=CREAM, outline=INK, width=7 * SS)
    # rounded card corners (transparent outside)
    mask = Image.new("L", (FW, FH), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, FW - 1, FH - 1), radius=40 * SS, fill=255)
    out = layer((FW, FH))
    out.paste(im, (0, 0), mask)
    return out


def card_debut(night=False):
    if night:
        face = fast_gradient(FW, FH, [(0, hexc("2A2540")), (1, hexc("5A3F86"))], 90)
        dots(face, 36 * SS, 3 * SS, (255, 255, 255, 40))
        photo = fast_gradient(PW, PH, [(0, hexc("2A2540")), (1, hexc("4B3A78"))], 90)
        beams(photo, [(PW * 0.2, -30, PW * 0.38), (PW * 0.8, -30, PW * 0.62)], PH, (255, 240, 200, 80), 110 * SS)
        floor = hexc("1E1B2E")
    else:
        face = fast_gradient(FW, FH, [(0, hexc("E7DFFF")), (0.6, hexc("FFD2E4")), (1, hexc("FFE9B0"))], 70)
        dots(face, 32 * SS, 4 * SS, (255, 255, 255, 120))
        photo = fast_gradient(PW, PH, [(0, hexc("F3EEFF")), (1, hexc("FFE4EF"))], 90)
        beams(photo, [(PW * 0.2, -30, PW * 0.38), (PW * 0.8, -30, PW * 0.62)], PH, (255, 255, 255, 150), 110 * SS)
        floor = hexc("FFF6D6")
    pd = ImageDraw.Draw(photo)
    pd.ellipse((-PW * 0.1, PH * 0.8, PW * 1.1, PH * 1.5), fill=floor, outline=INK, width=6 * SS)
    confetti(photo, (20 * SS, 20 * SS, PW - 20 * SS, PH * 0.75), 12, 7 if night else 5, [PINK, YEL, BLU, MINT, LIL], 4 * SS)
    face = plate_face(face)
    deco = layer((FW, FH))
    t = make_ticket(int(200 * SS), int(74 * SS), YEL if night else WHITE, "DEBUT", -12)
    deco.alpha_composite(t, (int(FW - t.width + 30 * SS), int(-14 * SS)))
    mic(deco, 70 * SS, 430 * SS, 66 * SS, -20, head=(PINK if night else YEL), body=(LIL if night else PINK))
    dd = ImageDraw.Draw(deco)
    sparkle(dd, 494 * SS, 478 * SS, 22 * SS)
    sparkle(dd, 44 * SS, 52 * SS, 18 * SS, YEL)
    return finish(face, (560, 668)), finish(photo, (512, 456)), finish(deco, (560, 668))


def card_premium(night=False):
    if night:
        face = fast_gradient(FW, FH, [(0, hexc("3B2E6E")), (1, hexc("8C6CF0"))], 80)
        rays(face, FW / 2, FH * 0.35, 24, (255, 255, 255, 26))
        photo = fast_gradient(PW, PH, [(0, hexc("4B35A8")), (1, hexc("8C6CF0"))], 90)
        rays(photo, PW / 2, PH * 0.45, 24, (255, 255, 255, 34))
    else:
        face = fast_gradient(FW, FH, [(0, hexc("E7DFFF")), (1, hexc("B9A6FF"))], 80)
        rays(face, FW / 2, FH * 0.35, 24, (255, 255, 255, 70))
        photo = fast_gradient(PW, PH, [(0, hexc("FBF7FF")), (1, hexc("E7DFFF"))], 90)
        rays(photo, PW / 2, PH * 0.45, 24, (255, 255, 255, 120))
    pd = ImageDraw.Draw(photo)
    for (x, y, r, c) in [(0.14, 0.18, 16, WHITE), (0.86, 0.72, 14, YEL), (0.12, 0.78, 12, WHITE)]:
        sparkle(pd, PW * x, PH * y, r * SS, c)
    face = plate_face(face)
    deco = layer((FW, FH))
    p = lanyard_pass(int(120 * SS), int(150 * SS), YEL if night else WHITE, "S1", "BACKSTAGE", 12)
    deco.alpha_composite(p, (int(FW - p.width + 34 * SS), int(-30 * SS)))
    dd = ImageDraw.Draw(deco)
    star(dd, 66 * SS, 470 * SS, 30 * SS, YEL, 6 * SS)
    sparkle(dd, 494 * SS, 478 * SS, 22 * SS)
    sparkle(dd, 46 * SS, 54 * SS, 18 * SS)
    return finish(face, (560, 668)), finish(photo, (512, 456)), finish(deco, (560, 668))


import os
os.makedirs(OUT, exist_ok=True)
banners = {
    "S1Debut": banner_debut(False),
    "S1DebutLive": banner_debut(True),
    "S1Premium": banner_premium(False),
    "S1PremiumLive": banner_premium(True),
    "S1Holo": banner_holo(),
}
for k, v in banners.items():
    v.save(f"{OUT}/Banner{k}.png")
cards = {
    "S1Debut": card_debut(False),
    "S1DebutLive": card_debut(True),
    "S1Premium": card_premium(False),
    "S1PremiumLive": card_premium(True),
}
for k, (f, p, dlay) in cards.items():
    f.save(f"{OUT}/Face{k}.png")
    p.save(f"{OUT}/Photo{k}.png")
    dlay.save(f"{OUT}/Deco{k}.png")

# preview sheet: banners stacked, then cards composited (with a placeholder avatar silhouette)
sheet = Image.new("RGBA", (1200 + 40, 5 * 310 + 40 + 700), (40, 37, 56, 255))
for i, k in enumerate(banners):
    sheet.alpha_composite(banners[k], (20, 20 + i * 310))
y0 = 20 + 5 * 310 + 10
for i, (k, (f, p, dlay)) in enumerate(cards.items()):
    c = layer((560, 668))
    c.alpha_composite(f)
    c.alpha_composite(p, (24, 24))
    dd = ImageDraw.Draw(c)
    dd.rounded_rectangle((24, 24, 536, 480), radius=16, outline=INK, width=5)
    # avatar placeholder
    dd.ellipse((220, 150, 340, 270), fill=(240, 220, 200, 255), outline=INK, width=5)
    dd.rounded_rectangle((180, 280, 380, 480), radius=40, fill=(120, 110, 160, 255), outline=INK, width=5)
    c.alpha_composite(dlay)
    nf = ImageFont.truetype(FONT, 40)
    dd = ImageDraw.Draw(c)
    dd.text((280, 556), "WrathValor", font=nf, fill=INK, anchor="mm")
    sheet.alpha_composite(c.resize((280, 334), Image.LANCZOS), (20 + i * 300, y0))
sheet.save(f"{OUT}/_preview.png")
print("ok")
