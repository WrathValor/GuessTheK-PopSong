# Fan room furniture: helpers for building pieces in Blender (1 unit = 1 stud, Z up).
# Every piece is built at the world origin: footprint centred on X/Y, floor at Z=0, front facing -Y
# (wall pieces: their back face on Y=0, front towards -Y). Materials are named by slot, and each
# piece's parts are joined per slot into one mesh named "<Item>_<Slot>" (one MeshPart in Roblox).
# Built with bmesh and evaluated modifiers only: nothing here needs a 3D view or bpy.ops.
import bpy, bmesh, math
from mathutils import Vector, Matrix, Euler

SLOT_COLOURS = {
    "Main": (0.95, 0.9, 0.85), "Trim": (0.55, 0.38, 0.25), "Details": (0.9, 0.6, 0.7),
    "Glass": (0.8, 0.9, 1.0), "Light": (1.0, 0.95, 0.8), "Metal": (0.75, 0.75, 0.8),
    "Leaf": (0.35, 0.65, 0.4), "Soil": (0.25, 0.18, 0.12), "Dark": (0.1, 0.1, 0.12),
}

def mat(slot):
    m = bpy.data.materials.get(slot)
    if not m:
        m = bpy.data.materials.new(slot)
        c = SLOT_COLOURS.get(slot, (0.8, 0.8, 0.8))
        m.diffuse_color = (*c, 1)
    return m

def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)
    for cu in list(bpy.data.curves):
        bpy.data.curves.remove(cu)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)

# a part is a plain dict: { "slot": str, "mesh": Mesh } (geometry already in world space)

def _part(slot, bm, smooth=True):
    me = bpy.data.meshes.new(slot)
    if smooth:
        for f in bm.faces:
            f.smooth = True
    bm.to_mesh(me)
    bm.free()
    return {"slot": slot, "mesh": me}

def _with_modifiers(me, mods):
    """Runs modifiers on a mesh (via a temporary object) and returns the result as a new mesh."""
    o = bpy.data.objects.new("tmp", me)
    bpy.context.scene.collection.objects.link(o)
    for kind, props in mods:
        m = o.modifiers.new(kind, kind)
        for k, v in props.items():
            setattr(m, k, v)
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.meshes.remove(me)
    return out

def _xf(bm, loc, rot):
    m = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)

def _bevel(bm, width, segs):
    if width <= 0:
        return
    edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > 0.5]
    bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True)

def box(slot, size, loc, bevel=0.08, segs=3, rot=(0, 0, 0)):
    """A box with rounded edges. size = full (x, y, z); loc = its centre."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    _bevel(bm, min(bevel, min(size) * 0.45), segs)
    _xf(bm, loc, rot)
    return _part(slot, bm)

def cushion(slot, size, loc, rot=(0, 0, 0), soft=0.28):
    """A soft cushion: a well-rounded box, smoothed with subdivision."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    _bevel(bm, min(size) * soft, 2)
    me = bpy.data.meshes.new(slot)
    bm.to_mesh(me)
    bm.free()
    me = _with_modifiers(me, [("SUBSURF", {"levels": 2, "render_levels": 2})])
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    _xf(bm, loc, rot)
    return _part(slot, bm)

def cyl(slot, r, h, loc, verts=32, bevel=0.03, rot=(0, 0, 0), r2=None):
    """A cylinder (a cone with r2) with its bottom centre at `loc` (`rot` turns it about loc)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=(r if r2 is None else r2), depth=h)
    bmesh.ops.translate(bm, vec=Vector((0, 0, h / 2)), verts=bm.verts)
    _bevel(bm, min(bevel, h * 0.4, r * 0.4), 2)
    _xf(bm, loc, rot)
    return _part(slot, bm)

def sphere(slot, r, loc, scale=(1, 1, 1), segs=24):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=segs // 2, radius=r)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    _xf(bm, loc, (0, 0, 0))
    return _part(slot, bm)

def torus(slot, R, r, loc, rot=(0, 0, 0), seg=40, ring=12):
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = i / seg * 2 * math.pi
        ring_v = []
        for j in range(ring):
            b = j / ring * 2 * math.pi
            ring_v.append(bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b))))
        rings.append(ring_v)
    for i in range(seg):
        for j in range(ring):
            a, b = rings[i][j], rings[i][(j + 1) % ring]
            c, d = rings[(i + 1) % seg][(j + 1) % ring], rings[(i + 1) % seg][j]
            bm.faces.new((a, b, c, d))
    _xf(bm, loc, rot)
    return _part(slot, bm)

def tube(slot, points, r=0.05, res=8):
    """A tube through `points` (a lamp arm, a string)."""
    cu = bpy.data.curves.new("tube", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (*p, 1)
    o = bpy.data.objects.new("tube", cu)
    bpy.context.scene.collection.objects.link(o)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.curves.remove(cu)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    return _part(slot, bm)

def leaf(slot, loc, length, width, yaw, pitch):
    """A big monstera-ish leaf: a curved, tapered plate."""
    bm = bmesh.new()
    nx, ny = 6, 10
    grid = []
    for j in range(ny + 1):
        y = j / ny
        taper = max(math.sin(math.pi * y), 0.02) ** 0.8
        row = []
        for i in range(nx + 1):
            x = (i / nx - 0.5)
            row.append(bm.verts.new((x * width * taper * 2, y * length, -((y - 0.3) ** 2) * length * 0.35 + abs(x) * width * 0.25)))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    me = bpy.data.meshes.new(slot)
    bm.to_mesh(me)
    bm.free()
    me = _with_modifiers(me, [("SOLIDIFY", {"thickness": 0.04})])
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    _xf(bm, loc, (pitch, 0, yaw))
    return _part(slot, bm)

def heart_slab(slot, scale, h, loc, rot=(0, 0, 0)):
    """A flat heart (a rug, a sign), `h` thick, its outline in the XY plane before `rot`."""
    bm = bmesh.new()
    vs = []
    for i in range(64):
        t = i / 64 * 2 * math.pi
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        vs.append(bm.verts.new((x * scale, y * scale, 0)))
    f = bm.faces.new(vs)
    ex = bmesh.ops.extrude_face_region(bm, geom=[f])
    bmesh.ops.translate(bm, vec=Vector((0, 0, h)), verts=[e for e in ex["geom"] if isinstance(e, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    _xf(bm, loc, rot)
    return _part(slot, bm, smooth=False)

# [[ Export ]]

def finish(item, parts):
    """Joins parts by slot into one object each, named <item>_<slot>, in collection `item`."""
    by = {}
    for p in parts:
        by.setdefault(p["slot"], []).append(p)
    coll = bpy.data.collections.get(item) or bpy.data.collections.new(item)
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    out = []
    for slot, ps in by.items():
        bm = bmesh.new()
        for p in ps:
            bm.from_mesh(p["mesh"])
            bpy.data.meshes.remove(p["mesh"])
        me = bpy.data.meshes.new(f"{item}_{slot}")
        bm.to_mesh(me)
        bm.free()
        # hard edges stay hard, the rest smooth
        try:
            me.set_sharp_from_angle(angle=math.radians(35))
        except Exception:
            pass
        me.materials.append(mat(slot))
        o = bpy.data.objects.new(f"{item}_{slot}", me)
        coll.objects.link(o)
        out.append(o)
    return out

def tris(item):
    coll = bpy.data.collections.get(item)
    n = 0
    for o in coll.objects:
        for p in o.data.polygons:
            n += len(p.vertices) - 2
    return n
