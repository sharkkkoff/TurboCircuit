# Haute définition -> basse définition + textures PBR bakées (couleur, normale OpenGL, rugosité).
# Les PNG vont dans assets/art/textures ; le matériau bas niveau les utilise (export GLB embarqué).
import bpy, os
import common as C


def make_low(hd, name, tris, col):
	"""Copie décimée de `hd` (environ `tris` triangles) avec UV automatiques."""
	low = hd.copy()
	low.data = hd.data.copy()
	low.name = name
	low.data.name = name
	col.objects.link(low)
	d = low.modifiers.new("Decimate", "DECIMATE")
	d.ratio = min(1.0, tris / max(C.tri_count(hd), 1))
	d.use_collapse_triangulate = True
	C.apply_modifiers(low)
	for f in low.data.polygons:
		f.use_smooth = True
	C.select_only(low)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
	bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
	bpy.ops.object.mode_set(mode="OBJECT")
	return low


def _image(name, size, non_color):
	img = bpy.data.images.get(name)
	if img:
		bpy.data.images.remove(img)
	img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
	if non_color:
		img.colorspace_settings.name = "Non-Color"
	return img


def bake(low, hd, size=1024, extrusion=0.05, samples=32):
	sc = C.scene()
	sc.cycles.samples = samples
	sc.render.bake.use_selected_to_active = True
	sc.render.bake.cage_extrusion = extrusion
	sc.render.bake.max_ray_distance = extrusion * 4
	sc.render.bake.margin = 8
	base = low.name
	imgs = {
		"color": _image(base + "_color", size, False),
		"normal": _image(base + "_normal", size, True),
		"rough": _image(base + "_rough", size, True),
	}
	m = bpy.data.materials.new(base + "_M")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	nodes = {}
	for i, (k, img) in enumerate(imgs.items()):
		n = nt.nodes.new("ShaderNodeTexImage")
		n.image = img
		n.location = (-600, 300 - i * 300)
		nodes[k] = n
	low.data.materials.clear()
	low.data.materials.append(m)
	hd.hide_render = False
	C.select_only(hd, low)

	def run(kind, img_key, **kw):
		nt.nodes.active = nodes[img_key]
		bpy.ops.object.bake(type=kind, **kw)

	sc.render.bake.normal_space = "TANGENT"
	run("NORMAL", "normal")
	sc.render.bake.use_pass_direct = False
	sc.render.bake.use_pass_indirect = False
	sc.render.bake.use_pass_color = True
	run("DIFFUSE", "color", pass_filter={"COLOR"})
	run("ROUGHNESS", "rough")
	for k, img in imgs.items():
		img.filepath_raw = os.path.join(C.TEX, f"{base}_{k}.png")
		img.file_format = "PNG"
		img.save()
	# matériau final (ce que l'export GLB emportera)
	L = nt.links.new
	L(nodes["color"].outputs[0], bsdf.inputs["Base Color"])
	L(nodes["rough"].outputs[0], bsdf.inputs["Roughness"])
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nm.location = (-250, -300)
	L(nodes["normal"].outputs[0], nm.inputs["Color"])
	L(nm.outputs[0], bsdf.inputs["Normal"])
	bsdf.inputs["Metallic"].default_value = 0.0
	hd.hide_render = True
	hd.hide_set(True)
	return m
