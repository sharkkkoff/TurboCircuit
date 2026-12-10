# Kit « ville » (Port Néon) : immeubles originaux avec façades détaillées (grilles de fenêtres en retrait,
# bandeaux d'étage, retraits, toits techniques, antennes, arêtes néon, rez-de-chaussée commerçant avec auvent).
# Pièces nommées par matériau : beton (façade), fenetre (vitres allumées, néon), vitrenoire (vitres éteintes),
# neon (arêtes recolorées par immeuble dans Roblox), toit (équipements).
# Usage : blender --background --python tools/blender/city_kit.py   (ou depuis la console Python de Blender)
# Unités : studs ; un étage = 4 studs.
import bpy, bmesh, math, os, random, sys, importlib
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import desert_kit as D  # noqa: E402
importlib.reload(D)

D.COLORS.update({
    "beton": (0.2, 0.21, 0.25), "fenetre": (1.0, 0.86, 0.6), "vitrenoire": (0.08, 0.1, 0.14),
    "neon": (0.0, 0.9, 1.0), "toit": (0.12, 0.12, 0.14),
})
FLOOR = 4.0


class Batch:
    """Accumule des boîtes dans un seul maillage par matériau (peu d'objets, peu de draw calls)."""

    def __init__(self):
        self.bms = {}

    def box(self, key, size, center):
        bm = self.bms.setdefault(key, bmesh.new())
        res = bmesh.ops.create_cube(bm, size=1.0)
        for v in res["verts"]:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)

    def build(self, name, coll, parent):
        for key, bm in self.bms.items():
            o = D.mesh_obj("%s_%s" % (name, key), bm, key, coll, parent)
            o.name = key
            D.A.finish(o, subsurf=0, smooth=False)


def facade(b, rng, x0, x1, y0, y1, z0, floors, lit=0.6, win=1.6, gap=0.9):
    """Grilles de fenêtres sur les 4 faces d'un volume (x0..x1, y0..y1), étages à partir de z0."""
    for f in range(floors):
        z = z0 + f * FLOOR + FLOOR * 0.55
        b.box("beton", (x1 - x0 + 0.3, y1 - y0 + 0.3, 0.35), ((x0 + x1) / 2, (y0 + y1) / 2, z0 + f * FLOOR))  # bandeau
        for axis in ("x", "y"):
            a0, a1 = (x0, x1) if axis == "x" else (y0, y1)
            n = max(1, int((a1 - a0 - gap) // (win + gap)))
            step = (a1 - a0) / n
            for k in range(n):
                c = a0 + step * (k + 0.5)
                key = "fenetre" if rng.random() < lit else "vitrenoire"
                for side in (0, 1):
                    if axis == "x":
                        b.box(key, (win, 0.2, FLOOR * 0.55), (c, (y0, y1)[side] + (-0.05 if side == 0 else 0.05), z))
                    else:
                        b.box(key, (0.2, win, FLOOR * 0.55), ((x0, x1)[side] + (-0.05 if side == 0 else 0.05), c, z))


def block(b, x0, x1, y0, y1, z0, z1, key="beton"):
    b.box(key, (x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))


def neon_edges(b, x0, x1, y0, y1, z0, z1, top=True):
    for x in (x0, x1):
        for y in (y0, y1):
            b.box("neon", (0.35, 0.35, z1 - z0), (x, y, (z0 + z1) / 2))
    if top:
        for y in (y0, y1):
            b.box("neon", (x1 - x0, 0.35, 0.35), ((x0 + x1) / 2, y, z1))
        for x in (x0, x1):
            b.box("neon", (0.35, y1 - y0, 0.35), (x, (y0 + y1) / 2, z1))


def roof_gear(b, rng, x0, x1, y0, y1, z):
    """Équipements de toit : caissons de clim, local technique, antenne."""
    block(b, x0 + 1, x1 - 1, y0 + 1, y1 - 1, z, z + 0.6, "toit")
    for _ in range(rng.randint(2, 4)):
        cx, cy = rng.uniform(x0 + 3, x1 - 3), rng.uniform(y0 + 3, y1 - 3)
        b.box("toit", (rng.uniform(2, 4), rng.uniform(2, 3), rng.uniform(1.2, 2.2)), (cx, cy, z + 1.2))
    if rng.random() < 0.6:
        b.box("toit", (0.3, 0.3, rng.uniform(8, 16)), ((x0 + x1) / 2, (y0 + y1) / 2, z + 5))


def make_tower(name, coll, seed, w, d, floors, tiers=1):
    """Tour avec retraits successifs (tiers) : chaque niveau un peu plus étroit."""
    g = D.group(name, coll)
    rng = random.Random(seed)
    b = Batch()
    z = 0.0
    hw, hd = w / 2, d / 2
    per = floors // tiers
    for t in range(tiers):
        n = per if t < tiers - 1 else floors - per * (tiers - 1)
        z1 = z + n * FLOOR
        block(b, -hw + 0.3, hw - 0.3, -hd + 0.3, hd - 0.3, z, z1)
        facade(b, rng, -hw, hw, -hd, hd, z, n, lit=rng.uniform(0.45, 0.75))
        neon_edges(b, -hw, hw, -hd, hd, z, z1, top=True)
        z = z1
        hw *= 0.78
        hd *= 0.78
    roof_gear(b, rng, -hw / 0.78, hw / 0.78, -hd / 0.78, hd / 0.78, z)
    b.build(name, coll, g)
    return g


def make_shopblock(name, coll, seed, w, d, floors):
    """Immeuble bas : rez-de-chaussée commerçant vitré avec auvent, étages d'habitation, balcons."""
    g = D.group(name, coll)
    rng = random.Random(seed)
    b = Batch()
    hw, hd = w / 2, d / 2
    # rez-de-chaussée : grandes vitrines allumées + auvent
    block(b, -hw + 0.3, hw - 0.3, -hd + 0.3, hd - 0.3, 0, FLOOR * 1.4)
    b.box("fenetre", (w * 0.8, 0.2, FLOOR * 0.9), (0, -hd - 0.05, FLOOR * 0.6))
    b.box("neon", (w * 0.86, 1.6, 0.25), (0, -hd - 0.8, FLOOR * 1.25))
    top = FLOOR * 1.4 + floors * FLOOR
    block(b, -hw + 0.3, hw - 0.3, -hd + 0.3, hd - 0.3, FLOOR * 1.4, top)
    facade(b, rng, -hw, hw, -hd, hd, FLOOR * 1.4, floors, lit=rng.uniform(0.5, 0.8), win=1.3, gap=1.2)
    for f in range(1, floors, 2):
        b.box("toit", (w * 0.7, 1.2, 0.25), (0, -hd - 0.6, FLOOR * 1.4 + f * FLOOR))  # balcons
    block(b, -hw, hw, -hd, hd, top, top + 0.6, "toit")  # corniche
    neon_edges(b, -hw, hw, -hd, hd, FLOOR * 1.4, top, top=False)
    roof_gear(b, rng, -hw, hw, -hd, hd, top + 0.6)
    b.build(name, coll, g)
    return g


def city_items(coll):
    return [
        make_tower("Tour1", coll, 1, 22, 18, 30, tiers=1),
        make_tower("Tour2", coll, 2, 26, 24, 40, tiers=3),
        make_tower("Tour3", coll, 3, 18, 18, 22, tiers=2),
        make_tower("Tour4", coll, 4, 30, 16, 16, tiers=1),
        make_shopblock("Immeuble1", coll, 5, 24, 16, 4),
        make_shopblock("Immeuble2", coll, 6, 20, 20, 7),
    ]


if __name__ == "__main__":
    D.run("CityKit", "city_kit.fbx", city_items)
