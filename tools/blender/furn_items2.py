# Fan room furniture, pack 2 (step 5: lots more to choose from). Same rules as furn_items: built at
# the origin, X across, front towards -Y, floor at Z = 0 (wall pieces: back on Y = 0), parts named by
# slot (Main / Trim / Details are paintable; Glass, Light, Metal, Leaf, Soil, Dark are fixed).
import math, random
from furn_lib import box, cushion, cyl, tube, sphere, torus, leaf, heart_slab

PI = math.pi

def _legs(p, W, D, H, inset=0.25, slot="Trim", r=0.08):
    for x in (-W / 2 + inset, W / 2 - inset):
        for y in (-D / 2 + inset, D / 2 - inset):
            p.append(cyl(slot, r, H, (x, y, 0), 16, 0.02))

def _star(slot, R, r, h, loc, rot=(0, 0, 0), pts=5):
    import bpy, bmesh
    from mathutils import Vector
    from furn_lib import _xf, _part
    bm = bmesh.new()
    vs = []
    for i in range(pts * 2):
        a = PI / 2 + i * PI / pts
        rr = R if i % 2 == 0 else r
        vs.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, 0)))
    f = bm.faces.new(vs)
    ex = bmesh.ops.extrude_face_region(bm, geom=[f])
    bmesh.ops.translate(bm, vec=Vector((0, 0, h)), verts=[e for e in ex["geom"] if isinstance(e, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _xf(bm, loc, rot)
    return _part(slot, bm, smooth=False)

# ---------------------------------------------------------------- seating

def loveseat():
    W, D = 4.6, 2.6
    p = [box("Trim", (W, D - 0.2, 0.5), (0, 0, 0.55), 0.12)]
    _legs(p, W - 0.2, D - 0.4, 0.32, 0.2, "Details", 0.08)
    p.append(cushion("Main", (W - 0.2, 0.7, 1.7), (0, D / 2 - 0.42, 1.6)))
    for s in (-1, 1):
        p.append(cushion("Main", (0.65, D - 0.1, 1.25), (s * (W / 2 - 0.32), 0.05, 1.25)))
    p.append(cushion("Main", (W - 1.4, D - 0.9, 0.55), (0, -0.3, 1.1)))
    p.append(cushion("Details", (1.0, 0.35, 0.9), (-0.9, D / 2 - 0.9, 1.7), rot=(0.35, 0, -0.15)))
    return p

def gaming_chair():
    p = []
    for i in range(5):
        a = i * 2 * PI / 5
        p.append(box("Dark", (0.18, 1.0, 0.14), (math.cos(a) * 0.5, math.sin(a) * 0.5, 0.25), 0.04, rot=(0, 0, a + PI / 2)))
        p.append(sphere("Dark", 0.13, (math.cos(a) * 0.95, math.sin(a) * 0.95, 0.13)))
    p.append(cyl("Metal", 0.1, 1.2, (0, 0, 0.3), 16, 0.02))
    p.append(cushion("Main", (2.0, 1.9, 0.4), (0, 0, 1.6), soft=0.25))
    p.append(cushion("Main", (1.8, 0.45, 3.0), (0, 0.85, 3.2), rot=(0.1, 0, 0), soft=0.2))
    p.append(cushion("Details", (1.0, 0.5, 0.45), (0, 0.6, 4.2), rot=(0.1, 0, 0), soft=0.4))     # headrest
    for s in (-1, 1):
        p.append(cushion("Details", (0.25, 0.5, 2.6), (s * 0.95, 0.88, 3.1), rot=(0.1, 0, 0), soft=0.4))  # side wings
        p.append(box("Dark", (0.2, 1.1, 0.12), (s * 1.05, 0.05, 2.35), 0.04))   # arm rests
        p.append(box("Dark", (0.12, 0.12, 0.6), (s * 1.05, 0.3, 2.0), 0.03))
    return p

def egg_chair():
    p = [cyl("Metal", 1.1, 0.12, (0, 0, 0), 40, 0.04)]
    p.append(tube("Metal", [(0, 0.4, 0.1), (0, 0.6, 3.5), (0, 0.3, 5.9), (0, -0.4, 6.2), (0, -0.4, 5.6)], 0.08))
    p.append(tube("Metal", [(0, -0.4, 5.6), (0, -0.4, 4.6)], 0.03))
    # the basket: a half-open sphere of rattan rings
    for i in range(7):
        z = 1.2 + i * 0.45
        t = (z - 2.6) / 1.5
        r = 1.45 * math.sqrt(max(0.05, 1 - t * t))
        p.append(torus("Trim", r, 0.07, (0, -0.4, z), seg=40, ring=8))
    p.append(cushion("Main", (2.0, 1.8, 0.45), (0, -0.4, 1.7), soft=0.45))
    p.append(cushion("Main", (1.8, 0.5, 1.6), (0, 0.4, 2.7), rot=(0.3, 0, 0), soft=0.45))
    p.append(cushion("Details", (0.9, 0.35, 0.8), (0.3, 0.15, 2.3), rot=(0.4, 0, 0.2), soft=0.45))
    return p

def pouf():
    p = [cyl("Main", 0.9, 1.1, (0, 0, 0), 40, 0.3)]
    p.append(torus("Details", 0.88, 0.07, (0, 0, 0.55)))
    return p

def floor_sofa():
    W, D = 6.0, 2.6
    p = [cushion("Main", (W, D, 0.6), (0, 0, 0.3), soft=0.25)]
    p.append(cushion("Main", (W, 0.6, 1.3), (0, D / 2 - 0.3, 1.1), rot=(-0.15, 0, 0), soft=0.3))
    for i in (-1, 0, 1):
        p.append(cushion("Details", (1.2, 0.35, 0.9), (i * 1.8, D / 2 - 0.75, 1.0), rot=(0.4, 0, i * 0.1), soft=0.45))
    p.append(box("Trim", (W + 0.1, D + 0.1, 0.1), (0, 0, 0.05), 0.04))
    return p

def bar_stool():
    p = [cyl("Trim", 0.6, 0.08, (0, 0, 0), 32, 0.03)]
    p.append(cyl("Metal", 0.08, 2.6, (0, 0, 0.08), 16, 0.02))
    p.append(torus("Metal", 0.45, 0.04, (0, 0, 1.0)))
    p.append(cushion("Main", (1.3, 1.3, 0.4), (0, 0, 2.9), soft=0.45))
    return p

def rocking_chair():
    p = []
    for s in (-1, 1):
        pts = [(s * 0.95, -1.5 + t * 3.0, 0.12 + 0.55 * ((t - 0.5) * 2) ** 2) for t in [i / 12 for i in range(13)]]
        p.append(tube("Trim", pts, 0.08))
        for y in (-0.8, 0.8):
            p.append(box("Trim", (0.12, 0.12, 1.2), (s * 0.95, y, 0.75), 0.03))
        p.append(box("Trim", (0.12, 2.0, 0.12), (s * 0.95, 0, 1.6), 0.03))       # arms
    p.append(box("Main", (2.0, 1.8, 0.16), (0, 0, 1.4), 0.05))
    for x in (-0.6, -0.2, 0.2, 0.6):
        p.append(box("Main", (0.22, 0.12, 2.0), (x, 0.92, 2.45), 0.03, rot=(-0.15, 0, 0)))
    p.append(box("Main", (2.0, 0.14, 0.24), (0, 1.05, 3.45), 0.04, rot=(-0.15, 0, 0)))
    p.append(cushion("Details", (1.7, 1.5, 0.25), (0, -0.05, 1.6), soft=0.45))
    return p

# ---------------------------------------------------------------- beds

def bunk_bed():
    W, L, H = 3.8, 6.8, 6.0
    p = []
    for x in (-W / 2 + 0.15, W / 2 - 0.15):
        for y in (-L / 2 + 0.15, L / 2 - 0.15):
            p.append(box("Trim", (0.3, 0.3, H), (x, y, H / 2), 0.05))
    for z in (0.8, 3.8):
        p.append(box("Trim", (W, L, 0.3), (0, 0, z), 0.06))
        p.append(cushion("Main", (W - 0.4, L - 0.4, 0.5), (0, 0, z + 0.4), soft=0.2))
        p.append(cushion("Details", (W - 0.3, L * 0.5, 0.25), (0, -L * 0.2, z + 0.7), soft=0.35))
        p.append(cushion("Main", (W - 0.9, 0.9, 0.4), (0, L / 2 - 0.8, z + 0.85), soft=0.4))
    for y in (-L / 2 + 0.15, L / 2 - 0.15):
        p.append(box("Trim", (W, 0.2, 0.25), (0, y, H - 0.4), 0.04))
    p.append(box("Trim", (0.2, L - 0.4, 0.25), (-W / 2 + 0.15, 0, H - 0.4), 0.04))     # guard rail
    # ladder on the front-right side
    for y in (-1.6, -0.6):
        p.append(box("Trim", (0.15, 0.15, 4.6), (W / 2 + 0.05, y, 2.3), 0.03))
    for z in (1.4, 2.2, 3.0, 3.8, 4.6):
        p.append(cyl("Details", 0.06, 1.0, (W / 2 + 0.05, -1.1, z), 12, 0.02, rot=(PI / 2, 0, 0)))
    return p

def canopy_bed():
    W, L = 6.2, 7.2
    p = [box("Trim", (W, L, 0.75), (0, 0, 0.6), 0.1)]
    p.append(cushion("Main", (W - 0.25, L - 0.35, 0.75), (0, -0.1, 1.3), soft=0.2))
    p.append(cushion("Details", (W + 0.1, L * 0.55, 0.34), (0, -L * 0.2, 1.64), soft=0.35))
    for x in (-1.4, 1.4):
        p.append(cushion("Main", (2.3, 1.05, 0.55), (x, L / 2 - 0.9, 1.9), soft=0.4))
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        for y in (-L / 2 + 0.1, L / 2 - 0.1):
            p.append(cyl("Trim", 0.12, 7.0, (x, y, 0), 16, 0.03))
    for y in (-L / 2 + 0.1, L / 2 - 0.1):
        p.append(box("Trim", (W, 0.15, 0.15), (0, y, 6.95), 0.03))
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        p.append(box("Trim", (0.15, L, 0.15), (x, 0, 6.95), 0.03))
    # sheer drapes tied at the four posts, and a canopy top
    p.append(box("Glass", (W - 0.2, L - 0.2, 0.05), (0, 0, 6.85), 0.0))
    for x in (-W / 2 + 0.35, W / 2 - 0.35):
        for y in (-L / 2 + 0.35, L / 2 - 0.35):
            p.append(cyl("Details", 0.32, 5.0, (x, y, 1.8), 16, 0.1, r2=0.18))
    p.append(box("Details", (W + 0.3, 0.5, 3.0), (0, L / 2 + 0.1, 1.9), 0.18))   # padded headboard
    return p

def floor_bed():
    W, L = 4.0, 6.6
    p = [cushion("Main", (W, L, 0.55), (0, 0, 0.28), soft=0.25)]
    p.append(cushion("Details", (W + 0.1, L * 0.6, 0.3), (0, -L * 0.15, 0.62), rot=(0, 0.03, 0), soft=0.4))
    p.append(cushion("Main", (W - 1.0, 1.0, 0.45), (0, L / 2 - 0.8, 0.75), soft=0.45))
    p.append(box("Trim", (W + 0.4, L + 0.4, 0.06), (0, 0, 0.03), 0.03))       # a tatami-ish mat
    return p

def daybed():
    W, D = 6.6, 3.0
    p = [box("Trim", (W, D, 0.6), (0, 0, 0.6), 0.08)]
    _legs(p, W - 0.2, D - 0.2, 0.32, 0.2, "Trim", 0.08)
    p.append(cushion("Main", (W - 0.3, D - 0.3, 0.55), (0, 0, 1.15), soft=0.22))
    p.append(box("Trim", (W, 0.25, 1.6), (0, D / 2 - 0.12, 1.6), 0.08))
    for s in (-1, 1):
        p.append(box("Trim", (0.25, D, 1.4), (s * (W / 2 - 0.12), 0, 1.5), 0.08))
    for i in (-1, 0, 1):
        p.append(cushion("Details", (1.4, 0.4, 1.0), (i * 1.9, D / 2 - 0.55, 1.85), rot=(0.3, 0, 0), soft=0.45))
    return p

# ---------------------------------------------------------------- tables

def dining_table():
    W, D, H = 5.0, 3.0, 2.6
    p = [box("Main", (W, D, 0.2), (0, 0, H), 0.06)]
    _legs(p, W, D, H, 0.35, "Trim", 0.12)
    p.append(cyl("Glass", 0.3, 0.8, (0, 0, H + 0.1), 24, 0.03, r2=0.22))   # a vase
    for i, a in enumerate((0, 1.2, 2.4)):
        p.append(sphere("Details", 0.18, (math.cos(a) * 0.15, math.sin(a) * 0.15, H + 1.1 + i * 0.05)))
    return p

def low_table():
    W, D, H = 3.6, 2.4, 1.2
    p = [box("Main", (W, D, 0.18), (0, 0, H), 0.08)]
    for x in (-W / 2 + 0.3, W / 2 - 0.3):
        p.append(box("Trim", (0.25, D - 0.3, H - 0.1), (x, 0, (H - 0.1) / 2), 0.05))
    p.append(cyl("Details", 0.28, 0.1, (-0.8, 0.2, H + 0.09), 24, 0.03))   # a tea cup and saucer
    p.append(cyl("Details", 0.18, 0.3, (-0.8, 0.2, H + 0.19), 24, 0.03))
    return p

def nightstand():
    W, D, H = 1.8, 1.6, 2.2
    p = [box("Main", (W, D, H - 0.3), (0, 0, (H - 0.3) / 2 + 0.3), 0.08)]
    _legs(p, W - 0.2, D - 0.2, 0.32, 0.15, "Trim", 0.06)
    for z in (0.85, 1.6):
        p.append(box("Main", (W - 0.25, 0.06, 0.6), (0, -D / 2 - 0.01, z), 0.03))
        p.append(sphere("Trim", 0.07, (0, -D / 2 - 0.08, z)))
    p.append(cyl("Details", 0.22, 0.35, (0.45, 0.1, H), 24, 0.03))   # a little clock
    return p

def console_table():
    W, D, H = 4.4, 1.2, 2.8
    p = [box("Main", (W, D, 0.15), (0, 0, H), 0.05)]
    p.append(box("Main", (W - 0.3, D - 0.15, 0.1), (0, 0, 0.6), 0.03))
    for x in (-W / 2 + 0.15, W / 2 - 0.15):
        p.append(box("Trim", (0.14, D - 0.1, H), (x, 0, H / 2), 0.03))
    for i, x in enumerate((-1.3, -0.95, -0.6)):
        p.append(box("Details", (0.3, D - 0.4, 0.12), (x + 0.6, 0, H + 0.13 + i * 0.12), 0.02))  # a stack of albums
    p.append(sphere("Details", 0.3, (1.3, 0, H + 0.4), (1, 1, 1.4)))
    return p

def cafe_table():
    p = [cyl("Main", 1.2, 0.12, (0, 0, 2.5), 40, 0.04)]
    p.append(cyl("Metal", 0.08, 2.5, (0, 0, 0), 16, 0.02))
    p.append(cyl("Trim", 0.6, 0.1, (0, 0, 0), 32, 0.03))
    p.append(cyl("Details", 0.17, 0.4, (0.3, 0.2, 2.62), 20, 0.03))        # an iced coffee
    p.append(cyl("Light", 0.03, 0.5, (0.36, 0.2, 2.9), 6, 0.0))
    return p

def gaming_desk():
    W, D, H = 5.2, 2.4, 2.5
    p = [box("Main", (W, D, 0.16), (0, 0, H), 0.05)]
    for x in (-W / 2 + 0.3, W / 2 - 0.3):
        p.append(box("Dark", (0.2, D - 0.3, 0.15), (x, 0, 0.08), 0.04))
        p.append(box("Dark", (0.15, 0.15, H - 0.1), (x, 0.2, H / 2), 0.03, rot=(0.2, 0, 0)))
    p.append(box("Light", (W - 0.2, 0.05, 0.06), (0, -D / 2 + 0.05, H - 0.12), 0.0))   # RGB edge
    for x, yaw in ((-1.25, 0.25), (1.25, -0.25)):
        p.append(box("Dark", (2.3, 0.12, 1.35), (x, 0.55, H + 1.25), 0.04, rot=(0, 0, yaw)))
        p.append(box("Light", (2.15, 0.02, 1.2), (x - math.sin(yaw) * 0.07, 0.48, H + 1.25), 0.0, rot=(0, 0, yaw)))
        p.append(box("Dark", (0.15, 0.15, 0.6), (x, 0.65, H + 0.35), 0.03))
    p.append(box("Dark", (2.0, 0.65, 0.1), (0, -0.4, H + 0.12), 0.03))         # keyboard
    p.append(box("Details", (1.6, 1.3, 0.03), (1.6, -0.4, H + 0.1), 0.01))      # mouse pad
    p.append(sphere("Dark", 0.15, (1.6, -0.4, H + 0.15), (0.8, 1.2, 0.5)))
    return p

# ---------------------------------------------------------------- storage

def wardrobe():
    W, D, H = 4.0, 2.0, 6.6
    p = [box("Main", (W, D, H - 0.3), (0, 0, (H - 0.3) / 2 + 0.3), 0.08)]
    _legs(p, W - 0.2, D - 0.2, 0.32, 0.2, "Trim", 0.08)
    p.append(box("Main", (W + 0.15, D + 0.15, 0.2), (0, 0, H), 0.05))
    for s in (-1, 1):
        p.append(box("Details", (W / 2 - 0.25, 0.06, H - 1.2), (s * (W / 4), -D / 2 - 0.01, H / 2 + 0.15), 0.03))
        p.append(box("Trim", (0.08, 0.1, 0.8), (s * 0.2, -D / 2 - 0.1, H / 2 + 0.3), 0.03))
    return p

def cube_shelf():
    W, D, H = 4.2, 1.3, 4.2
    p = []
    for i in range(4):
        x = -W / 2 + 0.08 + i * (W - 0.16) / 3
        p.append(box("Main", (0.16, D, H), (x, 0, H / 2), 0.03))
    for i in range(4):
        z = 0.08 + i * (H - 0.16) / 3
        p.append(box("Main", (W, D, 0.16), (0, 0, z), 0.03))
    p.append(box("Trim", (W, 0.05, H), (0, D / 2 - 0.03, H / 2), 0.0))
    # fabric bins in some cubes
    for (cx, cz) in ((-1, 0), (1, 0), (0, 1), (-1, 2)):
        p.append(cushion("Details", (1.1, D - 0.2, 1.0), (cx * 1.36, -0.05, 0.65 + cz * 1.36), soft=0.15))
    return p

def album_shelf():
    """A shelf of K-pop albums, spines out in pastel colours."""
    W, D, H = 3.6, 1.0, 5.0
    p = []
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        p.append(box("Main", (0.16, D, H), (x, 0, H / 2), 0.04))
    for z in (0.08, 1.3, 2.5, 3.7, H - 0.08):
        p.append(box("Main", (W, D, 0.16), (0, 0, z), 0.04))
    rnd = random.Random(7)
    for z in (0.16, 1.38, 2.58, 3.78):
        x = -W / 2 + 0.25
        while x < W / 2 - 0.3:
            w = rnd.uniform(0.15, 0.3)
            slot = rnd.choice(["Details", "Trim", "Details", "Light"])
            slot = "Details" if slot == "Light" else slot
            p.append(box(slot, (w, D * 0.85, 1.0), (x + w / 2, -0.03, z + 0.5), 0.015))
            x += w + 0.015
    return p

def tv_stand():
    W, D, H = 5.0, 1.6, 1.8
    p = [box("Main", (W, D, H - 0.3), (0, 0, (H - 0.3) / 2 + 0.3), 0.08)]
    _legs(p, W - 0.3, D - 0.2, 0.32, 0.15, "Trim", 0.07)
    for x in (-1.7, 0, 1.7):
        p.append(box("Details", (1.5, 0.06, 1.1), (x, -D / 2 - 0.01, 1.05), 0.03))
    return p

def ladder_shelf():
    W, D, H = 2.4, 1.6, 5.6
    p = []
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        p.append(box("Trim", (0.14, 0.14, H + 0.2), (x, 0.2, H / 2), 0.03, rot=(-0.28, 0, 0)))
    for i, z in enumerate((0.6, 1.9, 3.2, 4.5)):
        d = 1.5 - i * 0.3
        y = 0.2 - (z - H / 2) * math.tan(0.28) - d / 2 + 0.3
        p.append(box("Main", (W - 0.1, d, 0.12), (0, y + 0.3, z), 0.03))
    p.append(cyl("Leaf", 0.25, 0.4, (0.5, 0.2, 4.56), 16, 0.05))
    p.append(cyl("Details", 0.3, 0.45, (-0.5, -0.25, 1.96), 20, 0.04))
    return p

def clothes_rack():
    W, D, H = 4.4, 1.6, 5.0
    p = []
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        p.append(cyl("Metal", 0.06, H, (x, 0, 0), 12, 0.01))
        p.append(box("Metal", (0.1, D, 0.1), (x, 0, 0.05), 0.02))
    p.append(cyl("Metal", 0.06, W, (-W / 2, 0, H - 0.1), 12, 0.01, rot=(0, PI / 2, 0)))
    rnd = random.Random(3)
    for i in range(7):
        x = -W / 2 + 0.55 + i * 0.55
        slot = rnd.choice(["Main", "Details", "Trim"])
        p.append(cushion(slot, (0.15, 1.3, 2.4), (x, 0, H - 1.5), soft=0.3))
    return p

# ---------------------------------------------------------------- lighting

def table_lamp():
    p = [cyl("Main", 0.45, 1.1, (0, 0, 0), 32, 0.2, r2=0.3)]
    p.append(cyl("Metal", 0.05, 0.4, (0, 0, 1.05), 12, 0.01))
    p.append(cyl("Details", 0.6, 0.75, (0, 0, 1.4), 32, 0.02, r2=0.4))
    p.append(sphere("Light", 0.2, (0, 0, 1.55)))
    return p

def moon_lamp():
    return [cyl("Trim", 0.5, 0.25, (0, 0, 0), 32, 0.06), cyl("Metal", 0.06, 0.3, (0, 0, 0.25), 12, 0.01), sphere("Light", 0.8, (0, 0, 1.35), segs=32)]

def lava_lamp():
    p = [cyl("Main", 0.38, 0.6, (0, 0, 0), 24, 0.04, r2=0.2)]
    p.append(cyl("Glass", 0.2, 1.1, (0, 0, 0.6), 24, 0.04, r2=0.32))
    p.append(sphere("Light", 0.14, (0, 0, 0.9)))
    p.append(sphere("Light", 0.11, (0.05, 0, 1.35)))
    p.append(cyl("Main", 0.3, 0.3, (0, 0, 1.7), 24, 0.04, r2=0.12))
    return p

def mushroom_lamp():
    p = [cyl("Main", 0.25, 1.1, (0, 0, 0), 24, 0.08, r2=0.18)]
    p.append(sphere("Details", 0.7, (0, 0, 1.15), (1, 1, 0.65), 32))
    p.append(cyl("Light", 0.62, 0.04, (0, 0, 1.08), 32, 0.0))
    for a in (0.3, 2.1, 4.0):
        p.append(sphere("Main", 0.1, (math.cos(a) * 0.4, math.sin(a) * 0.4, 1.58)))
    return p

def paper_lantern():
    p = [cyl("Trim", 0.6, 0.12, (0, 0, 0), 24, 0.04)]
    p.append(cyl("Trim", 0.06, 3.2, (0, 0, 0.1), 12, 0.01))
    p.append(sphere("Light", 0.85, (0, 0, 4.2), (1, 1, 1.15), 32))
    for i in range(5):
        p.append(torus("Main", 0.85 * math.sqrt(max(0.02, 1 - ((i - 2) * 0.38) ** 2)), 0.03, (0, 0, 4.2 + (i - 2) * 0.38 * 0.97), seg=32, ring=6))
    return p

def neon_star():
    p = [_star("Light", 1.25, 0.5, 0.12, (0, -0.2, 1.5), rot=(PI / 2, 0, 0))]
    p.append(box("Glass", (3.0, 0.08, 3.0), (0, -0.05, 1.5), 0.15))
    return p

def neon_cloud():
    xs = [(-1.1, 0, 0.6), (0, 0.25, 0.85), (1.1, 0, 0.6), (-0.5, -0.35, 0.55), (0.5, -0.35, 0.55)]
    p = [cyl("Light", r, 0.12, (x, -0.2, 1.3 + y), 40, 0.02, rot=(PI / 2, 0, 0)) for x, y, r in xs]
    p.append(box("Glass", (3.8, 0.08, 2.4), (0, -0.05, 1.3), 0.15))
    return p

def wall_sconce():
    p = [box("Trim", (0.5, 0.12, 0.9), (0, -0.06, 0.8), 0.04)]
    p.append(tube("Metal", [(0, -0.1, 0.8), (0, -0.5, 1.0)], 0.04))
    p.append(cyl("Details", 0.32, 0.5, (0, -0.55, 0.9), 24, 0.02, r2=0.22))
    p.append(sphere("Light", 0.15, (0, -0.55, 1.05)))
    return p

# ---------------------------------------------------------------- plants

def snake_plant():
    p = [cyl("Main", 0.65, 1.1, (0, 0, 0), 32, 0.05, r2=0.55)]
    p.append(cyl("Soil", 0.58, 0.05, (0, 0, 1.02), 32, 0.0))
    rnd = random.Random(5)
    for i in range(9):
        a = i * 2 * PI / 9 + rnd.uniform(-0.2, 0.2)
        h = rnd.uniform(1.6, 2.5)
        p.append(box("Leaf", (0.28, 0.06, h), (math.cos(a) * 0.25, math.sin(a) * 0.25, 1.05 + h / 2), 0.03, rot=(math.sin(a) * 0.15, -math.cos(a) * 0.15, a)))
    return p

def fiddle_fig():
    p = [cyl("Main", 0.9, 1.6, (0, 0, 0), 40, 0.06, r2=0.75)]
    p.append(cyl("Soil", 0.85, 0.05, (0, 0, 1.5), 40, 0.0))
    p.append(tube("Trim", [(0, 0, 1.5), (0.1, 0, 3.0), (-0.1, 0.05, 4.4), (0, 0, 5.4)], 0.08))
    rnd = random.Random(9)
    for i in range(16):
        z = 3.0 + i * 0.17
        yaw = i * 2.3
        p.append(leaf("Leaf", (math.cos(yaw) * 0.15, math.sin(yaw) * 0.15, z), rnd.uniform(0.9, 1.2), 0.45, yaw - PI / 2, rnd.uniform(0.3, 0.8)))
    return p

def hanging_plant():
    """Wall: a pot on a wall hook with trailing vines."""
    p = [tube("Metal", [(0, 0, 3.3), (0, -0.6, 3.3), (0, -0.6, 3.1)], 0.04)]
    for a in (0, 2.1, 4.2):
        p.append(tube("Dark", [(0, -0.6, 3.1), (math.cos(a) * 0.45, -0.6 + math.sin(a) * 0.45, 2.2)], 0.015))
    p.append(cyl("Main", 0.5, 0.55, (0, -0.6, 1.8), 32, 0.05, r2=0.38))
    rnd = random.Random(2)
    for i in range(6):
        a = i * 2 * PI / 6
        pts = [(math.cos(a) * (0.35 + t * 0.15), -0.6 + math.sin(a) * (0.35 + t * 0.15), 2.3 - t * rnd.uniform(1.6, 2.2)) for t in [j / 6 for j in range(7)]]
        p.append(tube("Leaf", pts, 0.035))
        for x, y, z in pts[1::2]:
            p.append(sphere("Leaf", 0.12, (x, y, z), (1, 1, 0.5)))
    return p

def succulents():
    p = [box("Main", (2.4, 0.9, 0.55), (0, 0, 0.28), 0.08)]
    p.append(box("Soil", (2.2, 0.75, 0.05), (0, 0, 0.55), 0.0))
    for x in (-0.75, 0, 0.75):
        for i in range(6):
            a = i * PI / 3
            p.append(sphere("Leaf", 0.13, (x + math.cos(a) * 0.15, math.sin(a) * 0.15, 0.68), (1.6, 0.9, 0.7)))
        p.append(sphere("Leaf", 0.12, (x, 0, 0.78)))
    p.append(sphere("Details", 0.08, (0.75, 0, 0.92)))
    return p

def tulip_vase():
    p = [cyl("Main", 0.42, 0.9, (0, 0, 0), 32, 0.08, r2=0.28)]
    for i, a in enumerate((0, 1.25, 2.5, 3.75, 5.0)):
        x, y = math.cos(a) * 0.12, math.sin(a) * 0.12
        h = 1.9 + (i % 2) * 0.25
        p.append(tube("Leaf", [(x, y, 0.8), (x * 3, y * 3, h)], 0.025))
        p.append(sphere("Details", 0.17, (x * 3, y * 3, h + 0.12), (1, 1, 1.4)))
    return p

def palm():
    p = [cyl("Main", 1.0, 1.4, (0, 0, 0), 40, 0.06, r2=0.85)]
    p.append(cyl("Soil", 0.9, 0.05, (0, 0, 1.33), 40, 0.0))
    p.append(cyl("Trim", 0.18, 2.6, (0, 0, 1.3), 16, 0.03, r2=0.12))
    for i in range(8):
        yaw = i * 2 * PI / 8
        p.append(leaf("Leaf", (0, 0, 3.8), 2.4, 0.5, yaw - PI / 2, 0.9))
    return p

# ---------------------------------------------------------------- rugs

def rug_checker():
    p = [box("Main", (7.0, 5.0, 0.07), (0, 0, 0.035), 0.03)]
    for i in range(7):
        for j in range(5):
            if (i + j) % 2 == 0:
                p.append(box("Details", (0.96, 0.96, 0.02), (-3 + i, -2 + j, 0.075), 0.0))
    return p

def rug_star():
    return [_star("Main", 3.2, 1.45, 0.07, (0, 0, 0)), _star("Details", 2.5, 1.1, 0.03, (0, 0, 0.06))]

def rug_cloud():
    xs = [(-2.2, -0.4, 1.4), (-0.8, 0.5, 1.8), (1.0, 0.4, 1.6), (2.3, -0.4, 1.3), (0, -0.7, 1.5)]
    return [cyl("Main", r, 0.07, (x, y, 0), 48, 0.03) for x, y, r in xs] + [cyl("Details", r * 0.82, 0.02, (x, y, 0.06), 48, 0.0) for x, y, r in xs]

def rug_runner():
    p = [box("Main", (3.0, 9.0, 0.07), (0, 0, 0.035), 0.03)]
    for y in (-3.6, -1.2, 1.2, 3.6):
        p.append(box("Details", (2.4, 0.5, 0.02), (0, y, 0.075), 0.0))
    p.append(box("Details", (0.3, 8.4, 0.02), (0, 0, 0.075), 0.0))
    return p

# ---------------------------------------------------------------- decor

def wall_tv():
    """Wall: a flat TV showing a music video."""
    return [box("Dark", (4.8, 0.2, 2.8), (0, -0.1, 1.4), 0.04), box("Light", (4.6, 0.02, 2.6), (0, -0.21, 1.4), 0.0)]

def gaming_pc():
    p = [box("Dark", (1.0, 2.2, 2.4), (0, 0, 1.25), 0.06)]
    _legs(p, 0.9, 2.0, 0.1, 0.12, "Dark", 0.05)
    p.append(box("Glass", (0.03, 1.9, 2.0), (-0.51, 0, 1.3), 0.0))
    for z in (0.8, 1.5):
        p.append(torus("Light", 0.32, 0.04, (-0.45, 0.2, z), (0, PI / 2, 0)))
    p.append(box("Light", (0.04, 0.05, 2.0), (-0.48, -0.95, 1.3), 0.0))
    return p

def keyboard_piano():
    W = 4.4
    p = [box("Main", (W, 1.2, 0.35), (0, 0, 2.5), 0.06)]
    p.append(box("Details", (W - 0.4, 0.6, 0.05), (0, -0.2, 2.7), 0.0))       # white keys
    for i in range(22):
        if i % 7 not in (2, 6):
            p.append(box("Dark", (0.08, 0.35, 0.06), (-W / 2 + 0.35 + i * 0.17, -0.05, 2.75), 0.0))
    for s in (-1, 1):
        p.append(box("Trim", (0.12, 1.1, 2.3), (s * 1.6, 0.2, 1.15), 0.03, rot=(0, s * 0.2, 0)))
    p.append(box("Trim", (3.6, 0.12, 0.12), (0, 0.2, 1.1), 0.03))
    return p

def mic_stand():
    p = [cyl("Metal", 0.6, 0.08, (0, 0, 0), 32, 0.03)]
    p.append(cyl("Metal", 0.05, 4.4, (0, 0, 0.08), 12, 0.01))
    p.append(tube("Metal", [(0, 0, 4.4), (0, -0.4, 4.8)], 0.035))
    p.append(cyl("Dark", 0.08, 0.6, (0, -0.4, 4.75), 16, 0.02, rot=(-0.8, 0, 0)))
    p.append(sphere("Details", 0.17, (0, -0.85, 5.15)))
    return p

def plush_bear():
    p = [sphere("Main", 0.9, (0, 0, 0.85), (1, 0.9, 1))]
    p.append(sphere("Main", 0.7, (0, -0.05, 2.15)))
    for s in (-1, 1):
        p.append(sphere("Main", 0.25, (s * 0.5, -0.05, 2.75)))
        p.append(sphere("Details", 0.14, (s * 0.5, -0.17, 2.75)))
        p.append(sphere("Main", 0.35, (s * 0.85, -0.25, 1.2), (0.8, 0.8, 1.2)))
        p.append(sphere("Main", 0.38, (s * 0.5, -0.65, 0.35), (0.9, 1.2, 0.8)))
    p.append(sphere("Details", 0.25, (0, -0.65, 2.05), (1, 0.6, 0.8)))
    p.append(sphere("Dark", 0.07, (0, -0.8, 2.13)))
    for s in (-1, 1):
        p.append(sphere("Dark", 0.08, (s * 0.25, -0.6, 2.35)))
    p.append(torus("Details", 0.42, 0.08, (0, -0.05, 1.6)))      # a ribbon
    return p

def plush_bunny():
    p = [sphere("Main", 0.65, (0, 0, 0.65), (1, 0.9, 1))]
    p.append(sphere("Main", 0.55, (0, -0.05, 1.65)))
    for s in (-1, 1):
        p.append(sphere("Main", 0.2, (s * 0.22, 0, 2.45), (0.8, 0.5, 2.0)))
        p.append(sphere("Details", 0.12, (s * 0.22, -0.08, 2.45), (0.8, 0.4, 1.8)))
        p.append(sphere("Dark", 0.06, (s * 0.2, -0.5, 1.75)))
        p.append(sphere("Details", 0.09, (s * 0.32, -0.45, 1.55)))
    return p

def aquarium():
    W, D = 3.6, 1.4
    p = [box("Trim", (W, D, 1.8), (0, 0, 0.9), 0.06)]
    p.append(box("Glass", (W - 0.1, D - 0.1, 1.8), (0, 0, 2.8), 0.04))
    p.append(box("Trim", (W, D, 0.15), (0, 0, 3.75), 0.04))
    p.append(box("Light", (W - 0.3, 0.06, 0.04), (0, 0, 3.65), 0.0))
    p.append(box("Details", (W - 0.2, D - 0.2, 0.2), (0, 0, 1.95), 0.04))      # sand
    for x in (-1.1, 0.9):
        p.append(tube("Leaf", [(x, 0.2, 2.0), (x + 0.1, 0.25, 2.8), (x - 0.05, 0.2, 3.3)], 0.06))
    for x, z in ((-0.3, 2.9), (0.6, 2.5), (0.2, 3.2)):
        p.append(sphere("Light", 0.15, (x, -0.1, z), (1.6, 0.5, 1)))
    return p

def wall_shelf():
    """Wall: a floating shelf with a few things on it."""
    p = [box("Main", (3.6, 1.0, 0.16), (0, -0.5, 0.1), 0.04)]
    p.append(cyl("Leaf", 0.25, 0.4, (-1.2, -0.5, 0.18), 16, 0.05))
    for i, x in enumerate((-0.2, 0.05, 0.3)):
        p.append(box("Details", (0.2, 0.7, 0.9), (x, -0.5, 0.63), 0.02))
    p.append(sphere("Trim", 0.25, (1.2, -0.5, 0.45)))
    return p

def fan_banner():
    """Wall: a slogan banner like the ones fans hold up at concerts."""
    p = [box("Main", (5.0, 0.05, 1.6), (0, -0.05, 1.0), 0.0)]
    for x in (-2.6, 2.6):
        p.append(cyl("Metal", 0.05, 2.0, (x, -0.1, 0.0), 12, 0.01))
    p.append(box("Details", (4.6, 0.02, 0.18), (0, -0.09, 1.6), 0.0))
    p.append(box("Details", (4.6, 0.02, 0.18), (0, -0.09, 0.4), 0.0))
    for i in range(5):
        p.append(heart_slab("Trim", 0.018, 0.03, (-1.6 + i * 0.8, -0.09, 1.0), rot=(PI / 2, 0, 0)))
    return p

def easel():
    p = []
    for s in (-1, 1):
        p.append(box("Trim", (0.12, 0.12, 5.0), (s * 0.7, 0, 2.4), 0.02, rot=(0, s * -0.12, 0)))
    p.append(box("Trim", (0.12, 0.12, 4.6), (0, 0.8, 2.2), 0.02, rot=(0.25, 0, 0)))
    p.append(box("Trim", (1.8, 0.4, 0.1), (0, -0.1, 1.6), 0.02))
    p.append(box("Main", (1.9, 0.08, 2.4), (0, -0.15, 2.85), 0.02, rot=(-0.08, 0, 0)))
    p.append(heart_slab("Details", 0.035, 0.02, (0, -0.2, 2.9), rot=(PI / 2 - 0.08, 0, 0)))
    return p

def pegboard():
    """Wall: a pegboard with photocards, a cap and a tote."""
    p = [box("Main", (4.0, 0.12, 3.0), (0, -0.06, 1.5), 0.03)]
    for i in range(9):
        for j in range(7):
            p.append(cyl("Dark", 0.035, 0.02, (-1.8 + i * 0.45, -0.12, 0.2 + j * 0.44), 8, 0.0, rot=(PI / 2, 0, 0)))
    p.append(box("Trim", (1.4, 0.4, 0.08), (-0.9, -0.3, 1.2), 0.02))
    p.append(sphere("Details", 0.4, (1.1, -0.35, 2.1), (1, 0.8, 0.6)))
    p.append(cushion("Details", (1.0, 0.15, 1.1), (1.1, -0.2, 0.9), soft=0.2))
    return p

def xmas_tree():
    p = [cyl("Details", 0.6, 0.7, (0, 0, 0), 24, 0.05)]
    p.append(cyl("Trim", 0.15, 0.6, (0, 0, 0.6), 12, 0.02))
    for i, (r, z) in enumerate(((1.45, 1.0), (1.15, 2.3), (0.8, 3.5))):
        p.append(cyl("Leaf", r, 1.7, (0, 0, z), 32, 0.05, r2=0.15))
    rnd = random.Random(11)
    for i in range(16):
        a = rnd.uniform(0, 2 * PI)
        z = rnd.uniform(1.3, 4.4)
        r = (1.45 - (z - 1.0) * 0.32) * 0.95
        p.append(sphere("Light" if i % 2 else "Details", 0.11, (math.cos(a) * r, math.sin(a) * r, z)))
    p.append(_star("Light", 0.4, 0.17, 0.1, (0, -0.05, 5.6), rot=(PI / 2, 0, 0)))
    return p

# ---------------------------------------------------------------- card furniture

def card_lectern():
    """An open binder on a lectern: 2 cards."""
    p = [cyl("Trim", 0.6, 0.1, (0, 0, 0), 32, 0.03)]
    p.append(box("Trim", (0.2, 0.2, 2.6), (0, 0.2, 1.3), 0.04))
    p.append(box("Main", (2.4, 1.3, 0.12), (0, 0, 2.95), 0.03, rot=(0.45, 0, 0)))
    p.append(box("Details", (2.2, 1.1, 0.05), (0, -0.04, 3.04), 0.02, rot=(0.45, 0, 0)))
    return p

def acrylic_trio():
    """3 cards on little acrylic stands on a low plinth."""
    p = [box("Main", (3.0, 1.1, 0.9), (0, 0, 0.45), 0.06)]
    for x in (-1.0, 0, 1.0):
        p.append(box("Glass", (0.75, 0.3, 0.12), (x, 0, 0.96), 0.03))
    p.append(box("Light", (2.8, 0.04, 0.04), (0, -0.56, 0.86), 0.0))
    return p

def card_ledge():
    """Wall: a picture ledge with 4 cards leaning on it."""
    p = [box("Main", (6.0, 0.6, 0.14), (0, -0.3, 0.07), 0.03)]
    p.append(box("Main", (6.0, 0.08, 0.25), (0, -0.56, 0.2), 0.02))
    return p

def hex_frames():
    """Wall: 3 hexagon frames, a card in each."""
    p = []
    for x, z in ((-1.4, 1.1), (0, 1.9), (1.4, 1.1)):
        p.append(cyl("Main", 0.85, 0.2, (x, 0, z), 6, 0.04, rot=(PI / 2, PI / 6, 0)))
        p.append(cyl("Details", 0.7, 0.05, (x, -0.2, z), 6, 0.0, rot=(PI / 2, PI / 6, 0)))
    return p

def card_tower():
    """A tall display: 3 cards one above the other, lit from the top."""
    p = [box("Main", (1.6, 1.4, 0.4), (0, 0, 0.2), 0.06)]
    p.append(box("Main", (1.6, 0.25, 5.2), (0, 0.55, 2.8), 0.05))
    for z in (1.0, 2.6, 4.2):
        p.append(box("Trim", (1.5, 0.6, 0.08), (0, 0.15, z - 0.85), 0.02))
    p.append(box("Main", (1.7, 1.0, 0.2), (0, 0.3, 5.5), 0.05))
    p.append(box("Light", (1.3, 0.05, 0.04), (0, -0.1, 5.38), 0.0))
    return p

ITEMS = {
    "Loveseat": loveseat, "GamingChair": gaming_chair, "EggChair": egg_chair, "Pouf": pouf, "FloorSofa": floor_sofa,
    "BarStool": bar_stool, "RockingChair": rocking_chair,
    "BunkBed": bunk_bed, "CanopyBed": canopy_bed, "FloorBed": floor_bed, "Daybed": daybed,
    "DiningTable": dining_table, "LowTable": low_table, "Nightstand": nightstand, "ConsoleTable": console_table,
    "CafeTable": cafe_table, "GamingDesk": gaming_desk,
    "Wardrobe": wardrobe, "CubeShelf": cube_shelf, "AlbumShelf": album_shelf, "TVStand": tv_stand,
    "LadderShelf": ladder_shelf, "ClothesRack": clothes_rack,
    "TableLamp": table_lamp, "MoonLamp": moon_lamp, "LavaLamp": lava_lamp, "MushroomLamp": mushroom_lamp,
    "PaperLantern": paper_lantern, "NeonStar": neon_star, "NeonCloud": neon_cloud, "WallSconce": wall_sconce,
    "SnakePlant": snake_plant, "FiddleFig": fiddle_fig, "HangingPlant": hanging_plant, "Succulents": succulents,
    "TulipVase": tulip_vase, "Palm": palm,
    "RugChecker": rug_checker, "RugStar": rug_star, "RugCloud": rug_cloud, "RugRunner": rug_runner,
    "WallTV": wall_tv, "GamingPC": gaming_pc, "KeyboardPiano": keyboard_piano, "MicStand": mic_stand,
    "PlushBear": plush_bear, "PlushBunny": plush_bunny, "Aquarium": aquarium, "WallShelf": wall_shelf,
    "FanBanner": fan_banner, "Easel": easel, "Pegboard": pegboard, "XmasTree": xmas_tree,
    "CardLectern": card_lectern, "AcrylicTrio": acrylic_trio, "CardLedge": card_ledge, "HexFrames": hex_frames, "CardTower": card_tower,
}
