# Ranked Season 1 cosmetics (board 140d): the S1 Debut Mic, the S1 Premium Mic, the S1 Debut
# Stage and the S1 Premium Stage. Built with furn_lib (1 unit = 1 stud, Z up, floor at Z=0,
# front facing -Y). Slots are
# named the way Studio's cosmetics are: "<hex>" SmoothPlastic, "<hex>_Neon", "<hex>_Metal",
# "<hex>_Beam" (a see-through neon spotlight cone). Each item goes in its own scene-level
# collection and is exported to assets/models/<Item>.fbx.
# Run inside Blender (MCP): exec(open(path).read()) with sys.path holding tools/blender. It builds
# in its own scene ("S1Cosmetics") and leaves every other scene alone.
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.path.join(os.getcwd())
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import importlib, furn_lib
importlib.reload(furn_lib)
from furn_lib import box, cyl, sphere, torus, tube, _part, _xf, finish

FONT = os.path.join(ROOT, "assets", "thumbnails", "fonts", "DelaGothicOne-Regular.ttf")
PI = math.pi

def hexcol(h):
    h = h.split("_")[0]
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x ** 2.2 for x in c)

# slot colours for the viewport (Studio recolours by part name)
def colour_slots(objs):
    for o in objs:
        m = o.data.materials[0]
        slot = o.name.split("_", 1)[1]
        m.diffuse_color = (*hexcol(slot), 0.25 if slot.endswith("_Beam") else 1)

def text(slot, body, size, loc, depth=0.04, rot=(PI / 2, 0, 0)):
    """Dela Gothic letters, centred on loc, standing up facing -Y (default rot)."""
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    cu.font = bpy.data.fonts.load(FONT, check_existing=True)
    cu.size = size
    cu.extrude = depth / 2
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    o = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(o)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.curves.remove(cu)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    _xf(bm, loc, rot)
    return _part(slot, bm, smooth=False)

def star(slot, r_out, r_in, h, loc, rot=(0, 0, 0), points=5):
    """A flat star prism, lying in XY before rot."""
    bm = bmesh.new()
    vs = []
    for i in range(points * 2):
        a = PI / 2 + i * PI / points
        r = r_out if i % 2 == 0 else r_in
        vs.append(bm.verts.new((r * math.cos(a), r * math.sin(a), 0)))
    f = bm.faces.new(vs)
    ex = bmesh.ops.extrude_face_region(bm, geom=[f])
    bmesh.ops.translate(bm, vec=Vector((0, 0, h)), verts=[e for e in ex["geom"] if isinstance(e, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _xf(bm, loc, rot)
    return _part(slot, bm, smooth=False)

def sparkle(slot, r, loc, rot=(PI / 2, 0, 0), h=0.05):
    """A 4-point sparkle (the board's ✦), standing up facing -Y."""
    return star(slot, r, r * 0.28, h, loc, rot, points=4)

def cone_between(slot, a, b, r1, r2, verts=24):
    """A cone from point a (radius r1) to point b (radius r2)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r1, radius2=r2, depth=d.length)
    bmesh.ops.translate(bm, vec=Vector((0, 0, d.length / 2)), verts=bm.verts)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bmesh.ops.transform(bm, matrix=Matrix.Translation(a) @ q.to_matrix().to_4x4(), verts=bm.verts)
    return _part(slot, bm)

def transformed(parts, matrix):
    for p in parts:
        bm = bmesh.new()
        bm.from_mesh(p["mesh"])
        bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
        bm.to_mesh(p["mesh"])
        bm.free()
    return parts


# ------------------------------------------------------------------ detail helpers

def gem(slot, r, loc, rot=(0, 0, 0), scale=(1, 1, 1.3)):
    """A faceted jewel (a flat-shaded icosphere)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    _xf(bm, loc, rot)
    return _part(slot, bm, smooth=False)

def lattice(slot, r, loc, u=28, v=16, thick=0.017, cut=0.25):
    """A wire grille ball (a mic's mesh head): a UV sphere turned into wires, open at the bottom."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < -r * (1 - cut)], context="FACES")
    me = bpy.data.meshes.new(slot)
    bm.to_mesh(me)
    bm.free()
    me = furn_lib._with_modifiers(me, [("WIREFRAME", {"thickness": thick, "use_replace": True, "use_even_offset": True})])
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    _xf(bm, loc, (0, 0, 0))
    return _part(slot, bm, smooth=False)

def ring_of(fn, n, R, z, phase=0.0):
    """Calls fn(x, y, angle) at n points round a circle of radius R at height z."""
    out = []
    for i in range(n):
        a = phase + i / n * 2 * PI
        out.append(fn(R * math.cos(a), R * math.sin(a), a))
    return out

def knurl(slot, r, h, z, n=14, ridge="1E1B2E"):
    """A grip knob: a short cylinder with ridges round it."""
    p = [cyl(slot, r, h, (0, 0, z), 24, 0.02)]
    p += ring_of(lambda x, y, a: box(ridge, (0.03, 0.03, h * 0.8), (x, y, z + h / 2), 0.01, 1, rot=(0, 0, a)), n, r, z)
    return p

def helix(slot, r, z0, z1, turns, wire=0.022, x0=0.0, y0=0.0):
    pts = []
    steps = int(turns * 24)
    for i in range(steps + 1):
        t = i / steps
        a = t * turns * 2 * PI
        pts.append((x0 + r * math.cos(a), y0 + r * math.sin(a), z0 + (z1 - z0) * t))
    return tube(slot, pts, wire)

def feather_wing(slot, side, base, tip_slot=None):
    """A little fan of feathers (premium mic), on the +X (side=1) or -X side of the head's collar."""
    p = []
    for i in range(5):
        a = math.radians(30 + i * 18)
        length = 0.62 - i * 0.06
        cx = base[0] + side * (0.12 + math.cos(a) * length * 0.5)
        cz = base[2] + math.sin(a) * length * 0.5
        p.append(sphere(slot if i % 2 == 0 else (tip_slot or slot), 1, (cx, base[1], cz), scale=(length * 0.5, 0.03, 0.085), segs=14))
        p[-1] = transformed([p[-1]], Matrix.Translation(Vector((cx, base[1], cz))) @ Euler((0, -side * a, 0)).to_matrix().to_4x4() @ Matrix.Translation(-Vector((cx, base[1], cz))))[0]
    return p

# ------------------------------------------------------------------ the mic (board 140c's emblem, made real)

def mic_head(c):
    """The handheld mic, upright at the origin (bottom at Z=0), ~1.55 tall. c = colours."""
    p = []
    # handle: tapered body, grip rings, a switch with a glowing dot, an S1 star badge, an XLR end
    p.append(cyl(c["body"], 0.11, 0.78, (0, 0, 0.06), 28, 0.02, r2=0.16))
    p.append(cyl("E8E2F2_Metal", 0.085, 0.08, (0, 0, -0.02), 20, 0.02))
    p.append(torus("1E1B2E", 0.085, 0.015, (0, 0, 0.0), seg=20, ring=6))
    for i, z in enumerate((0.16, 0.22, 0.28)):
        r = 0.11 + (z - 0.06) / 0.78 * 0.05
        p.append(torus(c["trim"], r + 0.004, 0.016, (0, 0, z), seg=28, ring=6))
    p.append(box("1E1B2E", (0.07, 0.04, 0.16), (0, -0.135, 0.46), 0.02, 2))
    p.append(sphere(c["led"], 0.022, (0, -0.16, 0.5), segs=10))
    p.append(star(c["trim"], 0.06, 0.026, 0.02, (0, -0.148, 0.62), rot=(PI / 2, 0, 0)))
    # collar: a gold cup with two grooves, then a trim band
    p.append(cyl(c["trim"], 0.16, 0.06, (0, 0, 0.83), 28, 0.02, r2=0.2))
    p.append(cyl(c["collar"], 0.2, 0.12, (0, 0, 0.88), 28, 0.03, r2=0.24))
    p.append(torus("1E1B2E", 0.22, 0.012, (0, 0, 0.92), seg=28, ring=6))
    p.append(torus("1E1B2E", 0.235, 0.012, (0, 0, 0.97), seg=28, ring=6))
    # the head: dark foam ball inside a wire grille, a band round its middle, a top cap
    hz = 1.0 + 0.3
    p.append(sphere("2A2540", 0.335, (0, 0, hz), segs=24))
    p.append(lattice(c["grille"], 0.36, (0, 0, hz)))
    p.append(torus(c["trim"], 0.362, 0.03, (0, 0, hz), seg=40, ring=8))
    p += ring_of(lambda x, y, a: sphere(c["stud"], 0.022, (x, y, hz), segs=8), 12, 0.392, 0)
    p.append(cyl(c["trim"], 0.06, 0.03, (0, 0, hz + 0.355), 16, 0.01))
    if c.get("crown"):
        k = c["crown"]
        cz = hz + 0.3
        p.append(cyl(k, 0.21, 0.08, (0, 0, cz), 28, 0.02, r2=0.23))
        p += ring_of(lambda x, y, a: gem(c["gem"], 0.028, (x * 1.0, y * 1.0, cz + 0.04)), 6, 0.225, 0)
        for i in range(5):
            a = i / 5 * 2 * PI + PI / 2
            x, y = 0.2 * math.cos(a), 0.2 * math.sin(a)
            p.append(cone_between(k, (x, y, cz + 0.07), (x * 1.15, y * 1.15, cz + 0.3), 0.065, 0.0, 12))
            p.append(sphere(k, 0.035, (x * 1.15, y * 1.15, cz + 0.31), segs=10))
        p.append(gem(c["gem"], 0.07, (0, 0, cz + 0.2)))
    if c.get("halo"):
        p.append(torus(c["halo"], 0.46, 0.022, (0, 0, hz + 0.42), rot=(0.25, 0, 0), seg=48, ring=6))
    if c.get("wings"):
        p += feather_wing(c["wings"], 1, (0, 0, 0.9), c.get("wing_tip"))
        p += feather_wing(c["wings"], -1, (0, 0, 0.9), c.get("wing_tip"))
    return p

HEAD_SCALE = 0.9  # the handheld mic (0.6 read as a child's mic beside the chunky Debut Mic)

def mic_on_stand(head_parts, top):
    """Leans the mic straight toward the player (-Y), onto the clip at `top` (no sideways tilt: it must point at them)."""
    m = Matrix.Translation(Vector((0, 0.02, top))) @ Euler((0.5, 0, 0)).to_matrix().to_4x4() @ Matrix.Scale(HEAD_SCALE, 4)
    return transformed(head_parts, m)

STAND_DROP = 0.45  # upper tube shortened so the head sits at the Debut mic's height

def mic_stand(c):
    """Weighted base, telescoping stand with a clutch, a coiled cable, the clip; returns (parts, clip top)."""
    p = []
    # base: rubber foot, weighted disc, a trim lip, bolts round it, a star on top
    p.append(cyl("1E1B2E", 0.74, 0.05, (0, 0, 0), 48, 0.02))
    p.append(cyl(c["base"], 0.72, 0.12, (0, 0, 0.05), 48, 0.05, r2=0.62))
    p.append(torus(c["trim"], 0.62, 0.035, (0, 0, 0.17), seg=48, ring=8))
    p.append(cyl(c["base_top"], 0.58, 0.05, (0, 0, 0.15), 48, 0.02, r2=0.5))
    p += ring_of(lambda x, y, a: cyl(c["trim"], 0.035, 0.04, (x, y, 0.19), 12, 0.01), 8, 0.42, 0, PI / 8)
    p.append(star(c["trim"], 0.26, 0.11, 0.02, (0, 0, 0.2)))
    p.append(cyl(c["trim"], 0.18, 0.12, (0, 0, 0.2), 24, 0.02, r2=0.14))      # socket
    # lower tube, clutch, upper tube, top collar
    p.append(cyl(c["pole"], 0.12, 1.9, (0, 0, 0.3), 24, 0.02))
    p += knurl(c["trim"], 0.16, 0.18, 2.14, n=18)
    p.append(cyl(c["pole"], 0.09, 1.55 - STAND_DROP, (0, 0, 2.3), 24, 0.02))
    p.append(cyl("1E1B2E", 0.11, 0.1, (0, 0, 3.8 - STAND_DROP), 24, 0.03))
    # rings on the lower tube
    for z in c.get("rings", ()):
        p.append(torus(c["trim"], 0.125, 0.025, (0, 0, z), seg=24, ring=6))
    # clip: a swivel knob and a U cradle
    p.append(sphere("1E1B2E", 0.11, (0, 0, 3.93 - STAND_DROP), segs=16))
    p.append(cyl(c["trim"], 0.07, 0.16, (0.08, 0, 3.93 - STAND_DROP), 16, 0.01, rot=(0, PI / 2, 0)))
    p.append(torus("1E1B2E", 0.17, 0.045, (0, 0.02, 4.02 - STAND_DROP), rot=(0.5, 0, 0), seg=28, ring=8))
    # S1 plate: framed, with screws
    p.append(box("1E1B2E", (0.66, 0.08, 0.44), (0, -0.15, 1.55), 0.04))
    p.append(box(c["plate"], (0.58, 0.04, 0.36), (0, -0.19, 1.55), 0.03))
    p.append(text(c["plate_text"], "S1", 0.26, (0, -0.22, 1.55), 0.03))
    for x in (-0.24, 0.24):
        for z in (1.42, 1.68):
            p.append(sphere("E8E2F2_Metal", 0.018, (x, -0.21, z), segs=8))
    # the cable: coiled down the pole, then off the base
    p.append(helix("1E1B2E", 0.16, 3.7 - STAND_DROP, 0.45, 8, 0.028))
    p.append(tube("1E1B2E", [(0.16, 0, 0.45), (0.35, 0.1, 0.3), (0.55, 0.35, 0.24), (0.7, 0.6, 0.06)], 0.028))
    return p, 3.98 - STAND_DROP

def floaties(p, slot, spots):
    for x, z, r in spots:
        p.append(sparkle(slot, r, (x, -0.1, z)))

# ------------------------------------------------------------------ S1 Debut Mic (tier 20)

def s1_debut_mic():
    stand = {"base": "B9A6FF", "base_top": "D9CCFF", "trim": "FFE07A", "pole": "E8E2F2_Metal", "plate": "1E1B2E",
             "plate_text": "FFE07A", "ribbon": "FF9EC4", "ribbon2": "9ED8F5", "rings": ()}
    p, top = mic_stand(stand)
    p += mic_on_stand(mic_head({"body": "FF9EC4", "trim": "FFE07A", "collar": "1E1B2E", "grille": "FFE07A",
                                "stud": "FF9EC4", "led": "A7E9B8_Neon"}), top)
    floaties(p, "FF9EC4_Neon", ((0.6, 4.55, 0.17), (-0.55, 4.0, 0.11)))
    floaties(p, "FFE07A_Neon", ((0.5, 3.3, 0.08),))
    return p

# ------------------------------------------------------------------ S1 Premium Mic (premium 25)

def s1_premium_mic():
    stand = {"base": "1E1B2E", "base_top": "2A2540", "trim": "FFE07A", "pole": "1E1B2E", "plate": "FFE07A",
             "plate_text": "1E1B2E", "ribbon": "FFE07A", "ribbon2": "FF9EC4", "rings": (0.75, 1.05, 2.45, 2.75)}
    p, top = mic_stand(stand)
    p.append(torus("FFE07A_Neon", 0.73, 0.03, (0, 0, 0.11), seg=48, ring=8))           # glowing base rim
    p += ring_of(lambda x, y, a: gem("FF9EC4_Neon", 0.04, (x, y, 0.21)), 8, 0.42, 0)    # jewels on the base
    p += mic_on_stand(mic_head({"body": "B9A6FF", "trim": "FFE07A", "collar": "FFE07A", "grille": "FFE07A",
                                "stud": "FF9EC4_Neon", "led": "FF9EC4_Neon", "crown": "FFE07A", "gem": "FF9EC4_Neon",
                                "wings": "FFFFFF", "wing_tip": "E7DFFF", "halo": "FFE07A_Neon"}), top)
    floaties(p, "FFE07A_Neon", ((0.65, 4.65, 0.18), (-0.6, 4.0, 0.12), (0.5, 3.25, 0.08), (-0.4, 5.0, 0.08)))
    return p

# ------------------------------------------------------------------ S1 Debut Stage (tier 40)

def speaker(p, x, y, z, w=0.7, h=0.62, d=0.5, face="-Y"):
    """A speaker cab: ink box, grey grille, two cones with gold rims (faces -Y)."""
    p.append(box("1E1B2E", (w, d, h), (x, y, z + h / 2), 0.05))
    p.append(box("3A3352", (w - 0.08, 0.02, h - 0.08), (x, y - d / 2 - 0.005, z + h / 2), 0.01))
    for cz, r in ((z + h * 0.32, h * 0.22), (z + h * 0.74, h * 0.12)):
        p.append(cyl("2A2540", r, 0.04, (x, y - d / 2, cz), 24, 0.01, rot=(PI / 2, 0, 0)))
        p.append(torus("FFE07A", r, 0.014, (x, y - d / 2 - 0.03, cz), rot=(PI / 2, 0, 0), seg=24, ring=6))
        p.append(sphere("1E1B2E", r * 0.35, (x, y - d / 2 - 0.03, cz), segs=12))

def truss_post(p, x, y, z0, z1, s=0.3):
    c = [(x + dx, y + dy) for dx, dy in ((-s / 2, -s / 2), (s / 2, -s / 2), (s / 2, s / 2), (-s / 2, s / 2))]
    for cx, cy in c:
        p.append(cyl("E8E2F2_Metal", 0.03, z1 - z0, (cx, cy, z0), 10, 0.0))
    n = max(2, int((z1 - z0) / 0.32))
    for k in range(n):
        za, zb = z0 + k * (z1 - z0) / n, z0 + (k + 1) * (z1 - z0) / n
        for i in range(4):
            a, b = c[i], c[(i + 1) % 4]
            lo, hi = (a, b) if k % 2 == 0 else (b, a)
            p.append(tube("E8E2F2_Metal", [(lo[0], lo[1], za), (hi[0], hi[1], zb)], 0.014))
    p.append(box("1E1B2E", (s + 0.14, s + 0.14, 0.08), (x, y, z0 + 0.04), 0.02))

def truss_beam(p, x0, x1, y, z, s=0.3):
    c = [(y + dy, z + dz) for dy, dz in ((-s / 2, -s / 2), (s / 2, -s / 2), (s / 2, s / 2), (-s / 2, s / 2))]
    for cy, cz in c:
        p.append(cyl("E8E2F2_Metal", 0.03, x1 - x0, (x0, cy, cz), 10, 0.0, rot=(0, PI / 2, 0)))
    n = int((x1 - x0) / 0.32)
    for k in range(n):
        xa, xb = x0 + k * (x1 - x0) / n, x0 + (k + 1) * (x1 - x0) / n
        for i in range(4):
            a, b = c[i], c[(i + 1) % 4]
            lo, hi = (a, b) if k % 2 == 0 else (b, a)
            p.append(tube("E8E2F2_Metal", [(xa, lo[0], lo[1]), (xb, hi[0], hi[1])], 0.014))

def moving_head(p, at, aim_to, beam):
    """A stage light hung under the truss: yoke, can, glowing lens, and a see-through beam."""
    at, aim_to = Vector(at), Vector(aim_to)
    aim = (aim_to - at).normalized()
    p.append(box("1E1B2E", (0.3, 0.14, 0.06), (at.x, at.y, at.z + 0.2), 0.02))
    for s in (-1, 1):
        p.append(box("1E1B2E", (0.03, 0.1, 0.22), (at.x + s * 0.15, at.y, at.z + 0.08), 0.01))
    p.append(cone_between("1E1B2E", at - aim * 0.16, at + aim * 0.14, 0.11, 0.14))
    p.append(cone_between("FFE07A", at + aim * 0.14, at + aim * 0.16, 0.145, 0.145))
    p.append(cone_between(beam + "_Neon", at + aim * 0.16, at + aim * 0.18, 0.12, 0.12))
    p.append(cone_between(beam + "_Beam", at + aim * 0.19, aim_to, 0.12, 0.55, 28))

def s1_debut_stage():
    W = 5.3
    H = 0.55                      # floor height
    p = []
    # --- the deck: ink plinth, a pink LED strip, lilac body with panel seams, a gold lip
    p.append(box("1E1B2E", (W, W, 0.12), (0, 0, 0.06), 0.04))
    p.append(box("FF9EC4_Neon", (W - 0.1, W - 0.1, 0.04), (0, 0, 0.14), 0.0))
    p.append(box("8F7BD9", (W - 0.12, W - 0.12, H - 0.2), (0, 0, 0.16 + (H - 0.2) / 2), 0.04))
    for i in range(1, 8):
        t = -W / 2 + i * W / 8
        p.append(box("6E5BB8", (0.03, 0.02, H - 0.26), (t, -W / 2 + 0.05, 0.16 + (H - 0.2) / 2), 0.0))
        p.append(box("6E5BB8", (0.02, 0.03, H - 0.26), (-W / 2 + 0.05, t, 0.16 + (H - 0.2) / 2), 0.0))
        p.append(box("6E5BB8", (0.02, 0.03, H - 0.26), (W / 2 - 0.05, t, 0.16 + (H - 0.2) / 2), 0.0))
    p.append(box("FFE07A", (W, W, 0.05), (0, 0, H - 0.04), 0.02))
    # --- the floor: checker tiles, a raised round centre with a neon ring and the star
    n = 8
    tile = (W - 0.24) / n
    for i in range(n):
        for j in range(n):
            x = -W / 2 + 0.12 + tile * (i + 0.5)
            y = -W / 2 + 0.12 + tile * (j + 0.5)
            p.append(box("D9CCFF" if (i + j) % 2 == 0 else "C4B5FA", (tile - 0.02, tile - 0.02, 0.03), (x, y, H + 0.0), 0.005, 1))
    p.append(cyl("1E1B2E", 1.25, 0.08, (0, -0.25, H), 56, 0.02))
    p.append(cyl("E7DFFF", 1.18, 0.1, (0, -0.25, H), 56, 0.03))
    p.append(torus("FF9EC4_Neon", 1.22, 0.025, (0, -0.25, H + 0.06), seg=56, ring=6))
    p.append(torus("FFE07A", 1.0, 0.02, (0, -0.25, H + 0.1), seg=56, ring=6))
    p.append(star("FFE07A", 0.8, 0.34, 0.05, (0, -0.25, H + 0.09)))
    p.append(star("FFF6D6_Neon", 0.3, 0.13, 0.02, (0, -0.25, H + 0.14)))
    # --- front edge: bulbs in an ink housing strip
    p.append(box("1E1B2E", (W - 0.3, 0.14, 0.07), (0, -W / 2 + 0.14, H + 0.02), 0.02))
    for i in range(13):
        x = -W / 2 + 0.35 + i * (W - 0.7) / 12
        p.append(sphere("FFE07A_Neon" if i % 2 == 0 else "FF9EC4_Neon", 0.06, (x, -W / 2 + 0.14, H + 0.09), segs=12))
    # --- floor wedge monitors at the front corners
    for s in (-1, 1):
        x = s * 1.75
        p.append(box("1E1B2E", (0.62, 0.45, 0.26), (x, -1.95, H + 0.13), 0.05, rot=(-0.35, 0, 0)))
        p.append(box("3A3352", (0.5, 0.02, 0.18), (x, -2.13, H + 0.2), 0.01, rot=(-0.35 + PI / 2 - PI / 2, 0, 0)))
        p.append(cyl("FFE07A", 0.06, 0.02, (x, -2.16, H + 0.2), 16, 0.0, rot=(PI / 2 - 0.35, 0, 0)))
    # --- back corners: speaker stacks with truss posts behind them
    for s in (-1, 1):
        x = s * (W / 2 - 0.45)
        speaker(p, x, W / 2 - 0.65, H, 0.72, 0.62, 0.5)
        speaker(p, x, W / 2 - 0.65, H + 0.64, 0.6, 0.5, 0.44)
        truss_post(p, s * (W / 2 - 0.2), W / 2 - 0.2, H, 4.3)
    truss_beam(p, -W / 2 + 0.05, W / 2 - 0.05, W / 2 - 0.2, 4.45)
    for s in (-1, 1):
        p.append(box("1E1B2E", (0.44, 0.44, 0.44), (s * (W / 2 - 0.2), W / 2 - 0.2, 4.45), 0.04))  # corner blocks
        p.append(sphere("FFE07A_Neon", 0.12, (s * (W / 2 - 0.2), W / 2 - 0.2, 4.74), segs=14))
    # --- lights hung under the beam, aimed at the floor
    for x, beam, to in ((-1.6, "FF9EC4", (-1.55, -1.3)), (-0.55, "9ED8F5", (-0.75, -1.75)), (0.55, "B9A6FF", (0.75, -1.75)), (1.6, "FF9EC4", (1.55, -1.3))):
        moving_head(p, (x, W / 2 - 0.2, 4.08), (to[0], to[1], H + 0.12), beam)
    # --- the screen: a framed LED wall with panel seams, the marquee sign on it
    sy = W / 2 - 0.42
    p.append(box("1E1B2E", (3.6, 0.14, 2.3), (0, sy, H + 0.8 + 1.15), 0.06))
    for i in range(6):
        for j in range(4):
            x = -1.5 + i * 0.6
            z = H + 0.95 + j * 0.5
            p.append(box("2A2540" if (i + j) % 2 else "332B4E", (0.57, 0.02, 0.47), (x, sy - 0.08, z + 0.25), 0.01, 1))
    for i in range(12):                                   # scattered "pixels" lit on the wall
        x = -1.65 + (i * 0.29) % 3.3
        z = H + 1.05 + ((i * 0.37) % 1.9)
        p.append(sparkle("B9A6FF_Neon" if i % 3 else "9ED8F5_Neon", 0.07, (x, sy - 0.1, z), h=0.02))
    # the sign itself
    p.append(box("1E1B2E", (2.8, 0.16, 1.1), (0, sy - 0.16, H + 1.95), 0.08))
    p.append(box("2A2540", (2.5, 0.03, 0.86), (0, sy - 0.25, H + 1.95), 0.02))
    p.append(tube("FFE07A", [(-1.27, sy - 0.27, H + 1.5), (1.27, sy - 0.27, H + 1.5), (1.27, sy - 0.27, H + 2.4), (-1.27, sy - 0.27, H + 2.4), (-1.27, sy - 0.27, H + 1.5)], 0.022))
    p.append(box("FFE07A", (0.6, 0.06, 0.42), (-0.78, sy - 0.28, H + 2.05), 0.06))
    p.append(text("1E1B2E", "S1", 0.32, (-0.78, sy - 0.32, H + 2.04), 0.03))
    p.append(text("FFE07A_Neon", "DEBUT", 0.46, (0.36, sy - 0.3, H + 2.05), 0.05))
    p.append(text("B9A6FF", "RANKED SEASON 1", 0.15, (0, sy - 0.28, H + 1.68), 0.02))
    for i in range(9):
        x = -1.33 + i * 2.66 / 8
        for z in (H + 2.5, H + 1.4):
            p.append(sphere("FFE07A_Neon", 0.055, (x, sy - 0.25, z), segs=10))
    for z in (H + 1.68, H + 1.95, H + 2.22):
        for x in (-1.39, 1.39):
            p.append(sphere("FFE07A_Neon", 0.055, (x, sy - 0.25, z), segs=10))
    # --- confetti and streamers on the floor
    import random
    rnd = random.Random(14)
    cols = ("FF9EC4", "9ED8F5", "A7E9B8", "FFE07A", "B9A6FF")
    for i in range(34):
        x, y = rnd.uniform(-2.3, 2.3), rnd.uniform(-2.2, 1.0)
        if math.hypot(x, y + 0.25) < 1.25:
            continue
        p.append(box(cols[i % 5], (0.14, 0.08, 0.015), (x, y, H + 0.03), 0.0, rot=(0, 0, rnd.uniform(0, PI))))
    for i in range(5):
        x, y = rnd.uniform(-2.1, 2.1), rnd.uniform(-2.0, 0.6)
        if math.hypot(x, y + 0.25) < 1.35:
            x = math.copysign(1.8, x)
        pts = [(x + k * 0.12, y + math.sin(k * 1.3) * 0.12, H + 0.03) for k in range(6)]
        p.append(tube(cols[(i + 2) % 5], pts, 0.018))
    return p

# ------------------------------------------------------------------ S1 Premium Stage (premium 40)

def big_wing(p, slot, tip, side, root, scale=1.0):
    """A big feathered wing fanning up and out from `root` on the +X (side=1) or -X side, standing in XZ."""
    for row, (n, length, width) in enumerate(((7, 0.95, 0.075), (6, 0.62, 0.065))):
        for i in range(n):
            a = math.radians(10 + i * (70 / (n - 1)))
            L = length * scale * (1 - i * 0.06)
            c = Vector(root) + Vector((side * (0.05 + math.cos(a) * L * 0.5), -0.03 * row, math.sin(a) * L * 0.5))
            part = sphere(slot if row == 0 else tip, 1, tuple(c), scale=(L * 0.5, 0.025, width * scale), segs=16)
            p.append(transformed([part], Matrix.Translation(c) @ Euler((0, -side * a, 0)).to_matrix().to_4x4() @ Matrix.Translation(-c))[0])

def column(p, x, y, z0, z1, r=0.17):
    """A fluted gold column with an ink base and a crown top."""
    p.append(cyl("1E1B2E", r + 0.08, 0.14, (x, y, z0), 24, 0.03))
    p.append(cyl("FFE07A", r, z1 - z0 - 0.3, (x, y, z0 + 0.14), 24, 0.02))
    p += ring_of(lambda cx, cy, a: box("E8C55A", (0.04, 0.04, z1 - z0 - 0.4), (x + cx, y + cy, z0 + 0.14 + (z1 - z0 - 0.3) / 2), 0.01, 1, rot=(0, 0, a)), 10, r, 0)
    p.append(cyl("1E1B2E", r + 0.06, 0.16, (x, y, z1 - 0.16), 24, 0.03))
    p.append(cyl("FFE07A", r + 0.03, 0.1, (x, y, z1), 24, 0.02, r2=r + 0.1))
    # crown finial with a jewel
    cz = z1 + 0.1
    p.append(cyl("FFE07A", 0.15, 0.08, (x, y, cz), 20, 0.02))
    for i in range(5):
        a = i / 5 * 2 * PI
        p.append(cone_between("FFE07A", (x + 0.13 * math.cos(a), y + 0.13 * math.sin(a), cz + 0.06), (x + 0.15 * math.cos(a), y + 0.15 * math.sin(a), cz + 0.28), 0.05, 0.0, 10))
    p.append(gem("FF9EC4_Neon", 0.07, (x, y, cz + 0.2)))

def s1_premium_stage():
    W = 5.3
    H = 0.55
    p = []
    # --- the deck: ink plinth, a gold neon strip, an ink body with gold panel seams, a gold lip
    p.append(box("1E1B2E", (W, W, 0.12), (0, 0, 0.06), 0.04))
    p.append(box("FFE07A_Neon", (W - 0.1, W - 0.1, 0.04), (0, 0, 0.14), 0.0))
    p.append(box("2A2540", (W - 0.12, W - 0.12, H - 0.2), (0, 0, 0.16 + (H - 0.2) / 2), 0.04))
    for i in range(1, 8):
        t = -W / 2 + i * W / 8
        for spec in (((0.03, 0.02), (t, -W / 2 + 0.05)), ((0.02, 0.03), (-W / 2 + 0.05, t)), ((0.02, 0.03), (W / 2 - 0.05, t))):
            (sx, sy), (x, y) = spec
            p.append(box("FFE07A", (sx, sy, H - 0.26), (x, y, 0.16 + (H - 0.2) / 2), 0.0))
    p.append(box("FFE07A", (W, W, 0.05), (0, 0, H - 0.04), 0.02))
    # --- the floor: glossy ink tiles with gold grout, a gold sunburst, a raised round centre
    n = 8
    tile = (W - 0.24) / n
    p.append(box("C9A646", (W - 0.24, W - 0.24, 0.02), (0, 0, H - 0.01), 0.0))
    for i in range(n):
        for j in range(n):
            x = -W / 2 + 0.12 + tile * (i + 0.5)
            y = -W / 2 + 0.12 + tile * (j + 0.5)
            p.append(box("2A2540" if (i + j) % 2 == 0 else "352E52", (tile - 0.03, tile - 0.03, 0.03), (x, y, H), 0.005, 1))
    cy = -0.25
    for k in range(16):                                   # sunburst rays out from the centre
        a = k / 16 * 2 * PI
        L = 1.05 if k % 2 == 0 else 0.7
        p.append(box("FFE07A" if k % 2 == 0 else "E8C55A", (L, 0.06, 0.012), (math.cos(a) * (1.28 + L / 2), cy + math.sin(a) * (1.28 + L / 2), H + 0.025), 0.0, rot=(0, 0, a)))
    p.append(cyl("1E1B2E", 1.3, 0.1, (0, cy, H), 64, 0.02))
    p.append(cyl("FFE07A", 1.24, 0.12, (0, cy, H), 64, 0.03))
    p.append(cyl("2A2540", 1.12, 0.13, (0, cy, H), 64, 0.03))
    p.append(torus("FF9EC4_Neon", 1.18, 0.025, (0, cy, H + 0.12), seg=64, ring=6))
    p += ring_of(lambda x, y, a: gem("FFE07A_Neon", 0.035, (x, cy + y, H + 0.13)), 16, 1.0, 0)
    # a gold star inlaid in the centre, a glowing one inside it
    p.append(star("FFE07A", 0.82, 0.35, 0.04, (0, cy, H + 0.13)))
    p.append(star("FFF6D6_Neon", 0.32, 0.14, 0.02, (0, cy, H + 0.17)))
    # --- front edge: gold bulbs in an ink strip, and velvet rope posts at the front corners
    p.append(box("1E1B2E", (W - 0.3, 0.14, 0.07), (0, -W / 2 + 0.14, H + 0.02), 0.02))
    for i in range(13):
        x = -W / 2 + 0.35 + i * (W - 0.7) / 12
        p.append(sphere("FFE07A_Neon", 0.06, (x, -W / 2 + 0.14, H + 0.09), segs=12))
    for s in (-1, 1):
        for x in (s * 2.2, s * 1.35):
            p.append(cyl("1E1B2E", 0.1, 0.05, (x, -2.2, H), 16, 0.01))
            p.append(cyl("FFE07A", 0.035, 0.6, (x, -2.2, H + 0.05), 12, 0.01))
            p.append(sphere("FFE07A", 0.07, (x, -2.2, H + 0.68), segs=12))
        pts = [(s * 2.2 + (s * 1.35 - s * 2.2) * t, -2.2, H + 0.58 - math.sin(t * PI) * 0.18) for t in [k / 8 for k in range(9)]]
        p.append(tube("C2185B", pts, 0.035))
    # --- back: two gold columns and a gold bulb arch between them, crowned
    by = W / 2 - 0.35
    for s in (-1, 1):
        column(p, s * 2.15, by, H, 3.6)
    arch = [(2.15 * math.cos(t), by, 3.6 + 0.9 * math.sin(t)) for t in [PI * k / 24 for k in range(25)]]
    p.append(tube("FFE07A", arch, 0.09))
    arch_in = [(1.95 * math.cos(t), by - 0.02, 3.6 + 0.75 * math.sin(t)) for t in [PI * k / 24 for k in range(25)]]
    p.append(tube("1E1B2E", arch_in, 0.05))
    for k in range(1, 22):
        t = PI * k / 22
        p.append(sphere("FFE07A_Neon" if k % 2 else "FF9EC4_Neon", 0.065, (2.05 * math.cos(t), by - 0.1, 3.6 + 0.82 * math.sin(t)), segs=10))
    # crown on top of the arch
    cz = 4.5
    p.append(cyl("FFE07A", 0.36, 0.14, (0, by, cz), 28, 0.03, r2=0.4))
    for i in range(5):
        a = i / 5 * 2 * PI + PI / 2
        x, y = 0.36 * math.cos(a), 0.36 * math.sin(a)
        p.append(cone_between("FFE07A", (x, by + y, cz + 0.12), (x * 1.15, by + y * 1.15, cz + 0.55), 0.11, 0.0, 12))
        p.append(sphere("FFE07A", 0.055, (x * 1.15, by + y * 1.15, cz + 0.57), segs=10))
    p += ring_of(lambda x, y, a: gem("FF9EC4_Neon", 0.045, (x, by + y, cz + 0.07)), 8, 0.39, 0)
    p.append(gem("FF9EC4_Neon", 0.12, (0, by - 0.36, cz + 0.3)))
    # --- the sign under the arch: ink, gold frame, "S1" box, "VIP", wings either side
    sz = H + 2.15
    p.append(box("1E1B2E", (2.7, 0.16, 1.15), (0, by, sz), 0.1))
    p.append(box("2A2540", (2.45, 0.03, 0.92), (0, by - 0.09, sz), 0.02))
    p.append(tube("FFE07A", [(-1.23, by - 0.11, sz - 0.46), (1.23, by - 0.11, sz - 0.46), (1.23, by - 0.11, sz + 0.46), (-1.23, by - 0.11, sz + 0.46), (-1.23, by - 0.11, sz - 0.46)], 0.025))
    p.append(box("FFE07A", (0.62, 0.06, 0.44), (-0.62, by - 0.12, sz + 0.1), 0.06))
    p.append(text("1E1B2E", "S1", 0.32, (-0.62, by - 0.16, sz + 0.09), 0.03))
    p.append(text("FFE07A_Neon", "VIP", 0.52, (0.42, by - 0.14, sz + 0.1), 0.05))
    p.append(text("FF9EC4", "RANKED SEASON 1", 0.15, (0, by - 0.12, sz - 0.28), 0.02))
    for s in (-1, 1):
        big_wing(p, "FFFFFF", "FFE07A", s, (s * 1.33, by - 0.04, sz - 0.2), 1.0)
    # --- a velvet curtain behind it all, swagged to the columns
    for i in range(14):
        x = -1.95 + i * 3.9 / 13
        p.append(cyl("8E1546" if i % 2 else "A61E55", 0.16, 3.0, (x, by + 0.2, H), 12, 0.0))
    p.append(box("FFE07A", (4.2, 0.12, 0.12), (0, by + 0.2, H + 3.05), 0.03))
    # --- two lights on the columns aimed at the crown, gold beams
    for s in (-1, 1):
        moving_head(p, (s * 2.15, by - 0.3, 3.0), (s * 0.6, cy - 0.2, H + 0.15), "FFE07A")
    # --- gold confetti
    import random
    rnd = random.Random(40)
    for i in range(34):
        x, y = rnd.uniform(-2.3, 2.3), rnd.uniform(-2.0, 1.2)
        if math.hypot(x, y - cy) < 1.35:
            continue
        p.append(box("FFE07A" if i % 3 else "FF9EC4", (0.14, 0.08, 0.015), (x, y, H + 0.03), 0.0, rot=(0, 0, rnd.uniform(0, PI))))
    return p

ITEMS = {"S1DebutMic": s1_debut_mic, "S1PremiumMic": s1_premium_mic, "S1DebutStage": s1_debut_stage, "S1PremiumStage": s1_premium_stage}

def build(names=None, export=True):
    scene = bpy.data.scenes.get("S1Cosmetics") or bpy.data.scenes.new("S1Cosmetics")
    bpy.context.window.scene = scene
    out = {}
    for i, (name, fn) in enumerate(ITEMS.items()):
        if names and name not in names:
            continue
        old = bpy.data.collections.get(name)
        if old:
            for o in list(old.objects):
                me = o.data
                bpy.data.objects.remove(o, do_unlink=True)
                bpy.data.meshes.remove(me)
            bpy.data.collections.remove(old)
        objs = finish(name, fn())
        colour_slots(objs)
        out[name] = [o.name for o in objs]
        if export:
            for o in scene.objects:
                o.select_set(False)
            for o in objs:
                o.select_set(True)
            bpy.ops.export_scene.fbx(filepath=os.path.join(ROOT, "assets", "models", f"{name}.fbx"), use_selection=True,
                object_types={"MESH"}, apply_unit_scale=True, bake_space_transform=False, mesh_smooth_type="FACE")
    return out
