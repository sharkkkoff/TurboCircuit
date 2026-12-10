# Végétation méditerranéenne : pin parasol, cyprès, arbustes, touffes d'herbe sèche.
# Feuillage = cartes à alpha (atlas d'aiguilles / d'herbe) + volume intérieur sombre (pas de trous),
# normales des cartes orientées vers l'extérieur de la touffe (éclairage doux, comme un volume).
import bpy, bmesh, math, random
from mathutils import Vector, Matrix, Quaternion
import common as C


def _img(name):
	return bpy.data.images.get(name) or bpy.data.images.load(f"{C.TEX}\\{name}.png", check_existing=True)


def mat_textured(name, color, normal=None, rough=None, alpha=False, tint=(1, 1, 1)):
	m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	nt.nodes.clear()
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	b = nt.nodes.new("ShaderNodeBsdfPrincipled")
	nt.links.new(b.outputs[0], out.inputs[0])
	t = nt.nodes.new("ShaderNodeTexImage")
	t.image = _img(color)
	if tint != (1, 1, 1):
		mul = nt.nodes.new("ShaderNodeMix")
		mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
		mul.inputs[0].default_value = 1
		mul.inputs[7].default_value = (*tint, 1)
		nt.links.new(t.outputs[0], mul.inputs[6])
		nt.links.new(mul.outputs[2], b.inputs["Base Color"])
	else:
		nt.links.new(t.outputs[0], b.inputs["Base Color"])
	if alpha:
		nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
		for attr, val in (("blend_method", "CLIP"), ("surface_render_method", "DITHERED")):
			try:
				setattr(m, attr, val)  # export glTF : alphaMode MASK
			except Exception:
				pass
	if normal:
		tn = nt.nodes.new("ShaderNodeTexImage")
		tn.image = _img(normal)
		tn.image.colorspace_settings.name = "Non-Color"
		nm = nt.nodes.new("ShaderNodeNormalMap")
		nt.links.new(tn.outputs[0], nm.inputs["Color"])
		nt.links.new(nm.outputs[0], b.inputs["Normal"])
	if rough:
		tr = nt.nodes.new("ShaderNodeTexImage")
		tr.image = _img(rough)
		tr.image.colorspace_settings.name = "Non-Color"
		nt.links.new(tr.outputs[0], b.inputs["Roughness"])
	else:
		b.inputs["Roughness"].default_value = 0.8
	return m


def mat_flat(name, rgb, rough=0.9):
	m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
	m.use_nodes = True
	b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in rgb], 1)
	b.inputs["Roughness"].default_value = rough
	return m


# ------------------------------------------------------------------ tubes (tronc, branches)
def tube(bm, pts, radii, sides=10, v_scale=1.5, bark_noise=0.0, seed=0, uv=None):
	"""Tube le long de `pts` ; UV : u autour (2 répétitions), v = longueur / v_scale."""
	rnd = random.Random(seed)
	rings = []
	acc = 0.0
	prev_n = None
	for i, p in enumerate(pts):
		if i < len(pts) - 1:
			d = (pts[i + 1] - p).normalized()
		else:
			d = (p - pts[i - 1]).normalized()
		if i > 0:
			acc += (p - pts[i - 1]).length
		ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
		n1 = d.cross(ref).normalized()
		if prev_n is not None and n1.dot(prev_n) < 0:
			n1 = -n1
		prev_n = n1
		n2 = d.cross(n1).normalized()
		ring = []
		for s in range(sides + 1):
			a = 2 * math.pi * s / sides
			r = radii[i] * (1 + bark_noise * C.noise.noise(Vector((s * 0.7, acc * 2, seed))))
			ring.append((bm.verts.new(p + (n1 * math.cos(a) + n2 * math.sin(a)) * r), s / sides * 2, acc / v_scale))
		rings.append(ring)
	faces = []
	for i in range(len(rings) - 1):
		for s in range(sides):
			a, b, c, d = rings[i][s], rings[i][s + 1], rings[i + 1][s + 1], rings[i + 1][s]
			f = bm.faces.new((a[0], b[0], c[0], d[0]))
			faces.append((f, (a[1:], b[1:], c[1:], d[1:])))
	if uv is not None:
		uv.extend(faces)
	return rings


def _apply_uv(bm, faces):
	lay = bm.loops.layers.uv.verify()
	for f, uvs in faces:
		for loop, (u, v) in zip(f.loops, uvs):
			loop[lay].uv = (u, v)


def _curve(p0, p1, bend, n=8, rnd=None):
	"""Points d'une courbe douce de p0 à p1, courbée par `bend` (vecteur)."""
	pts = []
	for i in range(n + 1):
		t = i / n
		p = p0.lerp(p1, t) + bend * math.sin(math.pi * t)
		if rnd and 0 < i < n:
			p += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * 0.05
		pts.append(p)
	return pts


# ------------------------------------------------------------------ cartes de feuillage
def cards(bm, uvs_out, normals_out, center, radii, count, size, tiles, rnd, up_bias=0.6, outward=True, shell=None):
	"""`count` cartes autour de `center` dans un ellipsoïde `radii`. Chaque carte : quad dont le bas
	(base de la touffe) est vers l'intérieur. normals_out reçoit la normale « volume » de chaque coin."""
	for _ in range(count):
		# position dans l'ellipsoïde, plutôt vers la surface
		while True:
			v = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
			if 0.35 < v.length <= 1:
				break
		pos = center + Vector((v.x * radii[0], v.y * radii[1], v.z * radii[2]))
		out = Vector((v.x / radii[0], v.y / radii[1], v.z / radii[2] + up_bias)).normalized()
		# la touffe pousse vers l'extérieur et vers le haut ; carte orientée au hasard autour de cet axe
		grow = (out + Vector((rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), rnd.uniform(0, 0.4)))).normalized()
		side = grow.cross(Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()).normalized()
		s = size * rnd.uniform(0.75, 1.25)
		base = pos - grow * s * 0.35
		a = base - side * s * 0.5
		b = base + side * s * 0.5
		c = b + grow * s
		d = a + grow * s
		vs = [bm.verts.new(p) for p in (a, b, c, d)]
		f = bm.faces.new(vs)
		u0, v0, u1, v1 = tiles[rnd.randrange(len(tiles))]
		uvs_out.append((f, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))))
		nrm = [((p - center) * 0.6 + out * 0.8).normalized() for p in (a, b, c, d)] if outward else [out] * 4
		normals_out.append((f, nrm))


def _finish(bm, name, col, uv_faces, normal_faces, mat):
	_apply_uv(bm, uv_faces)
	idx = {f: i for i, f in enumerate(bm.faces)}
	order = {idx[f]: n for f, n in normal_faces}
	bm.faces.index_update()
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	col.objects.link(ob)
	me.materials.append(mat)
	for p in me.polygons:
		p.use_smooth = True
	if order:
		loops = [Vector((0, 0, 1))] * len(me.loops)
		for p in me.polygons:
			nrm = order.get(p.index)
			if nrm:
				for k, li in enumerate(p.loop_indices):
					loops[li] = nrm[k % len(nrm)]
			else:
				for li in p.loop_indices:
					loops[li] = p.normal
		me.normals_split_custom_set([tuple(n) for n in loops])
	return ob


def blob(bm, center, radii, rnd, subdiv=2, lump=0.25):
	"""Volume intérieur bosselé (ellipsoïde déformé)."""
	geom = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
	off = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
	for v in geom["verts"]:
		d = v.co.normalized()
		k = 1 + lump * C.noise.noise(d * 2.2 + off)
		v.co = center + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * k


NEEDLE_TILES = [(0.0, 0.5, 0.5, 1.0), (0.5, 0.5, 1.0, 1.0), (0.0, 0.0, 0.5, 0.5), (0.5, 0.0, 1.0, 0.5)]
GRASS_TILES = [(0.0, 0.0, 0.5, 1.0), (0.5, 0.0, 1.0, 1.0)]


def _parts_collection(name):
	col = C.collection("Vegetation")
	for o in list(col.objects):
		if o.name.startswith(name + "_"):
			bpy.data.objects.remove(o, do_unlink=True)
	return col


# ------------------------------------------------------------------ pin parasol
def pine(name, seed, H=12.0, R=5.5, lean=0.12, clusters=16):
	rnd = random.Random(seed)
	col = _parts_collection(name)
	bark = mat_textured("M_Ecorce", "Ecorce_color", "Ecorce_normal", "Ecorce_rough")
	needles = mat_textured("M_Aiguilles", "Aiguilles_color", alpha=True)
	inner = mat_flat("M_Feuillage_Interieur", (0.16, 0.22, 0.10))
	# tronc : penché, légèrement sinueux, évasé au pied
	top = Vector((math.cos(seed) * H * lean, math.sin(seed) * H * lean, H * 0.62))
	pts = _curve(Vector((0, 0, -0.3)), top, Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 0)), n=12, rnd=rnd)
	radii = [0.42 * (1 - 0.55 * (i / 12)) + (0.18 if i == 0 else 0.06 if i == 1 else 0) for i in range(13)]
	bm = bmesh.new()
	uvf = []
	tube(bm, pts, radii, sides=12, bark_noise=0.06, seed=seed, uv=uvf)
	# charpentières : 4 à 6 branches vers la couronne
	crown_c = top + Vector((0, 0, H * 0.22))
	ends = []
	nb = rnd.randint(4, 6)
	for k in range(nb):
		a = 2 * math.pi * k / nb + rnd.uniform(-0.3, 0.3)
		start = pts[rnd.randint(9, 12)]
		r = R * rnd.uniform(0.45, 0.8)
		end = crown_c + Vector((math.cos(a) * r, math.sin(a) * r, rnd.uniform(-0.6, 0.5)))
		ends.append(end)
		bp = _curve(start, end, Vector((0, 0, rnd.uniform(0.3, 1.0))), n=6)
		tube(bm, bp, [0.2 * (1 - 0.7 * i / 6) + 0.03 for i in range(7)], sides=7, seed=seed + k, uv=uvf)
		# rameau secondaire
		mid = bp[3]
		a2 = a + rnd.choice((-1, 1)) * rnd.uniform(0.5, 0.9)
		end2 = crown_c + Vector((math.cos(a2) * r * 0.9, math.sin(a2) * r * 0.9, rnd.uniform(-0.3, 0.6)))
		ends.append(end2)
		tube(bm, _curve(mid, end2, Vector((0, 0, 0.4)), n=4), [0.09 * (1 - 0.6 * i / 4) + 0.02 for i in range(5)], sides=6, uv=uvf)
	trunk = bmesh.new()
	_apply_uv(bm, uvf)
	me = bpy.data.meshes.new(name + "_Tronc")
	bm.to_mesh(me)
	bm.free()
	tr = bpy.data.objects.new(name + "_Tronc", me)
	col.objects.link(tr)
	me.materials.append(bark)
	for p in me.polygons:
		p.use_smooth = True
	# couronne en parasol : grappes aux bouts des branches + remplissage sur le dôme
	cl = list(ends)
	while len(cl) < clusters:
		a = rnd.uniform(0, 2 * math.pi)
		r = R * math.sqrt(rnd.uniform(0.05, 0.85))
		cl.append(crown_c + Vector((math.cos(a) * r, math.sin(a) * r, 0.5 - (r / R) ** 2 * 1.0 + rnd.uniform(-0.2, 0.2))))
	bmc, uvc, nc = bmesh.new(), [], []
	bmi = bmesh.new()
	for c in cl:
		rad = (rnd.uniform(1.6, 2.3), rnd.uniform(1.6, 2.3), rnd.uniform(0.55, 0.8))
		cards(bmc, uvc, nc, c, rad, 46, 1.7, NEEDLE_TILES, rnd, up_bias=0.9)
		blob(bmi, c + Vector((0, 0, -0.1)), (rad[0] * 0.62, rad[1] * 0.62, rad[2] * 0.5), rnd, subdiv=2)
	_finish(bmc, name + "_Aiguilles", col, uvc, nc, needles)
	_finish(bmi, name + "_Interieur", col, [], [], inner)
	return [o for o in col.objects if o.name.startswith(name + "_")]


# ------------------------------------------------------------------ cyprès
def cypress(name, seed, H=11.0, W=1.6):
	rnd = random.Random(seed)
	col = _parts_collection(name)
	bark = mat_textured("M_Ecorce", "Ecorce_color", "Ecorce_normal", "Ecorce_rough")
	needles = mat_textured("M_Aiguilles_Cypres", "Aiguilles_color", alpha=True, tint=(0.62, 0.72, 0.55))
	inner = mat_flat("M_Feuillage_Cypres", (0.10, 0.15, 0.08))
	bm, uvf = bmesh.new(), []
	tube(bm, [Vector((0, 0, -0.3)), Vector((0, 0, 1.2))], [0.22, 0.18], sides=8, uv=uvf)
	_apply_uv(bm, uvf)
	me = bpy.data.meshes.new(name + "_Tronc")
	bm.to_mesh(me)
	bm.free()
	tr = bpy.data.objects.new(name + "_Tronc", me)
	col.objects.link(tr)
	me.materials.append(bark)
	# fuseau : rayon max vers 35 % de la hauteur, pointe effilée
	def radius(z):
		t = z / H
		return W * (math.sin(math.pi * min(1, t * 1.25)) ** 0.7 if t < 0.4 else (1 - t) / 0.6 * 1.0) * 0.5 + 0.08
	bmc, uvc, nc = bmesh.new(), [], []
	bmi = bmesh.new()
	z = 0.9
	while z < H - 0.4:
		r = radius(z)
		c = Vector((rnd.uniform(-0.06, 0.06), rnd.uniform(-0.06, 0.06), z))
		cards(bmc, uvc, nc, c, (r * 1.05, r * 1.05, 0.55), int(10 + r * 12), 0.9, NEEDLE_TILES, rnd, up_bias=1.2)
		blob(bmi, c, (r * 0.8, r * 0.8, 0.6), rnd, subdiv=1, lump=0.18)
		z += 0.45
	_finish(bmc, name + "_Aiguilles", col, uvc, nc, needles)
	_finish(bmi, name + "_Interieur", col, [], [], inner)
	return [o for o in col.objects if o.name.startswith(name + "_")]


# ------------------------------------------------------------------ arbustes
def shrub(name, seed, W=1.6, Hh=1.2, n_clusters=5, tint=(0.85, 0.95, 0.75)):
	rnd = random.Random(seed)
	col = _parts_collection(name)
	needles = mat_textured(f"M_Aiguilles_{name}", "Aiguilles_color", alpha=True, tint=tint)
	inner = mat_flat("M_Feuillage_Arbuste", (0.14, 0.19, 0.09))
	bmc, uvc, nc = bmesh.new(), [], []
	bmi = bmesh.new()
	for k in range(n_clusters):
		a = rnd.uniform(0, 2 * math.pi)
		r = rnd.uniform(0, W * 0.3)
		c = Vector((math.cos(a) * r, math.sin(a) * r, Hh * rnd.uniform(0.35, 0.6)))
		rad = (W * rnd.uniform(0.3, 0.42), W * rnd.uniform(0.3, 0.42), Hh * rnd.uniform(0.35, 0.5))
		cards(bmc, uvc, nc, c, rad, 16, 0.75, NEEDLE_TILES, rnd, up_bias=0.5)
		blob(bmi, c, (rad[0] * 0.75, rad[1] * 0.75, rad[2] * 0.75), rnd, subdiv=2)
	_finish(bmc, name + "_Aiguilles", col, uvc, nc, needles)
	_finish(bmi, name + "_Interieur", col, [], [], inner)
	return [o for o in col.objects if o.name.startswith(name + "_")]


# ------------------------------------------------------------------ touffe d'herbe sèche
def grass_tuft(name, seed, Hh=0.7, n=5):
	rnd = random.Random(seed)
	col = _parts_collection(name)
	m = mat_textured("M_Herbe", "Herbe_color", alpha=True)
	bm, uvs, nrm = bmesh.new(), [], []
	for k in range(n):
		a = math.pi * k / n + rnd.uniform(-0.2, 0.2)
		d = Vector((math.cos(a), math.sin(a), 0))
		o = Vector((rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12), 0))
		w = Hh * rnd.uniform(0.7, 1.0)
		h = Hh * rnd.uniform(0.8, 1.15)
		lean = Vector((rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), 0)) * h
		vs = [bm.verts.new(p) for p in (o - d * w / 2, o + d * w / 2, o + d * w / 2 + lean + Vector((0, 0, h)), o - d * w / 2 + lean + Vector((0, 0, h)))]
		f = bm.faces.new(vs)
		u0, v0, u1, v1 = GRASS_TILES[rnd.randrange(2)]
		uvs.append((f, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))))
		nrm.append((f, [Vector((0, 0, 1))] * 4))  # herbe éclairée comme le sol
	_finish(bm, name + "_Herbe", col, uvs, nrm, m)
	return [o for o in col.objects if o.name.startswith(name + "_")]
