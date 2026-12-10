# Rochers et falaises de calcaire : volume taillé par plans de fracture, puis strates horizontales,
# éclats (Voronoi) et grain fin en déplacement. Donne la version haute définition à « baker ».
import bpy, bmesh, math, random
from mathutils import Vector, Matrix
import common as C


def _tex(name, kind, **kw):
	t = bpy.data.textures.get(name) or bpy.data.textures.new(name, kind)
	for k, v in kw.items():
		setattr(t, k, v)
	return t


def _displace(ob, tex, strength, mid=0.5, coords="OBJECT", direction="NORMAL"):
	m = ob.modifiers.new(tex.name, "DISPLACE")
	m.texture = tex
	m.strength = strength
	m.mid_level = mid
	m.texture_coords = "LOCAL"
	m.direction = direction
	return m


def chunk(name, seed, dims, cuts=16, flat_base=True, col=None):
	"""Bloc taillé : icosphère étirée coupée par des plans aléatoires (faces nettes de calcaire)."""
	rnd = random.Random(seed)
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=4, radius=0.5)
	bmesh.ops.scale(bm, vec=Vector(dims), verts=bm.verts)
	for i in range(cuts):
		n = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.5, 1.0))).normalized()
		# rayon de l'ellipsoïde dans cette direction, plan coupé à 55-85 % de ce rayon
		r = 0.5 / math.sqrt((n.x / dims[0]) ** 2 + (n.y / dims[1]) ** 2 + (n.z / dims[2]) ** 2)
		d = r * rnd.uniform(0.55, 0.85)
		geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
		res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=n * d, plane_no=n, clear_outer=True)
		edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
		if edges:
			bmesh.ops.holes_fill(bm, edges=edges, sides=0)
	if flat_base:
		geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
		res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, -dims[2] * 0.32), plane_no=(0, 0, -1), clear_outer=True)
		edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
		if edges:
			bmesh.ops.holes_fill(bm, edges=edges, sides=0)
	# poser la base à z = 0
	zmin = min(v.co.z for v in bm.verts)
	bmesh.ops.translate(bm, vec=(0, 0, -zmin), verts=bm.verts)
	return C.mesh_object(name, bm, col)


# bibliothèque : nom -> (graine, dimensions m, échelle de détail, coupes, triangles bas niveau, strates)
SPECS = {
	"Rocher_A": (3, (3.2, 2.6, 2.2), 2.6, 16, 2400, 1.0),        # bloc taillé moyen
	"Rocher_B": (11, (4.2, 3.0, 1.5), 3.0, 14, 2400, 1.3),       # dalle basse, lits bien marqués
	"Rocher_C": (23, (1.8, 1.6, 3.0), 2.2, 18, 2200, 0.8),       # pierre dressée
	"Rocher_D": (41, (1.3, 1.1, 0.8), 1.0, 12, 900, 0.6),        # petite pierre de bord de piste
	"Affleurement": (57, (9.0, 6.0, 4.0), 6.0, 22, 5000, 1.4),   # formation rocheuse
}


def build(name, bake_size=1024):
	"""Construit la version HD puis la basse définition bakée d'un élément de SPECS."""
	import bpy, bake as B, materials as MA
	seed, dims, scale, cuts, tris, strata = SPECS[name]
	col_hd = C.collection("Rochers_HD")
	col = C.collection("Rochers")
	for n in (name, name + "_HD"):
		o = bpy.data.objects.get(n)
		if o:
			bpy.data.objects.remove(o, do_unlink=True)
	hd = chunk(name + "_HD", seed, dims, cuts=cuts, col=col_hd)
	sculpt(hd, seed, scale, strata=strata, voxel=max(scale / 120, 0.02))
	hd.data.materials.append(MA.limestone(scale=max(1.0, scale / 3)) if scale <= 3 else MA.limestone("M_Calcaire_HD_grand", scale=scale / 3))
	low = B.make_low(hd, name, tris, col)
	B.bake(low, hd, bake_size, extrusion=scale * 0.05)
	return low


CLIFFS = {
	# nom : (graine, largeur, hauteur, épaisseur, triangles bas niveau)
	"Falaise_A": (71, 22.0, 12.0, 6.0, 9000),
	"Falaise_B": (89, 16.0, 17.0, 6.0, 9000),
	"Falaise_C": (97, 12.0, 8.0, 5.0, 6000),   # pan bas, raccord avec le terrain
}


def cliff(name, seed, W, Hh, D, col, res=0.12):
	"""Paroi de calcaire en 2,5D : façade (vers -Y) déplacée, dos plat, dessus irrégulier.
	Façade = lits horizontaux (chaque lit avance ou recule) découpés en blocs par des diaclases
	verticales, avec fruit (la paroi recule en montant), bombements et grain."""
	rnd = random.Random(seed)
	off = Vector((rnd.uniform(0, 99), rnd.uniform(0, 99), rnd.uniform(0, 99)))
	# lits
	beds, z = [], 0.0
	while z < Hh * 1.3:
		th = rnd.uniform(0.7, 2.4)
		beds.append((z, th, rnd.uniform(-0.25, 1.0)))
		z += th
	# diaclases (positions x des fissures verticales, différentes d'un lit à l'autre en partie)
	# diaclases : peu nombreuses, chacune ne traverse qu'une partie des lits
	cracks = sorted(rnd.uniform(-W / 2, W / 2) for _ in range(max(2, int(W / 4.5))))
	crack_in = {}
	block_off = {}

	def bed_of(zz):
		for k, (z0, th, r) in enumerate(beds):
			if zz < z0 + th:
				return k, z0, th, r
		return len(beds) - 1, *beds[-1]

	def depth(x, zz, top):
		# lits légèrement pendus et ondulés
		zb = zz + C.noise.noise(Vector((x * 0.11, 0, 1)) + off) * 0.7 + x * 0.035
		k, z0, th, r = bed_of(zb)
		t = min(max((zb - z0) / th, 0), 1)
		# fissures qui ondulent avec la hauteur
		xs = x + C.noise.noise(Vector((0, zz * 0.25, 2)) + off) * 0.9
		active = []
		for ci, c in enumerate(cracks):
			if (k, ci) not in crack_in:
				crack_in[(k, ci)] = rnd.random() < 0.55
			if crack_in[(k, ci)]:
				active.append(c)
		j = sum(1 for c in active if c < xs)
		key = (k, j)
		if key not in block_off:
			block_off[key] = rnd.uniform(-0.3, 0.6)
		d = r * 0.8 + block_off[key]
		# joint de lit : rainure arrondie, plus ou moins marquée
		d += (1 - _smooth(min(t, 1 - t) * th / 0.25)) * 0.3 * (0.5 + 0.5 * C.noise.noise(Vector((x * 0.3, k, 4)) + off))
		# fissure verticale : rainure en V
		dc = min((abs(xs - c) for c in active), default=9)
		d += (1 - _smooth(dc / 0.35)) * 0.7
		# fruit + grandes ondulations + bosses moyennes (cassent la planéité des blocs) + grain
		d += zz * 0.12
		d += C.fbm(Vector((x * 0.08, zz * 0.08, 0)) + off, 3) * 1.8
		d += C.fbm(Vector((x * 0.35, zz * 0.35, 5)) + off, 3) * 0.4
		d += C.fbm(Vector((x * 1.2, zz * 1.2, 3)) + off, 2) * 0.08
		# arrondi des arêtes du sommet et des côtés
		d += _smooth((zz - (top - 0.8)) / 0.8) * 0.6
		d += _smooth((abs(x) - (W / 2 - 3.0)) / 3.0) * 3.0
		return d

	nx = int(W / res) + 1
	nz = int(Hh * 1.15 / res) + 1
	bm = bmesh.new()
	grid = []
	tops = []
	for i in range(nx):
		x = -W / 2 + i * W / (nx - 1)
		top = Hh * (0.72 + 0.28 * min(1, max(0, C.fbm(Vector((x * 0.1, 0, 7)) + off, 3) * 0.6 + 0.5))) \
			- _smooth((abs(x) - W * 0.3) / (W * 0.2)) * Hh * 0.25
		tops.append(top)
		col_v = []
		for k in range(nz):
			zz = top * k / (nz - 1)
			col_v.append(bm.verts.new((x, depth(x, zz, top), zz)))
		grid.append(col_v)
	for i in range(nx - 1):
		for k in range(nz - 1):
			bm.faces.new((grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]))
	# dessus : du bord haut vers le dos (légère pente), puis dos plat et côtés
	back = D + 2.0
	topback = [bm.verts.new((grid[i][-1].co.x, back, tops[i] - 0.4)) for i in range(nx)]
	botback = [bm.verts.new((grid[i][0].co.x, back, 0)) for i in range(nx)]
	for i in range(nx - 1):
		bm.faces.new((grid[i][-1], grid[i + 1][-1], topback[i + 1], topback[i]))
		bm.faces.new((topback[i], topback[i + 1], botback[i + 1], botback[i]))
		bm.faces.new((botback[i], botback[i + 1], grid[i + 1][0], grid[i][0]))
	for i, side in ((0, -1), (nx - 1, 1)):
		ring = grid[i] + [topback[i], botback[i]]
		f = bm.faces.new(ring if side > 0 else list(reversed(ring)))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	return C.mesh_object(name, bm, col)


def build_cliff(name, bake_size=1024):
	import bpy, bake as B, materials as MA
	seed, W, Hh, D, tris = CLIFFS[name]
	col_hd = C.collection("Rochers_HD")
	col = C.collection("Rochers")
	for n in (name, name + "_HD"):
		o = bpy.data.objects.get(n)
		if o:
			bpy.data.objects.remove(o, do_unlink=True)
	hd = cliff(name + "_HD", seed, W, Hh, D, col_hd)
	for f in hd.data.polygons:
		f.use_smooth = True
	for o in bpy.data.objects:  # l'AO du bake ne doit voir que la falaise
		if o.type == "MESH" and o is not hd:
			o.hide_render = True
	hd.data.materials.append(MA.limestone("M_Calcaire_HD_falaise", scale=5.0))
	low = B.make_low(hd, name, tris, col)
	B.bake(low, hd, bake_size, extrusion=0.25)
	return low


def _smooth(t):
	t = min(max(t, 0.0), 1.0)
	return t * t * (3 - 2 * t)


def sculpt(ob, seed, scale, strata=1.0, voxel=None, layer=None):
	"""Remaillage régulier puis déplacement vertex par vertex. `scale` = taille typique (m).
	- strates : lits horizontaux d'épaisseur variable, joints creusés, certains lits en retrait ;
	- fissures verticales (crêtes de bruit) ; - érosion douce + grain fin."""
	rnd = random.Random(seed)
	r = ob.modifiers.new("Remesh", "REMESH")
	r.mode = "VOXEL"
	r.voxel_size = voxel or scale / 120
	# arêtes adoucies (usure) avant le détail
	sm = ob.modifiers.new("Usure", "SMOOTH")
	sm.factor = 0.8
	sm.iterations = 6
	C.apply_modifiers(ob)
	layer = layer or scale * 0.16
	off = Vector((rnd.uniform(0, 100), rnd.uniform(0, 100), rnd.uniform(0, 100)))
	# lits : limites cumulées d'épaisseurs aléatoires, retrait propre à chaque lit
	zs, z = [], -scale
	while z < scale * 3:
		zs.append(z)
		z += layer * rnd.uniform(0.5, 1.6)
	inset = [rnd.uniform(0, 1) ** 2 for _ in zs]
	me = ob.data
	# normales lues AVANT de bouger les sommets (sinon Blender les recalcule au fil de la boucle)
	base = [(v.co.copy(), v.normal.copy()) for v in me.vertices]
	for v, (p, n) in zip(me.vertices, base):
		horiz = Vector((n.x, n.y, 0))
		hl = horiz.length
		# quel lit ?
		k = 0
		while k + 1 < len(zs) and zs[k + 1] <= p.z:
			k += 1
		th = zs[k + 1] - zs[k] if k + 1 < len(zs) else layer
		t = (p.z - zs[k]) / th
		joint = 1 - _smooth(min(t, 1 - t) * th / (layer * 0.22)) # 1 au joint, 0 au milieu du lit
		d = -(joint * 0.4 + inset[k] * 0.6) * scale * 0.045 * strata * hl
		# érosion douce (le détail fin passe par la normal map)
		d += C.fbm((p + off) * (1.8 / scale), 3) * scale * 0.03
		v.co = p + n * d
	me.update()
	for f in me.polygons:
		f.use_smooth = True
	return ob
