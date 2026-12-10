# Emballe les textures de assets/textures dans un .glb (un plan par matériau) pour les envoyer sur Roblox
# avec l'Importeur 3D de Studio : il crée une SurfaceAppearance par plan, dont on recopie les images
# dans des MaterialVariant (voir LISEZMOI).
# blender -b -P tools/blender/texture_kit.py
import os
import bpy

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TEX = os.path.join(ROOT, "assets", "textures")
NAMES = ["asphalte", "beton", "metal", "peinture"]

bpy.ops.wm.read_factory_settings(use_empty=True)
for k, name in enumerate(NAMES):
	bpy.ops.mesh.primitive_plane_add(size=4, location=(k * 5, 0, 0))
	obj = bpy.context.active_object
	obj.name = "Tex_" + name
	mat = bpy.data.materials.new("Tex_" + name)
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

	def image(kind, linear):
		node = nt.nodes.new("ShaderNodeTexImage")
		node.image = bpy.data.images.load(os.path.join(TEX, f"{name}_{kind}.png"))
		if linear:
			node.image.colorspace_settings.name = "Non-Color"
		return node

	nt.links.new(image("color", False).outputs["Color"], bsdf.inputs["Base Color"])
	nt.links.new(image("rough", True).outputs["Color"], bsdf.inputs["Roughness"])
	nt.links.new(image("metal", True).outputs["Color"], bsdf.inputs["Metallic"])
	nmap = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(image("normal", True).outputs["Color"], nmap.inputs["Color"])
	nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
	obj.data.materials.append(mat)

out = os.path.join(ROOT, "assets", "TextureKit.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
print("ok", out)
