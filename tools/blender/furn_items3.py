# Fan room furniture, pack 3: ceiling lights and LED pieces (design board "121 · Fan room ·
# ceiling lights & LED types"). Same helpers as furn_items, but:
#   ceiling pieces: the origin is where it hangs from the ceiling, everything below Z = 0
#   LED pieces (wall): back on Y = 0, centred on X and Z (they turn about their middle), and
#                     each light bit is its own slot L1, L2, … so effects can run along them
import math
from furn_lib import box, cushion, cyl, tube, sphere, torus, heart_slab
from furn_items2 import _star

PI = math.pi

def _cord(length, slot="Dark"):
    return [cyl("Metal", 0.35, 0.12, (0, 0, -0.12), 24, 0.03), cyl(slot, 0.04, length, (0, 0, -length), 8, 0.0)]

# ---------------------------------------------------------------- ceiling lights

def round_spot():
    return [cyl("Main", 0.75, 0.25, (0, 0, -0.25), 32, 0.08), cyl("Light", 0.55, 0.05, (0, 0, -0.29), 32, 0.0)]

def pendant_bulb():
    p = _cord(2.2)
    p.append(cyl("Trim", 0.18, 0.4, (0, 0, -2.6), 16, 0.04))
    p.append(sphere("Light", 0.38, (0, 0, -2.95), (1, 1, 1.15)))
    return p

def rattan_pendant():
    p = _cord(1.6)
    p.append(cyl("Main", 1.25, 1.1, (0, 0, -2.8), 32, 0.06, r2=0.22))
    for z in (-2.55, -2.25, -1.95):
        r = 0.22 + (1.25 - 0.22) * ((-1.7 - z) / 1.1)
        p.append(torus("Trim", r + 0.02, 0.035, (0, 0, z), seg=40, ring=6))
    p.append(cyl("Light", 0.95, 0.04, (0, 0, -2.84), 32, 0.0))
    return p

def ceiling_lantern():
    p = _cord(1.0)
    p.append(sphere("Light", 1.0, (0, 0, -2.1), (1, 1, 1.05), 32))
    for i in range(5):
        z = -2.1 + (i - 2) * 0.38
        r = 1.0 * math.sqrt(max(0.02, 1 - ((i - 2) * 0.38) ** 2)) + 0.02
        p.append(torus("Main", r, 0.03, (0, 0, z), seg=32, ring=6))
    return p

def cloud_light():
    p = []
    for x in (-0.7, 0.7):
        p.append(cyl("Metal", 0.03, 0.8, (x, 0, -0.8), 6, 0.0))
    for x, z, r in ((-0.9, -1.3, 0.55), (0, -1.1, 0.75), (0.9, -1.3, 0.55), (-0.45, -1.55, 0.5), (0.45, -1.55, 0.5)):
        p.append(sphere("Light", r, (x, 0, z), (1, 0.75, 0.9)))
    return p

def star_cluster():
    p = [cyl("Metal", 0.6, 0.1, (0, 0, -0.1), 24, 0.03)]
    for x, y, drop, s in ((-0.6, 0, 1.6, 0.42), (0.1, 0.3, 2.4, 0.5), (0.6, -0.25, 1.2, 0.36), (-0.1, -0.4, 2.0, 0.32)):
        p.append(cyl("Dark", 0.025, drop, (x, y, -drop), 6, 0.0))
        p.append(_star("Light", s, s * 0.45, 0.12, (x, y + 0.06, -drop - s * 0.9), rot=(PI / 2, 0, 0)))
    return p

def chandelier():
    p = _cord(1.0, "Metal")
    p.append(cyl("Trim", 0.12, 1.2, (0, 0, -2.2), 16, 0.03))
    p.append(torus("Trim", 1.2, 0.07, (0, 0, -2.0), seg=48, ring=8))
    p.append(torus("Trim", 0.7, 0.06, (0, 0, -1.55), seg=40, ring=8))
    for i in range(6):
        a = i * PI / 3
        x, y = math.cos(a) * 1.2, math.sin(a) * 1.2
        p.append(tube("Trim", [(0, 0, -2.0), (x * 0.6, y * 0.6, -2.15), (x, y, -2.0)], 0.04))
        p.append(cyl("Main", 0.08, 0.5, (x, y, -1.96), 12, 0.02))
        p.append(sphere("Light", 0.1, (x, y, -1.38), (1, 1, 1.6)))
        p.append(sphere("Glass", 0.11, (x * 0.85, y * 0.85, -2.45), (1, 1, 1.5)))
    for i in range(6):
        a = i * PI / 3 + PI / 6
        p.append(sphere("Glass", 0.09, (math.cos(a) * 0.5, math.sin(a) * 0.5, -2.6), (1, 1, 1.5)))
    p.append(sphere("Glass", 0.16, (0, 0, -2.6), (1, 1, 1.6)))
    return p

def disco_ball():
    p = _cord(1.4, "Metal")
    p.append(sphere("Spin", 0.9, (0, 0, -2.3), segs=16))
    return p

def fan_light():
    p = [cyl("Main", 0.35, 0.12, (0, 0, -0.12), 24, 0.03), cyl("Trim", 0.07, 0.7, (0, 0, -0.82), 12, 0.02)]
    p.append(cyl("Main", 0.45, 0.35, (0, 0, -1.15), 32, 0.08))
    for i in range(5):
        a = i * 2 * PI / 5
        p.append(box("Spin", (2.2, 0.55, 0.05), (math.cos(a) * 1.45, math.sin(a) * 1.45, -0.95), 0.02, rot=(0.12, 0, a)))
    p.append(sphere("Light", 0.4, (0, 0, -1.28), (1, 1, 0.55)))
    return p

# ---------------------------------------------------------------- LED pieces (wall, centred)

N = 8  # bits along a piece

def led_strip():
    W = 6.0
    p = [box("Main", (W + 0.1, 0.12, 0.3), (0, -0.06, 0), 0.04)]
    for i in range(N):
        x = -W / 2 + (i + 0.5) * W / N
        p.append(box(f"L{i + 1}", (W / N + 0.01, 0.06, 0.16), (x, -0.15, 0), 0.0))
    return p

def neon_tube():
    W = 6.0
    p = []
    for x in (-2.2, 0, 2.2):
        p.append(box("Main", (0.22, 0.3, 0.5), (x, -0.15, 0), 0.05))
    for i in range(N):
        x0 = -W / 2 + i * W / N
        p.append(cyl(f"L{i + 1}", 0.17, W / N + 0.01, (x0, -0.42, 0), 16, 0.0 if 0 < i < N - 1 else 0.06, rot=(0, PI / 2, 0)))
    return p

def _droop(t, sag):
    return -sag * (1 - (2 * t - 1) ** 2)

def bulb_string():
    W, sag = 6.6, 0.55
    pts = [(-W / 2 + W * t, -0.15, _droop(t, sag) + 0.25) for t in [k / 16 for k in range(17)]]
    p = [tube("Dark", pts, 0.035)]
    for x in (-W / 2, W / 2):
        p.append(cyl("Main", 0.12, 0.2, (x, 0, 0.25), 12, 0.03, rot=(PI / 2, 0, 0)))
    for i in range(N):
        t = (i + 0.5) / N
        x, z = -W / 2 + W * t, _droop(t, sag) + 0.25
        p.append(cyl("Dark", 0.08, 0.2, (x, -0.15, z - 0.2), 10, 0.02))
        p.append(sphere(f"L{i + 1}", 0.2, (x, -0.15, z - 0.38), (1, 1, 1.2)))
    return p

def fairy_string():
    W, sag = 6.6, 0.45
    pts = [(-W / 2 + W * t, -0.08, _droop(t, sag) + 0.2 + 0.06 * math.sin(t * 20)) for t in [k / 24 for k in range(25)]]
    p = [tube("Metal", pts, 0.015)]
    for i in range(N):
        for k in range(2):
            t = (i + 0.25 + 0.5 * k) / N
            x, z = -W / 2 + W * t, _droop(t, sag) + 0.2 + 0.06 * math.sin(t * 20)
            p.append(sphere(f"L{i + 1}", 0.07, (x, -0.1, z - 0.04)))
    return p

def star_string():
    W, sag = 6.6, 0.45
    pts = [(-W / 2 + W * t, -0.1, _droop(t, sag) + 0.3) for t in [k / 16 for k in range(17)]]
    p = [tube("Metal", pts, 0.02)]
    for i in range(N):
        t = (i + 0.5) / N
        x, z = -W / 2 + W * t, _droop(t, sag) + 0.3
        p.append(_star(f"L{i + 1}", 0.3, 0.13, 0.08, (x, -0.06, z - 0.32), rot=(PI / 2, 0, 0)))
    return p

def heart_string():
    W, sag = 6.6, 0.45
    pts = [(-W / 2 + W * t, -0.1, _droop(t, sag) + 0.3) for t in [k / 16 for k in range(17)]]
    p = [tube("Metal", pts, 0.02)]
    for i in range(N):
        t = (i + 0.5) / N
        x, z = -W / 2 + W * t, _droop(t, sag) + 0.3
        p.append(heart_slab(f"L{i + 1}", 0.016, 0.07, (x, -0.06, z - 0.3), rot=(PI / 2, 0, 0)))
    return p

ITEMS = {
    "RoundSpot": round_spot, "PendantBulb": pendant_bulb, "RattanPendant": rattan_pendant, "CeilLantern": ceiling_lantern,
    "CloudLight": cloud_light, "StarCluster": star_cluster, "Chandelier": chandelier, "DiscoBall": disco_ball, "FanLight": fan_light,
    "LedStrip": led_strip, "NeonTube": neon_tube, "BulbString": bulb_string, "FairyString": fairy_string,
    "StarString": star_string, "HeartString": heart_string,
}
