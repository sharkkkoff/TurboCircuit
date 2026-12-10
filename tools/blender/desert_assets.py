# Génère des modèles de désert stylisé (originaux) pour Turbo Circuit Roblox, rend un aperçu et exporte en FBX.
# Usage : blender --background --python tools/blender/desert_assets.py
# Chaque couleur est un objet séparé (ex. "Strate_1") : dans Roblox, on recolore les MeshParts par leur nom.
import bpy, bmesh, math, os, random
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets"))
os.makedirs(OUT, exist_ok=True)

STRATA = [(0.93, 0.78, 0.62), (0.85, 0.62, 0.45), (0.95, 0.84, 0.70), (0.78, 0.52, 0.38)]
CACTUS = (0.30, 0.62, 0.36)
CACTUS_DARK = (0.22, 0.50, 0.30)
ROCK = [(0.86, 0.66, 0.50), (0.78, 0.57, 0.42)]
SAND = (0.93, 0.78, 0.60)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def lin(c):
    # couleurs données en sRGB (comme dans Roblox) -> linéaire pour Blender
    return tuple(x ** 2.2 for x in c)


def material(name, rgb, rough=0.85):
    rgb = lin(rgb)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    # par type : avec l'interface en français, Blender traduit le nom des nœuds
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*rgb, 1)
    return m


def link(obj, coll):
    coll.objects.link(obj)


def new_collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def finish(obj, subsurf=1, bevel=0.0, smooth=True, angle=None):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    if bevel > 0:
        b = obj.modifiers.new("Biseau", "BEVEL")
        b.width = bevel
        b.segments = 3
        b.limit_method = "ANGLE"
    if subsurf > 0:
        s = obj.modifiers.new("Lissage", "SUBSURF")
        s.levels = subsurf
        s.render_levels = subsurf
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if angle:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    elif smooth:
        bpy.ops.object.shade_smooth()
    obj.select_set(False)


# ------------------------------------------------------------------ falaise en strates
def outline(n, radius_x, radius_y, seed, rough):
    """Contour en « superellipse » (parois presque droites) avec érosion à deux échelles."""
    pts = []
    for k in range(n):
        a = 2 * math.pi * k / n
        c, s_ = math.cos(a), math.sin(a)
        ex = 0.35  # < 1 : forme plus carrée, faces de falaise plus planes
        x = math.copysign(abs(c) ** ex, c)
        y = math.copysign(abs(s_) ** ex, s_)
        big = noise.noise(Vector((c * 1.3 + seed, s_ * 1.3, seed * 0.21)))
        small = noise.noise(Vector((c * 6.0, s_ * 6.0, seed * 1.7)))
        r = 1 + rough * big + rough * 0.45 * small
        pts.append((x * radius_x * r, y * radius_y * r))
    return pts


def gully(x, y, seed):
    """Ravines verticales : creux étroits répartis le long de la paroi."""
    v = noise.noise(Vector((x * 0.09 + seed, y * 0.09, seed * 3.1)))
    return -max(0.0, v - 0.2) * 16.0


def slab(name, pts, z0, h, mat, coll, seed=0.0, amp=2.2):
    """Couche de falaise : plusieurs anneaux sur la hauteur, chacun déformé (érosion, ravines, surplombs)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    n = len(pts)
    rings = []
    steps = 3
    for j in range(steps + 1):
        # couches légèrement imbriquées : pas d'interstice visible entre deux strates
        z = (z0 - 0.4) + (h + 0.8) * j / steps
        ring = []
        for x, y in pts:
            r = math.hypot(x, y) or 1.0
            ux, uy = x / r, y / r
            d = amp * noise.noise(Vector((x * 0.15, y * 0.15, z * 0.25 + seed))) + gully(x, y, seed)
            # bord supérieur légèrement en surplomb, base un peu rentrée
            d += (j / steps - 0.5) * 0.9
            ring.append(bm.verts.new((x + ux * d, y + uy * d, z)))
        rings.append(ring)
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    for j in range(steps):
        a, b = rings[j], rings[j + 1]
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.data.materials.append(mat)
    link(obj, coll)
    return obj


def cliff(seed=1, layers=10, base_rx=60.0, base_ry=20.0, layer_h=8.0):
    """Mesa/falaise : couches empilées, chacune légèrement en retrait, bords arrondis."""
    random.seed(seed)
    coll = new_collection("Falaise_%d" % seed)
    z = 0.0
    rx, ry = base_rx, base_ry
    objs = []
    for k in range(layers):
        h = layer_h * random.uniform(0.7, 1.4)
        mat = material("Strate_%d" % (k % len(STRATA) + 1), STRATA[k % len(STRATA)])
        pts = outline(96, rx, ry, seed * 10 + k * 0.35, 0.07)
        o = slab("Strate_%d_%d" % (k % len(STRATA) + 1, k), pts, z, h, mat, coll, seed=seed * 7 + k * 1.3)
        finish(o, subsurf=0, angle=40)
        objs.append(o)
        z += h
        # retrait irrégulier : marches et corniches
        shrink = random.uniform(0.9, 0.96) if random.random() < 0.3 else random.uniform(0.985, 1.0)
        rx *= shrink
        ry *= shrink * random.uniform(0.95, 1.02)
    return coll, objs


# ------------------------------------------------------------------ saguaro (squelette + modificateur Skin)
def saguaro(seed=2, height=14.0):
    random.seed(seed)
    coll = new_collection("Saguaro_%d" % seed)
    me = bpy.data.meshes.new("Saguaro")
    bm = bmesh.new()
    trunk = [bm.verts.new((0, 0, z)) for z in [0, height * 0.35, height * 0.7, height]]
    for a, b in zip(trunk, trunk[1:]):
        bm.edges.new((a, b))
    radii = {v: 1.0 for v in trunk}
    arms = random.randint(1, 3)
    for k in range(arms):
        ang = k * 2.2 + random.uniform(-0.3, 0.3)
        y0 = height * random.uniform(0.32, 0.55)
        d = Vector((math.cos(ang), math.sin(ang), 0))
        root = bm.verts.new((0, 0, y0))
        # rattache la base du bras au tronc par l'arête la plus proche
        bm.edges.new((root, min(trunk, key=lambda v: abs(v.co.z - y0))))
        elbow = bm.verts.new(tuple(d * 3.0 + Vector((0, 0, y0 + 0.6))))
        tip = bm.verts.new(tuple(d * 3.2 + Vector((0, 0, y0 + height * random.uniform(0.3, 0.42)))))
        bm.edges.new((root, elbow))
        bm.edges.new((elbow, tip))
        radii[root], radii[elbow], radii[tip] = 0.7, 0.65, 0.6
    bm.verts.index_update()
    rlist = {v.index: r for v, r in radii.items()}
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Cactus", me)
    link(obj, coll)
    skin = obj.modifiers.new("Peau", "SKIN")
    for v in me.vertices:
        r = rlist.get(v.index, 1.0) * height * 0.085
        me.skin_vertices[0].data[v.index].radius = (r, r)
    me.skin_vertices[0].data[0].use_root = True
    obj.data.materials.append(material("Cactus", CACTUS, 0.6))
    finish(obj, subsurf=2)
    return coll, [obj]


# ------------------------------------------------------------------ rocher arrondi
def boulder(seed=3, size=6.0):
    coll = new_collection("Rocher_%d" % seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=size)
    obj = bpy.context.active_object
    for c in obj.users_collection:
        c.objects.unlink(obj)
    link(obj, coll)
    obj.name = "Rocher"
    for v in obj.data.vertices:
        p = v.co
        n = noise.noise(p * (0.9 / size) + Vector((seed, 0, 0)))
        v.co = p * (1 + 0.22 * n)
        v.co.z *= 0.68
        if v.co.z < -size * 0.25:
            v.co.z = -size * 0.25 + (v.co.z + size * 0.25) * 0.2
    obj.data.materials.append(material("Rocher", ROCK[seed % 2], 0.9))
    bpy.context.view_layer.objects.active = obj
    dec = obj.modifiers.new("Simplifier", "DECIMATE")
    dec.ratio = 0.35
    finish(obj, subsurf=0)
    return coll, [obj]


# ------------------------------------------------------------------ export et aperçu
def export(coll, filename):
    bpy.ops.object.select_all(action="DESELECT")
    for o in coll.all_objects:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, filename), use_selection=True, apply_unit_scale=True,
                             axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE")
    bpy.ops.object.select_all(action="DESELECT")


def preview(path):
    scene = bpy.context.scene
    # sol de sable
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, -0.5))
    ground = bpy.context.active_object
    ground.data.materials.append(material("Sable", SAND, 1))
    # lumière chaude + ciel
    sun = bpy.data.lights.new("Soleil", "SUN")
    sun.energy = 3.2
    sun.color = (1, 0.93, 0.82)
    so = bpy.data.objects.new("Soleil", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(35))
    scene.collection.objects.link(so)
    world = bpy.data.worlds.new("Ciel")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.45, 0.7, 1.0, 1)
    bg.inputs[1].default_value = 0.9
    scene.world = world
    cam = bpy.data.cameras.new("Cam")
    cam.lens = 32
    co = bpy.data.objects.new("Cam", cam)
    scene.collection.objects.link(co)
    co.location = (-45, -150, 40)
    co.rotation_euler = (math.radians(76), 0, math.radians(-14))
    scene.camera = co
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__" and not globals().get("KIT_IMPORT"):
    reset()
    c1, _ = cliff(seed=1)
    c2, _ = saguaro(seed=2)
    c3, _ = boulder(seed=3)
    # export à l'origine, puis on écarte les modèles pour l'aperçu
    export(c1, "falaise_test.fbx")
    export(c2, "saguaro_test.fbx")
    export(c3, "rocher_test.fbx")
    for o in c1.all_objects:
        o.location.y += 20
    for o in c2.all_objects:
        o.location = (-38, -40, 0)
    for o in c3.all_objects:
        o.location = (30, -45, 1)
    preview(os.path.join(OUT, "apercu_test.png"))
    print("TERMINE", OUT)
