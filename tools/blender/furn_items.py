# Fan room furniture pieces (see furn_lib). Each function builds one piece at the origin and
# returns its parts. Sizes in studs (a Roblox avatar is ~5 tall: 1 stud ≈ 0.33 m).
import math
from furn_lib import box, cushion, cyl, tube, sphere, torus, leaf, heart_slab

PI = math.pi

# ---------------------------------------------------------------- seating

def sofa():
    W, D = 6.6, 2.8
    p = []
    p.append(box("Trim", (W, D - 0.2, 0.55), (0, 0, 0.55), 0.12))                      # base frame
    for x in (-W / 2 + 0.35, W / 2 - 0.35):
        for y in (-D / 2 + 0.35, D / 2 - 0.45):
            p.append(cyl("Details", 0.09, 0.3, (x, y, 0.0), 16, 0.02, r2=0.07))       # legs
    p.append(cushion("Main", (W - 0.2, 0.75, 1.9), (0, D / 2 - 0.45, 1.65)))            # back
    for s in (-1, 1):
        p.append(cushion("Main", (0.7, D - 0.1, 1.35), (s * (W / 2 - 0.35), 0.05, 1.3)))  # arms
    for i in (-1, 1):
        p.append(cushion("Main", (W / 2 - 0.75, D - 0.95, 0.55), (i * (W / 4 - 0.18), -0.32, 1.12)))  # seat cushions
    for i in (-1, 1):
        p.append(cushion("Details", (1.15, 0.38, 1.0), (i * 1.75, D / 2 - 0.95, 1.75), rot=(0.35, 0, i * 0.15)))  # throw pillows
    return p

def armchair():
    W, D = 3.2, 2.9
    p = []
    p.append(box("Trim", (W - 0.1, D - 0.2, 0.5), (0, 0, 0.55), 0.1))
    for x in (-W / 2 + 0.3, W / 2 - 0.3):
        for y in (-D / 2 + 0.35, D / 2 - 0.4):
            p.append(cyl("Details", 0.09, 0.32, (x, y, 0.0), 16, 0.02, r2=0.07))
    p.append(cushion("Main", (W - 0.1, 0.7, 2.0), (0, D / 2 - 0.4, 1.7)))
    for s in (-1, 1):
        p.append(cushion("Main", (0.6, D - 0.1, 1.35), (s * (W / 2 - 0.3), 0.05, 1.3)))
    p.append(cushion("Main", (W - 1.2, D - 0.9, 0.55), (0, -0.3, 1.1)))
    return p

def beanbag():
    p = [sphere("Main", 1.6, (0, 0, 1.0), (1.0, 1.0, 0.62), 32)]
    p.append(sphere("Main", 1.1, (0, 0.55, 1.65), (1.1, 0.7, 0.75), 24))
    return p

def deskchair():
    p = []
    for i in range(5):
        a = i * 2 * PI / 5
        p.append(box("Details", (0.18, 1.0, 0.14), (math.cos(a) * 0.5, math.sin(a) * 0.5, 0.25), 0.04, rot=(0, 0, a + PI / 2)))
        p.append(sphere("Details", 0.13, (math.cos(a) * 0.95, math.sin(a) * 0.95, 0.13)))
    p.append(cyl("Metal", 0.1, 1.2, (0, 0, 0.3), 16, 0.02))
    p.append(cushion("Main", (1.9, 1.8, 0.38), (0, 0, 1.6)))
    p.append(cushion("Main", (1.8, 0.35, 1.9), (0, 0.78, 2.75), rot=(0.12, 0, 0)))
    p.append(box("Details", (0.2, 0.2, 0.9), (0, 0.85, 1.95), 0.05))
    return p

# ---------------------------------------------------------------- beds

def bed_single():
    W, L = 3.6, 6.6
    p = []
    p.append(box("Trim", (W, L, 0.7), (0, 0, 0.65), 0.1))                               # frame
    for x in (-W / 2 + 0.25, W / 2 - 0.25):
        for y in (-L / 2 + 0.25, L / 2 - 0.25):
            p.append(box("Trim", (0.3, 0.3, 0.4), (x, y, 0.2), 0.05))
    p.append(cushion("Main", (W - 0.2, L - 0.3, 0.7), (0, -0.1, 1.3), soft=0.2))       # mattress + sheet
    p.append(cushion("Details", (W + 0.05, L * 0.55, 0.32), (0, -L * 0.2, 1.62), soft=0.35))  # duvet
    p.append(cushion("Main", (W - 0.7, 1.0, 0.5), (0, L / 2 - 0.85, 1.85), soft=0.4))  # pillow
    p.append(box("Trim", (W + 0.2, 0.35, 2.6), (0, L / 2 + 0.05, 1.3), 0.12))          # headboard
    return p

def bed_double():
    W, L = 5.8, 6.8
    p = []
    p.append(box("Trim", (W, L, 0.75), (0, 0, 0.6), 0.1))
    p.append(cushion("Main", (W - 0.25, L - 0.35, 0.75), (0, -0.1, 1.3), soft=0.2))
    p.append(cushion("Details", (W + 0.1, L * 0.55, 0.34), (0, -L * 0.2, 1.64), soft=0.35))
    for x in (-1.35, 1.35):
        p.append(cushion("Main", (2.3, 1.05, 0.55), (x, L / 2 - 0.9, 1.9), soft=0.4))
    p.append(cushion("Details", (W + 0.3, 0.6, 3.4), (0, L / 2 + 0.1, 1.9), soft=0.18))  # padded headboard
    return p

# ---------------------------------------------------------------- tables

def coffee_table():
    p = [cyl("Main", 1.7, 0.22, (0, 0, 1.15), 48, 0.08)]
    p.append(cyl("Trim", 1.45, 0.12, (0, 0, 0.35), 48, 0.04))
    for i in range(3):
        a = i * 2 * PI / 3
        p.append(box("Trim", (0.16, 0.16, 1.2), (math.cos(a) * 1.15, math.sin(a) * 1.15, 0.62), 0.04, rot=(math.cos(a) * 0.12, -math.sin(a) * 0.12, 0)))
    return p

def side_table():
    p = [cyl("Main", 0.85, 0.16, (0, 0, 1.9), 40, 0.06)]
    p.append(cyl("Trim", 0.09, 1.85, (0, 0, 0.12), 16, 0.02))
    p.append(cyl("Trim", 0.6, 0.14, (0, 0, 0), 40, 0.05))
    return p

def desk():
    W, D, H = 4.8, 2.1, 2.4
    p = [box("Main", (W, D, 0.16), (0, 0, H), 0.05)]
    for x in (-W / 2 + 0.2, W / 2 - 0.2):
        p.append(box("Trim", (0.16, D - 0.2, 0.12), (x, 0, 0.06), 0.03))
        p.append(box("Trim", (0.12, 0.12, H - 0.1), (x, 0, H / 2), 0.03))
    p.append(box("Main", (1.5, D - 0.15, H - 0.4), (W / 2 - 0.95, 0, (H - 0.4) / 2 + 0.3), 0.05))  # drawer unit
    for z in (0.9, 1.6):
        p.append(box("Details", (0.5, 0.08, 0.08), (W / 2 - 0.95, -D / 2 + 0.03, z), 0.03))
    # a laptop
    p.append(box("Metal", (1.3, 0.9, 0.05), (-0.6, 0.05, H + 0.1), 0.02))
    p.append(box("Metal", (1.3, 0.05, 0.85), (-0.6, 0.48, H + 0.5), 0.02, rot=(-0.2, 0, 0)))
    p.append(box("Light", (1.18, 0.02, 0.72), (-0.6, 0.44, H + 0.5), 0.0, rot=(-0.2, 0, 0)))
    return p

def vanity():
    W, D, H = 4.2, 1.7, 2.4
    p = [box("Main", (W, D, 0.18), (0, 0, H), 0.05)]
    for x in (-W / 2 + 0.5, W / 2 - 0.5):
        p.append(box("Main", (0.9, D - 0.1, H - 0.1), (x, 0, (H - 0.1) / 2), 0.05))
        p.append(box("Details", (0.4, 0.07, 0.07), (x, -D / 2 + 0.02, H - 0.5), 0.03))
    p.append(box("Trim", (W - 0.6, 0.2, 3.0), (0, D / 2 - 0.2, H + 1.6), 0.1))       # mirror frame
    p.append(box("Glass", (W - 1.0, 0.05, 2.6), (0, D / 2 - 0.32, H + 1.6), 0.02))
    # the bulbs round the mirror
    for i in range(6):
        x = -W / 2 + 0.55 + i * (W - 1.1) / 5
        p.append(sphere("Light", 0.13, (x, D / 2 - 0.35, H + 3.05)))
    for z in range(3):
        for s in (-1, 1):
            p.append(sphere("Light", 0.13, (s * (W / 2 - 0.35), D / 2 - 0.35, H + 0.6 + z * 0.9)))
    return p

# ---------------------------------------------------------------- storage

def bookshelf():
    W, D, H = 3.2, 1.2, 6.0
    p = []
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        p.append(box("Main", (0.16, D, H), (x, 0, H / 2), 0.04))
    for z in (0.1, 1.55, 3.0, 4.45, H - 0.08):
        p.append(box("Main", (W, D, 0.16), (0, 0, z), 0.04))
    p.append(box("Trim", (W, 0.06, H), (0, D / 2 - 0.03, H / 2), 0.0))
    # books (Details) and a few in another colour (Trim), leaning
    import random
    rnd = random.Random(4)
    for z in (0.18, 1.63, 3.08, 4.53):
        x = -W / 2 + 0.25
        while x < W / 2 - 0.55:
            w = rnd.uniform(0.12, 0.26)
            h = rnd.uniform(0.9, 1.25)
            slot = rnd.choice(["Details", "Details", "Trim", "Light"])
            if slot == "Light":
                slot = "Details"
            p.append(box(slot, (w, D * 0.75, h), (x + w / 2, -0.05, z + h / 2), 0.02))
            x += w + 0.02
            if rnd.random() < 0.15:
                x += 0.35
    return p

def dresser():
    W, D, H = 4.0, 1.7, 3.0
    p = [box("Main", (W, D, H - 0.3), (0, 0, (H - 0.3) / 2 + 0.3), 0.08)]
    for x in (-W / 2 + 0.3, W / 2 - 0.3):
        for y in (-D / 2 + 0.3, D / 2 - 0.3):
            p.append(cyl("Trim", 0.08, 0.32, (x, y, 0), 12, 0.02, r2=0.06))
    for i in range(3):
        z = 0.75 + i * 0.8
        p.append(box("Main", (W - 0.3, 0.06, 0.66), (0, -D / 2 - 0.01, z), 0.03))
        for s in (-1, 1):
            p.append(sphere("Trim", 0.08, (s * 0.9, -D / 2 - 0.08, z)))
    return p

def trophy_shelf():
    W, D, H = 5.0, 1.4, 5.2
    p = []
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        p.append(box("Main", (0.2, D, H), (x, 0, H / 2), 0.05))
    for z in (0.1, H / 2, H - 0.1):
        p.append(box("Main", (W, D, 0.2), (0, 0, z), 0.05))
    p.append(box("Details", (W - 0.3, 0.06, H - 0.3), (0, D / 2 - 0.05, H / 2), 0.0))
    for z in (H / 2 - 0.12, H - 0.22):
        p.append(box("Light", (W - 0.5, 0.06, 0.05), (0, -D / 2 + 0.2, z), 0.0))   # strip lights under the shelves
    return p

# ---------------------------------------------------------------- lighting

def floor_lamp():
    p = [cyl("Trim", 0.7, 0.14, (0, 0, 0), 40, 0.05)]
    p.append(tube("Metal", [(0, 0, 0.1), (0, 0, 4.6), (0.2, 0, 5.6), (1.1, 0, 6.1), (1.8, 0, 5.8)], 0.07))
    p.append(cyl("Main", 0.75, 0.75, (1.8, 0, 5.05), 40, 0.02, r2=0.3))
    p.append(sphere("Light", 0.3, (1.8, 0, 5.1)))
    return p

def lightstick():
    """A lightstick on a little display stand (its bulb glows in your bias group's colour)."""
    p = [cyl("Trim", 0.6, 0.18, (0, 0, 0), 32, 0.05)]
    p.append(cyl("Main", 0.12, 1.5, (0, 0, 0.18), 16, 0.02))
    p.append(cyl("Main", 0.18, 0.4, (0, 0, 1.6), 16, 0.04))
    p.append(sphere("Light", 0.55, (0, 0, 2.5)))
    p.append(torus("Details", 0.5, 0.06, (0, 0, 2.5), (PI / 2, 0, 0)))
    return p

def neon_heart():
    """Wall: a neon heart."""
    pts = []
    for i in range(41):
        t = i / 40 * 2 * PI
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x * 0.09, -0.15, y * 0.09 + 1.6))
    p = [tube("Light", pts, 0.09)]
    p.append(box("Glass", (3.4, 0.08, 3.2), (0, -0.05, 1.6), 0.15))
    return p

def neon_note():
    """Wall: a neon music note."""
    p = [tube("Light", [(-0.5, -0.15, 0.6), (-0.5, -0.15, 2.6), (0.7, -0.15, 3.0), (0.7, -0.15, 1.0)], 0.09)]
    p.append(torus("Light", 0.4, 0.09, (-0.85, -0.15, 0.6), (PI / 2, 0, 0)))
    p.append(torus("Light", 0.4, 0.09, (0.35, -0.15, 1.0), (PI / 2, 0, 0)))
    p.append(box("Glass", (2.6, 0.08, 3.4), (0, -0.05, 1.7), 0.15))
    return p

def fairy_lights():
    """Wall: a string of fairy lights in two droops."""
    pts = []
    for i in range(33):
        t = i / 32
        x = -3.5 + t * 7
        z = 1.0 - 0.6 * math.sin((t * 2 % 1) * PI)
        pts.append((x, -0.08, z))
    p = [tube("Dark", pts, 0.025)]
    for i in range(0, 33, 2):
        x, y, z = pts[i]
        p.append(sphere("Light", 0.09, (x, -0.12, z - 0.12)))
    return p

# ---------------------------------------------------------------- plants

def monstera():
    p = [cyl("Main", 0.95, 1.9, (0, 0, 0), 40, 0.06, r2=0.75)]
    p.append(cyl("Soil", 0.88, 0.05, (0, 0, 1.78), 40, 0.0))
    for i, (yaw, pitch, l) in enumerate([(0, 0.6, 2.4), (1.3, 0.5, 2.6), (2.6, 0.7, 2.2), (3.9, 0.45, 2.7), (5.1, 0.65, 2.3), (0.7, 0.2, 2.0), (3.2, 0.25, 2.1)]):
        p.append(tube("Leaf", [(0, 0, 1.8), (math.cos(yaw) * 0.3, math.sin(yaw) * 0.3, 2.6 + l * 0.2)], 0.04))
        p.append(leaf("Leaf", (math.cos(yaw) * 0.3, math.sin(yaw) * 0.3, 2.6 + l * 0.2), l, l * 0.42, yaw - PI / 2, pitch))
    return p

def cactus():
    p = [cyl("Main", 0.6, 1.0, (0, 0, 0), 32, 0.04, r2=0.5)]
    p.append(sphere("Leaf", 0.42, (0, 0, 1.9), (1, 1, 2.3)))
    p.append(sphere("Leaf", 0.22, (0.45, 0, 2.3), (1, 1, 1.9)))
    p.append(sphere("Leaf", 0.2, (-0.4, 0.1, 2.0), (1, 1, 1.7)))
    for i in range(5):
        a = i * 2 * PI / 5
        p.append(sphere("Details", 0.06, (math.cos(a) * 0.25, math.sin(a) * 0.25, 2.95)))
    return p

# ---------------------------------------------------------------- rugs

def rug_round():
    p = [cyl("Main", 3.4, 0.08, (0, 0, 0), 64, 0.04)]
    p.append(torus("Details", 2.8, 0.05, (0, 0, 0.08)))
    return p

def rug_rect():
    p = [box("Main", (8, 5.5, 0.08), (0, 0, 0.04), 0.04)]
    p.append(box("Details", (7.2, 4.7, 0.02), (0, 0, 0.09), 0.01))
    p.append(box("Main", (6.8, 4.3, 0.02), (0, 0, 0.1), 0.01))
    return p

def rug_heart():
    return [heart_slab("Main", 0.2, 0.08, (0, 0, 0)), heart_slab("Details", 0.16, 0.03, (0, -0.15, 0.06))]

# ---------------------------------------------------------------- card furniture

def card_pedestal():
    """1 card on an acrylic block, on a round pedestal."""
    p = [cyl("Main", 0.85, 2.6, (0, 0, 0), 40, 0.06, r2=0.75)]
    p.append(cyl("Trim", 0.95, 0.15, (0, 0, 0), 40, 0.05))
    p.append(cyl("Trim", 0.82, 0.12, (0, 0, 2.6), 40, 0.04))
    p.append(box("Glass", (1.0, 0.35, 0.4), (0, 0, 2.92), 0.04))                       # the acrylic stand
    return p

def glass_case():
    """3 cards under glass, on a cabinet with a lit top."""
    W, D = 4.6, 2.0
    p = [box("Main", (W, D, 2.4), (0, 0, 1.3), 0.08)]
    p.append(box("Trim", (W + 0.15, D + 0.15, 0.14), (0, 0, 2.55), 0.05))
    p.append(box("Trim", (W - 0.1, D - 0.1, 0.2), (0, 0, 0.1), 0.05))
    p.append(box("Details", (W - 0.5, 0.05, 1.6), (0, -D / 2 - 0.01, 1.3), 0.02))  # door panel
    p.append(box("Glass", (W - 0.2, D - 0.25, 2.2), (0, 0, 3.72), 0.04))
    p.append(box("Trim", (W - 0.1, D - 0.15, 0.12), (0, 0, 4.86), 0.04))
    p.append(box("Light", (W - 0.6, 0.08, 0.05), (0, D / 2 - 0.35, 4.75), 0.0))
    return p

def card_cabinet():
    """8 cards on four lit shelves behind glass."""
    W, D, H = 3.6, 1.4, 6.6
    p = []
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        p.append(box("Main", (0.2, D, H), (x, 0, H / 2), 0.05))
    p.append(box("Main", (W, D, 0.3), (0, 0, 0.15), 0.06))
    p.append(box("Main", (W, D, 0.25), (0, 0, H - 0.12), 0.06))
    p.append(box("Details", (W - 0.3, 0.06, H - 0.5), (0, D / 2 - 0.05, H / 2), 0.0))
    for z in (0.3, 1.85, 3.4, 4.95):
        p.append(box("Trim", (W - 0.35, D - 0.15, 0.08), (0, 0, z), 0.02))
        p.append(box("Light", (W - 0.6, 0.05, 0.04), (0, -D / 2 + 0.15, z + 1.4), 0.0))
    p.append(box("Glass", (W - 0.3, 0.05, H - 0.5), (0, -D / 2 + 0.03, H / 2), 0.0))
    return p

def card_frame():
    """Wall: 1 card in a deep frame."""
    p = [box("Main", (2.0, 0.22, 2.6), (0, -0.11, 1.3), 0.06)]
    p.append(box("Details", (1.6, 0.05, 2.2), (0, -0.2, 1.3), 0.0))
    return p

def triple_frame():
    """Wall: 3 cards in one long frame."""
    p = [box("Main", (5.4, 0.22, 2.6), (0, -0.11, 1.3), 0.06)]
    p.append(box("Details", (5.0, 0.05, 2.2), (0, -0.2, 1.3), 0.0))
    return p

def card_wall():
    """Wall: 12 cards in a lit grid."""
    W, H = 7.0, 6.2
    p = [box("Main", (W, 0.3, H), (0, -0.15, H / 2), 0.08)]
    p.append(box("Details", (W - 0.4, 0.05, H - 0.4), (0, -0.31, H / 2), 0.0))
    for z in (0.25, 2.15, 4.05):
        p.append(box("Trim", (W - 0.4, 0.4, 0.1), (0, -0.45, z), 0.02))
    for x in (-W / 2 + 0.15, W / 2 - 0.15):
        p.append(box("Light", (0.06, 0.06, H - 0.4), (x, -0.4, H / 2), 0.0))
    return p

def polaroid_string():
    """Wall: 5 cards pegged on a string with fairy bulbs."""
    pts = []
    for i in range(25):
        t = i / 24
        pts.append((-3.6 + t * 7.2, -0.1, 2.6 - 0.45 * math.sin(t * PI)))
    p = [tube("Dark", pts, 0.025)]
    for s in (-1, 1):
        p.append(sphere("Trim", 0.1, (s * 3.6, -0.06, 2.6)))
    for i in range(1, 24, 3):
        x, y, z = pts[i]
        p.append(sphere("Light", 0.08, (x, -0.14, z - 0.1)))
    for i in range(5):
        t = (i + 0.5) / 5
        x = -3.6 + t * 7.2
        z = 2.6 - 0.45 * math.sin(t * PI)
        p.append(box("Details", (0.12, 0.08, 0.32), (x, -0.16, z - 0.1), 0.02))  # pegs
    return p

def standee():
    """A life-size cardboard standee of your favourite card (its art goes on the front)."""
    p = [box("Main", (2.4, 0.1, 6.2), (0, 0, 3.4), 0.03)]
    p.append(box("Trim", (2.2, 0.8, 0.3), (0, 0.2, 0.15), 0.05))
    p.append(box("Trim", (0.1, 1.0, 2.0), (0, 0.5, 1.2), 0.02, rot=(-0.45, 0, 0)))
    return p

def poster():
    """Wall: a concert poster (art from your bias group)."""
    p = [box("Main", (3.0, 0.06, 4.2), (0, -0.03, 2.1), 0.0)]
    for x in (-1.35, 1.35):
        p.append(sphere("Details", 0.08, (x, -0.08, 4.05)))
    return p

def record_player():
    p = [box("Main", (2.6, 2.0, 0.55), (0, 0, 0.275), 0.08)]
    p.append(cyl("Metal", 0.82, 0.07, (-0.35, 0, 0.55), 48, 0.02))
    p.append(cyl("Dark", 0.78, 0.04, (-0.35, 0, 0.62), 48, 0.0))
    p.append(cyl("Details", 0.26, 0.015, (-0.35, 0, 0.66), 32, 0.0))
    p.append(tube("Metal", [(1.0, 0.65, 0.75), (0.95, -0.1, 0.75), (0.55, -0.45, 0.7)], 0.04))
    p.append(cyl("Dark", 0.14, 0.25, (1.0, 0.65, 0.55), 16, 0.02))
    return p

def speaker():
    p = [box("Main", (1.4, 1.3, 2.6), (0, 0, 1.3), 0.08)]
    for z, r in ((0.8, 0.45), (1.85, 0.28)):
        p.append(cyl("Dark", r, 0.08, (0, -0.65, z), 32, 0.02, rot=(PI / 2, 0, 0)))
        p.append(torus("Trim", r, 0.04, (0, -0.69, z), (PI / 2, 0, 0)))
    return p

def floor_mirror():
    p = [box("Main", (2.2, 0.25, 6.0), (0, 0.2, 3.0), 0.12, rot=(-0.12, 0, 0))]
    p.append(box("Glass", (1.8, 0.05, 5.6), (0, 0.05, 3.0), 0.04, rot=(-0.12, 0, 0)))
    return p

def wall_clock():
    p = [cyl("Main", 0.9, 0.18, (0, -0.0, 2.0), 48, 0.05, rot=(PI / 2, 0, 0))]
    p.append(cyl("Details", 0.78, 0.04, (0, -0.2, 2.0), 48, 0.0, rot=(PI / 2, 0, 0)))
    p.append(box("Dark", (0.06, 0.03, 0.55), (0, -0.25, 2.22), 0.0))
    p.append(box("Dark", (0.4, 0.03, 0.06), (0.18, -0.25, 2.0), 0.0))
    return p

def floor_cushion():
    return [cushion("Main", (2.2, 2.2, 0.55), (0, 0, 0.3), soft=0.4), cushion("Details", (1.4, 1.4, 0.3), (0, 0, 0.62), soft=0.45)]

def guitar():
    p = [sphere("Main", 0.55, (0, 0, 1.0), (1, 0.35, 1.15)), sphere("Main", 0.42, (0, 0, 1.75), (1, 0.35, 1.0))]
    p.append(box("Trim", (0.22, 0.1, 2.0), (0, -0.12, 3.0), 0.03))
    p.append(box("Trim", (0.36, 0.12, 0.5), (0, -0.12, 4.2), 0.05))
    p.append(cyl("Dark", 0.16, 0.05, (0, -0.2, 1.45), 24, 0.0, rot=(PI / 2, 0, 0)))
    p.append(tube("Metal", [(-0.5, 0.25, 0.0), (0, 0.15, 1.5), (0.5, 0.25, 0.0)], 0.03))
    return p

# id → (builder, wall?)
ITEMS = {
    "Sofa": sofa, "Armchair": armchair, "BeanBag": beanbag, "DeskChair": deskchair, "FloorCushion": floor_cushion,
    "BedSingle": bed_single, "BedDouble": bed_double,
    "CoffeeTable": coffee_table, "SideTable": side_table, "Desk": desk, "Vanity": vanity,
    "Bookshelf": bookshelf, "Dresser": dresser, "TrophyShelf": trophy_shelf,
    "FloorLamp": floor_lamp, "Lightstick": lightstick, "NeonHeart": neon_heart, "NeonNote": neon_note, "FairyLights": fairy_lights,
    "Monstera": monstera, "Cactus": cactus,
    "RugRound": rug_round, "RugRect": rug_rect, "RugHeart": rug_heart,
    "CardPedestal": card_pedestal, "GlassCase": glass_case, "CardCabinet": card_cabinet,
    "CardFrame": card_frame, "TripleFrame": triple_frame, "CardWall": card_wall, "PolaroidString": polaroid_string,
    "Standee": standee, "Poster": poster, "RecordPlayer": record_player, "Speaker": speaker, "FloorMirror": floor_mirror,
    "WallClock": wall_clock, "Guitar": guitar,
}
