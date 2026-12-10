# Équipements de circuit : rail Armco (glissière à double onde), mur de pneus sanglé, vibreur en relief,
# panneau de distance. Géométrie modélisée par script, matériaux procéduraux bakés sur l'objet lui-même.
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix
import common as C
import materials as MA


# ------------------------------------------------------------------ matériaux procéduraux
def _bsdf_mat(name):
	m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	nt.nodes.clear()
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	b = nt.nodes.new("ShaderNodeBsdfPrincipled")
	nt.links.new(b.outputs[0], out.inputs[0])
	return m, nt, b


def galvanized():
	"""Acier galvanisé : gris clair moucheté (paillettes de zinc), coulures et poussière en bas."""
	m, nt, b = _bsdf_mat("M_Galva_HD")
	L = nt.links.new
	tc = nt.nodes.new("ShaderNodeTexCoord")
	vor = nt.nodes.new("ShaderNodeTexVoronoi")
	vor.inputs["Scale"].default_value = 40
	L(tc.outputs["Object"], vor.inputs["Vector"])
	spang = MA._ramp(nt, (0, 0), [(0.0, (0.55, 0.57, 0.58)), (1.0, (0.72, 0.73, 0.74))])
	L(vor.outputs["Color"], spang.inputs[0])
	dirt_n = nt.nodes.new("ShaderNodeTexNoise")
	dirt_n.inputs["Scale"].default_value = 3
	dirt_n.inputs["Detail"].default_value = 8
	L(tc.outputs["Object"], dirt_n.inputs["Vector"])
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	L(tc.outputs["Object"], sep.inputs[0])
	low = nt.nodes.new("ShaderNodeMapRange")
	low.inputs["From Min"].default_value = 0.2
	low.inputs["From Max"].default_value = 0.7
	low.inputs["To Min"].default_value = 0.8
	low.inputs["To Max"].default_value = 0.0
	L(sep.outputs["Z"], low.inputs[0])
	dm = nt.nodes.new("ShaderNodeMath")
	dm.operation = "MULTIPLY"
	L(low.outputs[0], dm.inputs[0])
	L(dirt_n.outputs["Fac"], dm.inputs[1])
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	mix.inputs[7].default_value = (*MA.lin((0.36, 0.31, 0.25)), 1)
	L(dm.outputs[0], mix.inputs[0])
	L(spang.outputs[0], mix.inputs[6])
	L(mix.outputs[2], b.inputs["Base Color"])
	b.inputs["Metallic"].default_value = 1.0
	rr = nt.nodes.new("ShaderNodeMapRange")
	rr.inputs["To Min"].default_value = 0.32
	rr.inputs["To Max"].default_value = 0.6
	L(dirt_n.outputs["Fac"], rr.inputs[0])
	L(rr.outputs[0], b.inputs["Roughness"])
	return m


def rubber(name="M_Caoutchouc_HD", rgb=(0.08, 0.08, 0.085), rough=0.85, worn=True):
	"""Caoutchouc / peinture mate : grain fin, usure claire et poussière."""
	m, nt, b = _bsdf_mat(name)
	L = nt.links.new
	tc = nt.nodes.new("ShaderNodeTexCoord")
	n = nt.nodes.new("ShaderNodeTexNoise")
	n.inputs["Scale"].default_value = 6
	n.inputs["Detail"].default_value = 10
	L(tc.outputs["Object"], n.inputs["Vector"])
	ramp = MA._ramp(nt, (0, 0), [(0.35, rgb), (0.75, tuple(min(1, c * 1.5 + 0.06) for c in rgb) if worn else rgb)])
	L(n.outputs["Fac"], ramp.inputs[0])
	L(ramp.outputs[0], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = rough
	g = nt.nodes.new("ShaderNodeTexNoise")
	g.inputs["Scale"].default_value = 120
	L(tc.outputs["Object"], g.inputs["Vector"])
	bump = nt.nodes.new("ShaderNodeBump")
	bump.inputs["Strength"].default_value = 0.25
	bump.inputs["Distance"].default_value = 0.002
	L(g.outputs["Fac"], bump.inputs["Height"])
	L(bump.outputs[0], b.inputs["Normal"])
	return m


# ------------------------------------------------------------------ bake sur l'objet lui-même
def bake_self(ob, size=1024, samples=24):
	"""Dépliage UV puis bake des matériaux procéduraux de `ob` dans un seul jeu de textures."""
	sc = C.scene()
	C.select_only(ob)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.006, scale_to_bounds=False)
	bpy.ops.uv.pack_islands(margin=0.006, rotate=True)
	bpy.ops.object.mode_set(mode="OBJECT")
	sc.cycles.samples = samples
	sc.render.bake.use_selected_to_active = False
	sc.render.bake.margin = 6
	imgs = {}
	for k, nc in (("color", False), ("normal", True), ("rough", True)):
		name = f"{ob.name}_{k}"
		old = bpy.data.images.get(name)
		if old:
			bpy.data.images.remove(old)
		imgs[k] = bpy.data.images.new(name, size, size)
		if nc:
			imgs[k].colorspace_settings.name = "Non-Color"
	targets = []
	for slot in ob.material_slots:
		nt = slot.material.node_tree
		tn = nt.nodes.new("ShaderNodeTexImage")
		targets.append((nt, tn))

	def run(kind, key, **kw):
		for nt, tn in targets:
			tn.image = imgs[key]
			nt.nodes.active = tn
		bpy.ops.object.bake(type=kind, **kw)

	sc.render.bake.normal_space = "TANGENT"
	run("NORMAL", "normal")
	sc.render.bake.use_pass_direct = False
	sc.render.bake.use_pass_indirect = False
	sc.render.bake.use_pass_color = True
	# la passe « diffuse » d'un métal est noire : métal à 0 le temps du bake de couleur
	metal_saved = []
	for nt, tn in targets:
		b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
		metal_saved.append((b, b.inputs["Metallic"].default_value))
		b.inputs["Metallic"].default_value = 0.0
	run("DIFFUSE", "color", pass_filter={"COLOR"})
	for b, v in metal_saved:
		b.inputs["Metallic"].default_value = v
	run("ROUGHNESS", "rough")
	for nt, tn in targets:
		nt.nodes.remove(tn)
	for k, img in imgs.items():
		img.filepath_raw = os.path.join(C.TEX, f"{ob.name}_{k}.png")
		img.file_format = "PNG"
		img.save()
	metallic = max((next((n for n in s.material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")).inputs["Metallic"].default_value
		for s in ob.material_slots), default=0)
	m = bpy.data.materials.new(ob.name + "_M")
	m.use_nodes = True
	nt = m.node_tree
	b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = imgs["color"]
	tr = nt.nodes.new("ShaderNodeTexImage"); tr.image = imgs["rough"]
	tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = imgs["normal"]
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(tc.outputs[0], b.inputs["Base Color"])
	nt.links.new(tr.outputs[0], b.inputs["Roughness"])
	nt.links.new(tn.outputs[0], nm.inputs["Color"])
	nt.links.new(nm.outputs[0], b.inputs["Normal"])
	b.inputs["Metallic"].default_value = metallic
	ob.data.materials.clear()
	ob.data.materials.append(m)
	return m


# ------------------------------------------------------------------ géométrie
def _box(bm, center, size, rot=None, mat=0):
	g = bmesh.ops.create_cube(bm, size=1.0)
	for v in g["verts"]:
		v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
		if rot:
			v.co = rot @ v.co
		v.co += Vector(center)
	for f in {f for v in g["verts"] for f in v.link_faces}:
		f.material_index = mat
	return g


def _profile_extrude(bm, profile, length, segs, mat=0, x0=0.0):
	"""Extrude un profil fermé (liste (y, z)) le long de X."""
	rings = []
	for i in range(segs + 1):
		x = x0 + length * i / segs
		rings.append([bm.verts.new((x, y, z)) for y, z in profile])
	n = len(profile)
	for i in range(segs):
		for k in range(n):
			f = bm.faces.new((rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]))
			f.material_index = mat
	for ring, rev in ((rings[0], True), (rings[-1], False)):
		f = bm.faces.new(list(reversed(ring)) if rev else ring)
		f.material_index = mat


def _finish(bm, name, mats):
	col = C.collection("Equipements")
	old = bpy.data.objects.get(name)
	if old:
		bpy.data.objects.remove(old, do_unlink=True)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	ob = C.mesh_object(name, bm, col)
	for m in mats:
		ob.data.materials.append(m)
	return ob


def armco(length=4.0):
	"""Glissière : lisse à double onde (W) de 31 cm, entretoises, poteaux en C tous les 2 m."""
	bm = bmesh.new()
	# profil en W (épaisseur 4 mm), face avant vers -Y
	prof_front = []
	for i in range(25):
		z = 0.31 * i / 24
		y = -0.042 * (1 - math.cos(2 * math.pi * z / 0.155))
		prof_front.append((y, z))
	prof = prof_front + [(y + 0.004, z) for y, z in reversed(prof_front)]
	_profile_extrude(bm, [(y, z + 0.47) for y, z in prof], length, 8, mat=0, x0=-length / 2)
	# poteaux en C et entretoises
	for x in (-length / 2 + 0.5, length / 2 - 1.5):
		_box(bm, (x, 0.19, 0.38), (0.075, 0.006, 1.05), mat=0)          # âme
		for s in (-1, 1):
			_box(bm, (x + s * 0.036, 0.155, 0.38), (0.006, 0.075, 1.05), mat=0)  # ailes
		_box(bm, (x, 0.06, 0.62), (0.14, 0.16, 0.2), mat=0)               # entretoise
		for dz in (-0.05, 0.05):                                           # boulons
			g = bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.014, radius2=0.014, depth=0.02)
			for v in g["verts"]:
				v.co = Matrix.Rotation(math.pi / 2, 3, "X") @ v.co + Vector((x, -0.088, 0.625 + dz))
	return _finish(bm, "Rail_Armco", [galvanized()])


def tyre_wall(width=1.6, rows=4, paint_top=True):
	"""Mur de pneus : colonnes de pneus empilés, sangle de façade (bande transporteuse) boulonnée."""
	bm = bmesh.new()
	r_out, r_in, w = 0.31, 0.19, 0.2
	cols = int(width / (2 * r_out))
	for c in range(cols):
		for rrow in range(rows):
			x = -width / 2 + r_out + c * 2 * r_out
			z = w / 2 + rrow * w
			g = bmesh.ops.create_cone(bm, cap_ends=False, segments=20, radius1=r_out, radius2=r_out, depth=w)
			gi = bmesh.ops.create_cone(bm, cap_ends=False, segments=20, radius1=r_in, radius2=r_in, depth=w)
			mat = 1 if (paint_top and rrow == rows - 1 and c % 2 == 0) else 0
			for gg in (g, gi):
				for v in gg["verts"]:
					v.co += Vector((x, 0.35, z))
				for f in {f for v in gg["verts"] for f in v.link_faces}:
					f.material_index = mat
			# flancs (anneaux entre rayon intérieur et extérieur)
			for zz in (z - w / 2, z + w / 2):
				ring_o = [bm.verts.new((x + math.cos(a) * r_out, 0.35 + math.sin(a) * r_out, zz)) for a in [2 * math.pi * k / 20 for k in range(20)]]
				ring_i = [bm.verts.new((x + math.cos(a) * r_in, 0.35 + math.sin(a) * r_in, zz)) for a in [2 * math.pi * k / 20 for k in range(20)]]
				for k in range(20):
					f = bm.faces.new((ring_o[k], ring_o[(k + 1) % 20], ring_i[(k + 1) % 20], ring_i[k]))
					f.material_index = mat
	# sangle de façade
	_box(bm, (0, 0.035, rows * w / 2), (width, 0.012, rows * w * 0.92), mat=2)
	for c in range(cols):
		for zz in (0.25, rows * w - 0.25):
			_box(bm, (-width / 2 + r_out + c * 2 * r_out, 0.025, zz), (0.05, 0.012, 0.05), mat=3)
	return _finish(bm, "Mur_Pneus", [rubber(), rubber("M_Pneu_Peint_HD", (0.86, 0.86, 0.84), 0.7),
		rubber("M_Sangle_HD", (0.12, 0.12, 0.13), 0.8), galvanized()])


def kerb(length=3.0, width=1.0):
	"""Vibreur : bande bombée à stries transversales, moitié rouge moitié blanche (peinture usée)."""
	bm = bmesh.new()
	nx, ny = 60, 8
	verts = []
	for i in range(nx + 1):
		x = -length / 2 + length * i / nx
		row = []
		for j in range(ny + 1):
			y = -width / 2 + width * j / ny
			t = j / ny
			z = 0.05 * math.sin(math.pi * min(1, t * 1.4)) ** 0.6 if t < 0.72 else 0.05 * (1 - (t - 0.72) / 0.28)
			z += 0.012 * max(0, math.sin(2 * math.pi * x / 0.25)) * (1 if 0.1 < t < 0.85 else 0)
			row.append(bm.verts.new((x, y, z)))
		verts.append(row)
	for i in range(nx):
		for j in range(ny):
			f = bm.faces.new((verts[i][j], verts[i + 1][j], verts[i + 1][j + 1], verts[i][j + 1]))
			f.material_index = 0 if (i // (nx // 2)) == 0 else 1
	# jupe pour ne pas voir dessous
	for i in range(nx):
		for j, side in ((0, -1), (ny, 1)):
			a, b = verts[i][j], verts[i + 1][j]
			a2 = bm.verts.new((a.co.x, a.co.y, -0.08))
			b2 = bm.verts.new((b.co.x, b.co.y, -0.08))
			f = bm.faces.new((a, b, b2, a2) if side < 0 else (b, a, a2, b2))
			f.material_index = 0 if (i // (nx // 2)) == 0 else 1
	return _finish(bm, "Vibreur", [rubber("M_Peinture_Rouge_HD", (0.72, 0.10, 0.09), 0.55),
		rubber("M_Peinture_Blanche_HD", (0.86, 0.86, 0.83), 0.55)])


def distance_board():
	"""Panneau de distance : cadre acier, plaque blanche (chiffre ajouté dans Roblox), 2 poteaux."""
	bm = bmesh.new()
	_box(bm, (0, 0, 1.5), (1.2, 0.03, 0.9), mat=1)
	for s in (-1, 1):
		_box(bm, (s * 0.62, 0, 1.5), (0.04, 0.05, 0.98), mat=0)
		_box(bm, (s * 0.45, 0.04, 0.6), (0.06, 0.06, 1.6), mat=0)
	for z in (1.03, 1.97):
		_box(bm, (0, 0, z), (1.28, 0.05, 0.04), mat=0)
	_box(bm, (0, 0.04, 0.04), (1.2, 0.25, 0.08), mat=2)
	return _finish(bm, "Panneau_Distance", [galvanized(), rubber("M_Plaque_HD", (0.92, 0.92, 0.9), 0.5, worn=False),
		MA.limestone("M_Socle_HD", scale=1.0)])
