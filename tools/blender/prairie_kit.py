# Kit « prairie » (Circuit Azur, Vallée Sinueuse) : arbres ronds touffus, sapins, haies, cailloux,
# falaises rocheuses arrondies à sommet herbeux. Modèles originaux, même pipeline que desert_kit.py.
# Usage : blender --background --python tools/blender/prairie_kit.py   (ou depuis la console Python de Blender)
import bpy, bmesh, math, os, random, sys, importlib
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import desert_kit as D  # noqa: E402  (helpers et assemblage communs)
importlib.reload(D)

D.COLORS.update({
    "herbe": (0.47, 0.74, 0.30), "feuille1": (0.27, 0.55, 0.22), "feuille2": (0.38, 0.66, 0.26), "feuille3": (0.52, 0.77, 0.32),
    "troncfonce": (0.36, 0.25, 0.17), "sapin": (0.18, 0.44, 0.27), "roche1": (0.86, 0.66, 0.46), "roche2": (0.74, 0.54, 0.38),
})
LEAVES = ["feuille1", "feuille2", "feuille3"]


def make_round_tree(name, coll, seed, s):
    """Arbre rond : tronc court et branches, houppier en grappe de boules (3 verts)."""
    g = D.group(name, coll)
    random.seed(seed)
    top = (0, 0, round(4.5 * s, 3))
    edges = [((0, 0, 0), top)]
    radii = {(0, 0, 0): 0.75 * s, top: 0.5 * s}
    ends = [top]
    for k in range(3):
        a = k * 2.1 + random.uniform(-0.4, 0.4)
        tip = (round(math.cos(a) * 2.2 * s, 3), round(math.sin(a) * 2.2 * s, 3), round(top[2] + random.uniform(1.2, 2.2) * s, 3))
        edges.append((top, tip))
        radii[tip] = 0.28 * s
        ends.append(tip)
    D.skin_tree(name + "_t", "troncfonce", edges, radii, coll, g)
    # grappe : grosse boule centrale + boules autour, couleurs mêlées
    c = Vector((0, 0, top[2] + 3.2 * s))
    D.noisy_sphere(name + "_c", "feuille2", tuple(c), (4.2 * s, 4.2 * s, 3.6 * s), coll, g, seed=seed, rough=0.12)
    for k in range(random.randint(5, 8)):
        a = random.uniform(0, math.pi * 2)
        e = random.uniform(-0.4, 0.7)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))) * 3.6 * s
        r = random.uniform(1.8, 2.8) * s
        D.noisy_sphere(name + "_%d" % k, LEAVES[k % 3], tuple(c + d), (r, r, r * 0.9), coll, g, seed=seed + k, rough=0.12, subdiv=2)
    return g


def make_pine(name, coll, seed, s):
    g = D.group(name, coll)
    random.seed(seed)
    D.skin_tree(name + "_t", "troncfonce", [((0, 0, 0), (0, 0, round(3 * s, 3)))], {(0, 0, 0): 0.55 * s, (0, 0, round(3 * s, 3)): 0.45 * s}, coll, g, subsurf=1)
    z = 2.2 * s
    for k in range(4):
        r = (3.6 - k * 0.75) * s
        h = (4.2 - k * 0.6) * s
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=14, radius1=r, radius2=r * 0.12, depth=h)
        for v in bm.verts:
            v.co.z += z + h / 2
            v.co.x += random.uniform(-0.08, 0.08) * s
        o = D.mesh_obj(name + "_%d" % k, bm, "sapin", coll, g)
        D.A.finish(o, subsurf=1, angle=50)
        z += h * 0.55
    return g


def make_hedge(name, coll, seed, s):
    g = D.group(name, coll)
    random.seed(seed)
    for k in range(random.randint(3, 5)):
        c = (random.uniform(-1.2, 1.2) * s, random.uniform(-0.8, 0.8) * s, s * 0.7)
        D.noisy_sphere(name + "_%d" % k, LEAVES[(k + seed) % 3], c, (s * 1.1, s * 1.1, s * 0.85), coll, g, seed=seed + k, rough=0.2, subdiv=2)
    return g


def rock_block(name, key, center, size, coll, parent, seed):
    """Bloc de roche arrondi à facettes : cube subdivisé, déformé par du bruit, arêtes adoucies."""
    from mathutils import noise
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)  # sommets à ±1 : size = demi-dimensions
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=3, use_grid_fill=True)
    for v in bm.verts:
        p = v.co.copy()
        n = noise.noise(p * 2.2 + Vector((seed, seed * 0.7, 0)))
        v.co = Vector((p.x * size[0], p.y * size[1], p.z * size[2])) * (1 + 0.2 * n) + Vector(center)
    o = D.mesh_obj(name, bm, key, coll, parent)
    b = o.modifiers.new("Biseau", "BEVEL")
    b.width = min(size) * 0.12
    b.segments = 2
    D.A.finish(o, subsurf=1, angle=35)
    return o


def make_green_cliff(name, coll, seed, w, h):
    """Falaise rocheuse : gros blocs beiges à facettes, d'inégales hauteurs, sommets d'herbe et touffes."""
    g = D.group(name, coll)
    random.seed(seed)
    n = 4
    for k in range(n):
        x = (k - (n - 1) / 2) * w / n
        hh = h * random.uniform(0.7, 1.0)
        bw = w / n * random.uniform(0.62, 0.72)
        key = "roche1" if k % 2 == 0 else "roche2"
        rock_block(name + "_r%d" % k, key, (x, random.uniform(-2, 2), hh / 2), (bw, w * 0.2, hh / 2), coll, g, seed * 3 + k)
        rock_block(name + "_h%d" % k, "herbe", (x, 0, hh + 0.6), (bw * 1.02, w * 0.205, 1.4), coll, g, seed * 5 + k)
        if random.random() < 0.6:
            t = make_round_tree(name + "_a%d" % k, coll, seed * 7 + k, random.uniform(0.6, 0.9))
            t.parent = g
            t.location = (x + random.uniform(-0.3, 0.3) * bw, random.uniform(-3, 3), hh + 1.5)
    return g


def prairie_items(coll):
    items = []
    items += [make_round_tree("ArbreRond%d" % k, coll, 20 + k, s) for k, s in enumerate([1.0, 1.25, 0.85, 1.4], 1)]
    items += [make_pine("Sapin%d" % k, coll, 30 + k, s) for k, s in enumerate([1.0, 1.3], 1)]
    items += [make_hedge("Haie%d" % k, coll, 40 + k, s) for k, s in enumerate([1.6, 1.1], 1)]
    items += [D.make_rock("Caillou%d" % k, coll, 50 + k, s, "roche%d" % (k % 2 + 1)) for k, s in enumerate([2.5, 5, 10], 1)]
    items += [make_green_cliff("FalaiseVerte%d" % k, coll, 60 + k, w, h) for k, (w, h) in enumerate([(70, 40), (90, 55), (60, 30)], 1)]
    return items


if __name__ == "__main__":
    D.run("PrairieKit", "prairie_kit.fbx", prairie_items)
