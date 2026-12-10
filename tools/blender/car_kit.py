# Kit des voitures (designs originaux) : une carrosserie lissée par design de CarModel.DESIGNS + une roue commune.
# Chaque matériau est un objet nommé (peinture, vitre, noir, chrome, phare, feu, pneu, jante) : Roblox les recolore
# et choisit le matériau d'après ce nom ; la peinture prend la couleur de la voiture.
# Usage : blender --background --python tools/blender/car_kit.py   (ou depuis la console Python de Blender)
# Repère : longueur sur Y (avant = -Y), largeur sur X, hauteur sur Z ; unités = studs (CarModel remet à l'échelle).
import bpy, bmesh, math, os, sys, importlib
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import desert_kit as D  # noqa: E402
importlib.reload(D)

D.COLORS.update({
    "peinture": (0.75, 0.10, 0.10), "vitre": (0.12, 0.16, 0.22), "noir": (0.05, 0.05, 0.06), "chrome": (0.85, 0.86, 0.88),
    "phare": (1.0, 0.97, 0.88), "feu": (0.9, 0.05, 0.05), "pneu": (0.06, 0.06, 0.07), "jante": (0.78, 0.79, 0.82),
    "bande": (0.95, 0.95, 0.95),
})

# mêmes valeurs que DESIGNS dans src/ReplicatedStorage/TurboCircuit/CarModel.lua
DESIGNS = {
    "gt": dict(L=15.5, W=7.2, clr=0.7, H=2.1, r=1.5, cab=(6.2, 2.0, 5.8, 0.9), wing=0.6, nose=3.0),
    "fusee": dict(L=17, W=7.3, clr=0.6, H=1.9, r=1.5, cab=(5.2, 1.8, 5.5, 1.6), wing=1.0, nose=4.0),
    "lutin": dict(L=12.4, W=6.6, clr=0.8, H=2.5, r=1.4, cab=(6.6, 2.6, 5.9, 0.6), wing=0, nose=1.8),
    "spectre": dict(L=18, W=8.0, clr=0.5, H=1.7, r=1.6, cab=(5.0, 1.6, 5.4, 1.0), wing=0.8, nose=4.4),
    "bloc": dict(L=14.2, W=7.4, clr=1.4, H=2.7, r=1.9, cab=(8.0, 2.5, 6.6, 1.5), wing=0, nose=1.2, boxy=True),
    "vortex": dict(L=17.4, W=8.0, clr=0.5, H=1.6, r=1.6, cab=(4.6, 1.5, 5.0, 1.5), wing=1.1, nose=4.6, fins=True),
}


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def loft(name, key, coll, parent, stations, n_exp=4.0, M=24, xo=0.0):
    """Surface fermée passant par des sections en « rectangle arrondi » : stations = [(y, demi-largeur, z_bas, z_haut, retrait_haut)]."""
    bm = bmesh.new()
    rings = []
    for y, hw, z0, z1, taper in stations:
        ring = []
        zm, hh = (z0 + z1) / 2, (z1 - z0) / 2
        for k in range(M):
            a = 2 * math.pi * k / M
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2 / n_exp), c) * hw
            z = math.copysign(abs(s) ** (2 / n_exp), s) * hh + zm
            if s > 0:  # flancs qui rentrent vers le haut (tumblehome)
                x *= 1 - taper * s
            ring.append(bm.verts.new((x + xo, y, z)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(M):
            bm.faces.new((r0[k], r0[(k + 1) % M], r1[(k + 1) % M], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return D.mesh_obj(name, bm, key, coll, parent)


def box(name, key, coll, parent, size, loc, rot=(0, 0, 0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    o = D.mesh_obj(name, bm, key, coll, parent)
    o.location = loc
    o.rotation_euler = rot
    if bevel > 0:
        b = o.modifiers.new("Biseau", "BEVEL")
        b.width = bevel
        b.segments = 2
    D.A.finish(o, subsurf=0, angle=40)
    return o


def cylinder(name, key, coll, parent, radius, depth, loc, axis="X", verts=24):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=depth)
    o = D.mesh_obj(name, bm, key, coll, parent)
    o.location = loc
    if axis == "X":
        o.rotation_euler = (0, math.pi / 2, 0)
    elif axis == "Y":
        o.rotation_euler = (math.pi / 2, 0, 0)
    D.A.finish(o, subsurf=0, angle=35)
    return o


def make_car(body, coll):
    d = DESIGNS[body]
    g = D.group("Car_" + body, coll)
    L, W, clr, H, r = d["L"], d["W"], d["clr"], d["H"], d["r"]
    boxy = d.get("boxy", False)
    floor = clr + 0.25
    # caisse plus basse qu'avant (sportive) : le haut des ailes dépasse à peine le haut des roues
    top = clr + r * (0.55 if boxy else 0.35) + H * (1.0 if boxy else 0.8)
    n_exp = 9.0 if boxy else 7.0  # sections presque carrées : flancs tendus, arêtes nettes
    front0 = -L / 2
    tF = (d["nose"] * 0.75 + r * 0.6) / L
    tR = (L - r * 1.3) / L

    def profile(t):
        """(hauteur du dessus, demi-largeur) le long de la voiture : nez bas, long capot, ailes élargies."""
        if boxy:
            return top * (0.85 + 0.15 * smoothstep(0, 0.12, t)), W / 2 * (0.94 + 0.06 * smoothstep(0, 0.1, t))
        z = 0.36 + 0.36 * smoothstep(0.0, 0.3, t) + 0.14 * smoothstep(0.3, 0.45, t) + 0.1 * smoothstep(0.55, 0.8, t)
        z *= 1 - 0.06 * smoothstep(0.92, 1, t)
        flare = 0.05 * (math.exp(-((t - tF) / 0.08) ** 2) + math.exp(-((t - tR) / 0.09) ** 2))  # ailes bombées
        hw = W / 2 * (0.9 + 0.1 * smoothstep(0, 0.14, t)) * (1 - 0.05 * smoothstep(0.9, 1, t)) * (1 + flare)
        return floor + (top - floor) * z, hw

    st = []
    for k in range(25):
        t = k / 24
        ztop, hw = profile(t)
        st.append((front0 + t * L, hw, floor, ztop, 0.14))
    caisse = loft("Car_%s_caisse" % body, "peinture", coll, g, st, n_exp=n_exp)
    caisse.modifiers.new("Lissage", "SUBSURF").levels = 1
    D.A.finish(caisse, subsurf=0, smooth=True)
    # passages de roue creusés dans la caisse
    wx = W / 2 - 0.35
    front = -L / 2
    back = (L - d["nose"]) / 2 + d["nose"] / 2
    wzF = front + d["nose"] * 0.75 + r * 0.6
    wzR = back - r * 1.3
    cutters = []
    for wy in (wzF, wzR):
        for sx in (-1, 1):  # seulement les flancs : le capot reste entier
            cutters.append(cylinder("coupe", "noir", coll, None, r * 1.12, 2.6, (sx * (W / 2 + 0.2), wy, r), axis="X"))
    for c in cutters:
        m = caisse.modifiers.new("Arche", "BOOLEAN")
        m.operation = "DIFFERENCE"
        m.object = c
        m.solver = "EXACT"
        bpy.context.view_layer.objects.active = caisse
        bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.data.objects.remove(c, do_unlink=True)
    # habitacle vitré (bulle effilée) et toit couleur caisse
    cl, ch, cw, cz = d["cab"]
    c0 = cz - cl / 2
    gst = []
    for k in range(7):
        t = k / 6
        y = c0 + t * cl
        bump = math.sin(math.pi * min(1, max(0, (t * 1.15 - 0.05)))) ** (0.6 if not boxy else 0.15)
        zb = profile((y - front0) / L)[0]
        gst.append((y, cw / 2 * (0.88 + 0.12 * bump), zb - 0.3, zb + ch * (0.85 if not boxy else 1.0) * max(0.12, bump), 0.3 if not boxy else 0.05))
    vitre = loft("Car_%s_vitre" % body, "vitre", coll, g, gst, n_exp=5 if not boxy else 9, M=20)
    D.A.finish(vitre, subsurf=1, smooth=True)
    # intérieur sombre (sièges, tableau de bord)
    for s in (-1, 1):
        box("siege", "noir", coll, g, (0.8, 0.8, 1.0), (s * cw * 0.2, cz + cl * 0.15, profile((cz - front0) / L)[0] + 0.2), bevel=0.15)
    box("tableau", "noir", coll, g, (cw * 0.42, 0.35, 0.25), (0, c0 + 0.6, profile((c0 - front0) / L)[0] + 0.05), bevel=0.08)
    # phares, feux, calandre, rétroviseurs, échappements
    for s in (-1, 1):
        zn, hwn = profile(0.03)
        box("phare", "phare", coll, g, (1.5, 0.2, 0.13), (s * (hwn - 0.95), front + 0.3, zn - 0.25), rot=(0, 0, s * -0.12), bevel=0.04)
        box("noir_phare", "noir", coll, g, (1.6, 0.18, 0.32), (s * (hwn - 0.95), front + 0.33, zn - 0.25), bevel=0.05)
        # prise d'air latérale devant la roue arrière
        zi, hwi = profile(tR - 0.12)
        box("prise", "noir", coll, g, (0.2, 1.4, 0.45), (s * (hwi - 0.02), front0 + (tR - 0.12) * L, floor + (zi - floor) * 0.5), bevel=0.05)
        box("retro", "peinture", coll, g, (0.35, 0.22, 0.2), (s * (cw / 2 + 0.15), c0 + 0.6, profile((c0 + 0.6 - front0) / L)[0] + 0.15), bevel=0.06)
        cylinder("echappement", "chrome", coll, g, 0.22, 0.8, (s * 1.0, L / 2 - 0.1, floor + 0.35), axis="Y", verts=12)
    box("calandre", "noir", coll, g, (W * 0.5, 0.2, 0.4), (0, front + 0.25, floor + 0.4), bevel=0.08)
    box("splitter", "noir", coll, g, (W * 0.92, 0.7, 0.08), (0, front + 0.3, floor - 0.02), bevel=0.03)
    for s in (-1, 1):
        box("jupe", "noir", coll, g, (0.12, L * 0.42, 0.22), (s * (W / 2 - 0.05), 0.1, floor + 0.05))
    # bandeau de feux arrière sur toute la largeur
    zt, hwt = profile(0.995)
    box("feu", "feu", coll, g, (hwt * 1.7, 0.12, 0.14), (0, L / 2 - 0.02, zt - 0.3), bevel=0.03)
    box("diffuseur", "noir", coll, g, (W * 0.5, 0.5, 0.22), (0, L / 2 - 0.3, floor + 0.08))
    for k in range(-2, 3):
        box("ailette", "noir", coll, g, (0.06, 0.55, 0.3), (k * W * 0.09, L / 2 - 0.3, floor + 0.12))
    if not boxy:
        # ouïes sur le capot et bandes de course (de l'avant à l'arrière, collées au dessus de la caisse)
        zh, _ = profile(0.22)
        for s in (-1, 1):
            box("ouie", "noir", coll, g, (0.7, 0.9, 0.06), (s * 0.9, front0 + 0.22 * L, zh + 0.01), rot=(-0.12, 0, 0))
            bst = []
            for k in range(25):
                t = k / 24
                zz, _ = profile(t)
                bst.append((front0 + t * L, 0.28, zz - 0.06, zz + 0.025, 0.0))
            bande = loft("bande", "bande", coll, g, bst, n_exp=10, M=12, xo=s * 0.42)
            D.A.finish(bande, subsurf=0, smooth=True)
    # aileron
    if d["wing"] > 0:
        ztail = profile(0.95)[0] - 0.1  # haut de la caisse à l'arrière : les montants y sont posés
        wy = ztail + d["wing"]
        for s in (-1, 1):
            box("montant", "noir", coll, g, (0.12, 0.25, d["wing"] / 2 + 0.1), (s * W * 0.3, back - 1.0, ztail + d["wing"] / 2), bevel=0.03)
        box("aileron", "peinture", coll, g, (W * 0.47, 0.8, 0.1), (0, back - 0.9, wy + 0.08), rot=(-0.08, 0, 0), bevel=0.05)
    if d.get("fins"):
        for s in (-1, 1):
            box("derive", "peinture", coll, g, (0.1, 1.5, 0.45), (s * (W / 2 - 0.5), back - 2.6, top + 0.35), rot=(0.25, 0, 0), bevel=0.04)
    if boxy:
        box("galerie", "noir", coll, g, (cw * 0.4, cl * 0.3, 0.1), (0, cz, top + ch + 0.35))
        box("parechoc", "noir", coll, g, (W / 2 + 0.15, 0.3, 0.4), (0, front - 0.05, clr + r * 0.6), bevel=0.08)
    # repère pour CarModel : roues avant / arrière (cube invisible dans Roblox, sert à recaler l'avant)
    return g


def make_wheel(coll):
    """Roue unitaire (rayon 1, axe X) : pneu arrondi + jante chromée à 5 branches + disque de frein."""
    g = D.group("Roue", coll)
    # pneu = tore aplati (anneau) : la jante reste visible au centre
    bpy.ops.mesh.primitive_torus_add(major_radius=0.84, minor_radius=0.17, major_segments=40, minor_segments=12)
    pneu = bpy.context.active_object
    for c in pneu.users_collection:
        c.objects.unlink(pneu)
    coll.objects.link(pneu)
    pneu.name = "pneu"
    pneu.data.materials.append(D.mat("pneu"))
    pneu.parent = g
    pneu.rotation_euler = (0, math.pi / 2, 0)
    pneu.scale = (1, 1, 2.3)  # largeur du pneu le long de l'axe de la roue
    D.A.finish(pneu, subsurf=0, smooth=True)
    # jante en retrait du pneu, branches et moyeu qui dépassent (visibles des deux côtés)
    cylinder("jante", "jante", coll, g, 0.68, 0.5, (0, 0, 0), axis="X", verts=28)
    cylinder("disque", "noir", coll, g, 0.52, 0.66, (0, 0, 0), axis="X", verts=20)
    cylinder("moyeu", "chrome", coll, g, 0.17, 0.98, (0, 0, 0), axis="X", verts=12)
    for k in range(5):
        a = k * 2 * math.pi / 5
        box("branche", "chrome", coll, g, (0.47, 0.06, 0.26), (0, math.cos(a) * 0.36, math.sin(a) * 0.36), rot=(a, 0, 0))
    return g


def car_items(coll):
    return [make_car(b, coll) for b in DESIGNS] + [make_wheel(coll)]


def preview_cars(items):
    """Aperçu seulement (après l'export) : roues posées sur chaque voiture, rangée vue de trois quarts."""
    wheel = next(g for g in items if g.name == "Roue")
    for k, g in enumerate(it for it in items if it.name.startswith("Car_")):
        d = DESIGNS[g.name[4:]]
        g.location = (k * 14.0, 0, 0)
        L, W, r = d["L"], d["W"], d["r"]
        front = -L / 2
        for wy in (front + d["nose"] * 0.75 + r * 0.6, L / 2 - r * 1.3):
            for sx in (-1, 1):
                w = wheel.copy()
                bpy.context.scene.collection.objects.link(w)
                for c in wheel.children:
                    cc = c.copy()
                    bpy.context.scene.collection.objects.link(cc)
                    cc.parent = w
                w.location = (k * 14.0 + sx * (W / 2 - 0.35), wy, r)
                w.scale = (r, r, r)
    wheel.location = (0, 0, -100)
    D.A.preview(os.path.join(D.OUT, "car_kit.png"))
    cam = bpy.data.objects["Cam"]
    cam.location = (-12, -30, 12)
    cam.rotation_euler = (math.radians(72), 0, math.radians(-38))
    cam.data.lens = 40
    bpy.context.scene.render.filepath = os.path.join(D.OUT, "car_kit.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    items = D.run("CarKit", "car_kit.fbx", car_items, preview=not bpy.app.background)
    if bpy.app.background:
        preview_cars(items)
