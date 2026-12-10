# Kit complet du désert stylisé (modèles originaux) pour Turbo Circuit Roblox.
# Usage : blender --background --python tools/blender/desert_kit.py
# Sortie : assets/desert_kit.fbx (un groupe nommé par modèle) + assets/apercu_kit.png
# Les objets sont nommés par couleur (strate1..4, cactus, fleur, tronc, feuille, boismort, buisson, rocher1, rocher2) :
# MapBuilder recolore les MeshParts importées d'après ce nom (Config.KIT_COLORS).
import bpy, bmesh, math, os, random, sys, importlib
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import desert_assets as A  # noqa: E402
importlib.reload(A)

OUT = A.OUT
COLORS = {
    "strate1": (0.93, 0.78, 0.62), "strate2": (0.85, 0.62, 0.45), "strate3": (0.95, 0.84, 0.70), "strate4": (0.78, 0.52, 0.38),
    "cactus": (0.30, 0.62, 0.36), "fleur": (1.0, 0.55, 0.65), "tronc": (0.48, 0.36, 0.26), "feuille": (0.55, 0.66, 0.30),
    "boismort": (0.62, 0.54, 0.46), "buisson": (0.64, 0.60, 0.38), "rocher1": (0.86, 0.66, 0.50), "rocher2": (0.76, 0.55, 0.41),
}


def mat(key):
    return A.material("M_" + key, COLORS[key], 0.6 if key in ("cactus", "fleur", "feuille") else 0.9)


def group(name, coll):
    e = bpy.data.objects.new(name, None)
    coll.objects.link(e)
    return e


def mesh_obj(name, bm, key, coll, parent):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(key, me)
    o.data.materials.append(mat(key))
    coll.objects.link(o)
    o.parent = parent
    return o


def noisy_sphere(name, key, center, size, coll, parent, seed=0.0, rough=0.2, subdiv=3, flatten=1.0, ribs=0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in bm.verts:
        p = v.co.copy()
        n = noise.noise(p * 1.4 + Vector((seed, seed * 0.3, 0)))
        r = 1 + rough * n
        if ribs:
            a = math.atan2(p.y, p.x)
            r *= 1 + 0.06 * math.cos(a * ribs)
        v.co = Vector((p.x * size[0] * r, p.y * size[1] * r, p.z * size[2] * r * flatten)) + Vector(center)
    o = mesh_obj(name, bm, key, coll, parent)
    A.finish(o, subsurf=0)
    return o


def skin_tree(name, key, edges, radii, coll, parent, subsurf=2):
    """Squelette (sommets + arêtes) habillé par le modificateur Skin puis lissé."""
    me = bpy.data.meshes.new(name)
    verts = sorted({p for e in edges for p in e})
    idx = {p: k for k, p in enumerate(verts)}
    me.from_pydata([list(p) for p in verts], [(idx[a], idx[b]) for a, b in edges], [])
    o = bpy.data.objects.new(key, me)
    coll.objects.link(o)
    o.parent = parent
    o.modifiers.new("Peau", "SKIN")
    for p, k in idx.items():
        r = radii.get(p, 0.5)
        me.skin_vertices[0].data[k].radius = (r, r)
    me.skin_vertices[0].data[0].use_root = True
    o.data.materials.append(mat(key))
    A.finish(o, subsurf=subsurf)
    return o


# ------------------------------------------------------------------ modèles
def make_cliff(name, coll, seed, layers, rx, ry, lh, shrinkage=True):
    g = group(name, coll)
    random.seed(seed)
    z = 0.0
    for k in range(layers):
        key = "strate%d" % (k % 4 + 1)
        h = lh * random.uniform(0.7, 1.4)
        pts = A.outline(96, rx, ry, seed * 10 + k * 0.35, 0.07)
        me_name = "%s_%d" % (name, k)
        o = A.slab(me_name, pts, z, h, mat(key), coll, seed=seed * 7 + k * 1.3)
        coll.objects.unlink(o) if False else None
        o.name = key
        o.parent = g
        A.finish(o, subsurf=0, angle=40)
        z += h
        if shrinkage:
            shrink = random.uniform(0.9, 0.96) if random.random() < 0.3 else random.uniform(0.985, 1.0)
            rx *= shrink
            ry *= shrink
    return g


def make_saguaro(name, coll, seed, height):
    g = group(name, coll)
    random.seed(seed)
    trunk = [(0, 0, 0), (0, 0, height * 0.35), (0, 0, height * 0.7), (0, 0, height)]
    edges = list(zip(trunk, trunk[1:]))
    radii = {p: height * 0.085 for p in trunk}
    radii[trunk[-1]] = height * 0.075
    for k in range(random.randint(1, 3)):
        ang = k * 2.2 + random.uniform(-0.3, 0.3)
        y0 = round(height * random.uniform(0.3, 0.55), 3)
        d = (math.cos(ang), math.sin(ang))
        root = (0, 0, y0)
        near = min(trunk, key=lambda p: abs(p[2] - y0))
        elbow = (round(d[0] * height * 0.2, 3), round(d[1] * height * 0.2, 3), round(y0 + height * 0.04, 3))
        tip = (round(d[0] * height * 0.22, 3), round(d[1] * height * 0.22, 3), round(y0 + height * random.uniform(0.28, 0.42), 3))
        edges += [(near, root), (root, elbow), (elbow, tip)]
        radii[root] = radii[elbow] = height * 0.06
        radii[tip] = height * 0.055
    skin_tree(name + "_m", "cactus", edges, radii, coll, g)
    if random.random() < 0.5:
        for k in range(3):
            noisy_sphere(name + "_f%d" % k, "fleur", (random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), height + 0.5), (0.45, 0.45, 0.35), coll, g, seed=k)
    return g


def make_barrel(name, coll, seed, s):
    g = group(name, coll)
    noisy_sphere(name + "_m", "cactus", (0, 0, s * 0.45), (s * 0.6, s * 0.6, s * 0.55), coll, g, seed=seed, rough=0.04, ribs=14)
    for k in range(4):
        a = k * math.pi / 2 + seed
        noisy_sphere(name + "_f%d" % k, "fleur", (math.cos(a) * s * 0.15, math.sin(a) * s * 0.15, s * 0.98), (s * 0.12,) * 3, coll, g, seed=k, rough=0.1, subdiv=2)
    return g


def make_prickly(name, coll, seed):
    g = group(name, coll)
    random.seed(seed)
    pads = [((0, 0, 1.6), 0.0)]
    for k in range(random.randint(3, 5)):
        base, _ = random.choice(pads)
        a = random.uniform(0, math.pi * 2)
        c = (base[0] + math.cos(a) * 1.0, base[1] + math.sin(a) * 1.0, base[2] + random.uniform(1.4, 2.2))
        pads.append((c, a))
    for k, (c, a) in enumerate(pads):
        o = noisy_sphere(name + "_p%d" % k, "cactus", (0, 0, 0), (1.1, 0.35, 1.5), coll, g, seed=seed + k, rough=0.06, subdiv=2)
        o.location = c
        o.rotation_euler = (random.uniform(-0.3, 0.3), 0, a)
    return g


def make_tree(name, coll, seed, s):
    g = group(name, coll)
    random.seed(seed)
    top = (round(random.uniform(-1, 1) * s, 3), round(random.uniform(-1, 1) * s, 3), round(6 * s, 3))
    edges = [((0, 0, 0), (0, 0, round(3 * s, 3))), ((0, 0, round(3 * s, 3)), top)]
    radii = {(0, 0, 0): 0.9 * s, (0, 0, round(3 * s, 3)): 0.7 * s, top: 0.5 * s}
    tips = []
    for k in range(3):
        a = k * 2.1 + random.uniform(-0.4, 0.4)
        tip = (round(top[0] + math.cos(a) * 3.5 * s, 3), round(top[1] + math.sin(a) * 3.5 * s, 3), round(top[2] + random.uniform(1.5, 2.8) * s, 3))
        edges.append((top, tip))
        radii[tip] = 0.3 * s
        tips.append(tip)
    skin_tree(name + "_t", "tronc", edges, radii, coll, g)
    for k, t in enumerate(tips):
        noisy_sphere(name + "_c%d" % k, "feuille", (t[0], t[1], t[2] + 0.6 * s), (4.2 * s, 4.2 * s, 1.3 * s), coll, g, seed=seed + k, rough=0.18)
    noisy_sphere(name + "_c", "feuille", (top[0], top[1], top[2] + 2.2 * s), (5 * s, 5 * s, 1.5 * s), coll, g, seed=seed + 9, rough=0.18)
    return g


def make_deadtree(name, coll, seed, s):
    g = group(name, coll)
    random.seed(seed)
    top = (0, 0, round(7 * s, 3))
    edges = [((0, 0, 0), top)]
    radii = {(0, 0, 0): 0.6 * s, top: 0.3 * s}
    for k in range(3):
        a = k * 2.0 + random.uniform(-0.5, 0.5)
        z = round(random.uniform(3.5, 6.5) * s, 3)
        base = (0, 0, z)
        tip = (round(math.cos(a) * 2.8 * s, 3), round(math.sin(a) * 2.8 * s, 3), round(z + 2 * s, 3))
        edges += [(base, tip)]
        radii[base] = 0.4 * s
        radii[tip] = 0.12 * s
        # rattache au tronc
        edges.append(((0, 0, 0), base))
    skin_tree(name + "_m", "boismort", edges, radii, coll, g, subsurf=1)
    return g


def make_bush(name, coll, seed, s):
    g = group(name, coll)
    random.seed(seed)
    for k in range(random.randint(3, 5)):
        c = (random.uniform(-1, 1) * s, random.uniform(-1, 1) * s, s * 0.5)
        noisy_sphere(name + "_%d" % k, "buisson", c, (s, s, s * 0.7), coll, g, seed=seed + k, rough=0.3, subdiv=2)
    return g


def make_rock(name, coll, seed, s, key="rocher1", flat=1.0):
    g = group(name, coll)
    noisy_sphere(name + "_m", key, (0, 0, s * 0.35 * flat), (s * 1.25, s, s * 0.8), coll, g, seed=seed, rough=0.25, subdiv=3, flatten=flat)
    return g


def make_hoodoo(name, coll, seed, s):
    g = group(name, coll)
    random.seed(seed)
    z = 0.0
    for k in range(random.randint(3, 5)):
        w = s * (1.2 - k * 0.12)
        h = s * random.uniform(0.7, 1.0)
        noisy_sphere(name + "_%d" % k, "strate%d" % (k % 2 + 1), (random.uniform(-0.1, 0.1) * s, 0, z + h * 0.5), (w * 0.6, w * 0.55, h * 0.62), coll, g, seed=seed + k, rough=0.12)
        z += h * 0.85
    noisy_sphere(name + "_cap", "rocher2", (0, 0, z + s * 0.25), (s * 0.75, s * 0.7, s * 0.28), coll, g, seed=seed + 20, rough=0.15)
    return g


# ------------------------------------------------------------------ assemblage (commun à tous les kits)
def run(kit_name, fbx_name, make_items, preview=True):
    """Vide la scène, construit les modèles, les range en grille et exporte le FBX."""
    if bpy.app.background:
        A.reset()
    else:
        # dans la fenêtre de Blender : on vide seulement la scène (l'interface reste)
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        for c in list(bpy.data.collections):
            bpy.data.collections.remove(c)
    coll = A.new_collection(kit_name)
    items = make_items(coll)
    # grille d'export (chaque groupe à part : l'importeur de Roblox garde la hiérarchie)
    for k, g in enumerate(items):
        g.location = ((k % 6) * 180.0, (k // 6) * 180.0, 0)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, fbx_name), use_selection=True, object_types={"EMPTY", "MESH"},
                             apply_unit_scale=True, axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE")
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in coll.all_objects if o.type == "MESH")
    print(kit_name, "TRIANGLES", tris, "OBJETS", len([o for o in coll.all_objects if o.type == "MESH"]))
    if not bpy.app.background:
        # vue d'ensemble en couleurs dans toutes les vues 3D
        for sc in bpy.data.screens:
            for area in sc.areas:
                if area.type == "VIEW_3D":
                    sp = area.spaces[0]
                    sp.clip_end = 50000
                    sp.shading.type = "MATERIAL"
                    sp.region_3d.view_location = (450, 250, 40)
                    sp.region_3d.view_distance = 1400
    elif preview:
        # aperçu : modèles alignés côte à côte (petits devant), caméra cadrée sur la rangée
        x = 0.0
        for g in sorted(items, key=lambda g: max((o.dimensions.x for o in g.children_recursive if o.type == "MESH"), default=1)):
            wdt = max((o.dimensions.x for o in g.children_recursive if o.type == "MESH"), default=1)
            g.location = (x + wdt / 2, 0, 0)
            x += wdt + 4
        A.preview(os.path.join(OUT, fbx_name.replace(".fbx", ".png")))
        cam = bpy.data.objects["Cam"]
        cam.location = (x / 2, -x * 0.55, x * 0.16)
        cam.rotation_euler = (math.radians(80), 0, 0)
        cam.data.clip_end = 10000
        bpy.context.scene.render.filepath = os.path.join(OUT, fbx_name.replace(".fbx", ".png"))
        bpy.ops.render.render(write_still=True)
    print("TERMINE", kit_name)
    return items


def desert_items(coll):
    items = []
    # falaises (parois longues) et buttes (mesas rondes)
    items += [make_cliff("Falaise1", coll, 1, 10, 60, 20, 8), make_cliff("Falaise2", coll, 2, 8, 70, 18, 9),
              make_cliff("Falaise3", coll, 3, 12, 55, 22, 7), make_cliff("Falaise4", coll, 4, 9, 80, 16, 8),
              make_cliff("Butte1", coll, 5, 9, 30, 28, 8), make_cliff("Butte2", coll, 6, 6, 22, 20, 7)]
    items += [make_saguaro("Saguaro%d" % k, coll, 10 + k, h) for k, h in enumerate([12, 16, 20, 9], 1)]
    items += [make_barrel("Tonneau1", coll, 1, 3.5), make_barrel("Tonneau2", coll, 2, 2.5)]
    items += [make_prickly("Figuier1", coll, 1), make_prickly("Figuier2", coll, 2)]
    items += [make_tree("Arbre1", coll, 1, 1.0), make_tree("Arbre2", coll, 2, 1.3), make_deadtree("ArbreMort1", coll, 3, 1.0)]
    items += [make_bush("Buisson1", coll, 1, 1.4), make_bush("Buisson2", coll, 2, 1.0)]
    items += [make_rock("Rocher1", coll, 1, 3), make_rock("Rocher2", coll, 2, 6, "rocher2"), make_rock("Rocher3", coll, 3, 12),
              make_rock("Dalle1", coll, 4, 8, "rocher2", flat=0.45)]
    items += [make_hoodoo("Cheminee1", coll, 1, 6), make_hoodoo("Cheminee2", coll, 2, 8)]
    return items


if __name__ == "__main__":
    run("DesertKit", "desert_kit.fbx", desert_items)
