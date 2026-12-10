# Outils communs du kit « Azur section 1 » (Blender 5.3, lancé depuis MCP ou --background).
# Chaque asset : haute définition (sculpture procédurale) -> basse définition (décimation + UV) -> bake PBR.
import bpy, bmesh, math, random, os
from mathutils import Vector, noise

ROOT = r"C:\Users\bloub\Downloads\jeux\roblox\TurboCircuit"
OUT = os.path.join(ROOT, "assets", "art")
TEX = os.path.join(OUT, "textures")
os.makedirs(TEX, exist_ok=True)

SCENE = "ArtS1"


def scene():
	"""Scène dédiée, pour ne pas toucher à celle de l'utilisateur."""
	sc = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
	bpy.context.window.scene = sc
	sc.render.engine = "CYCLES"
	sc.cycles.device = "GPU"
	sc.cycles.samples = 16
	sc.unit_settings.system = "METRIC"
	return sc


def collection(name):
	sc = scene()
	col = bpy.data.collections.get(name)
	if not col:
		col = bpy.data.collections.new(name)
		sc.collection.children.link(col)
	return col


def clear_collection(name):
	col = bpy.data.collections.get(name)
	if col:
		for o in list(col.objects):
			bpy.data.objects.remove(o, do_unlink=True)
	return collection(name)


def mesh_object(name, bm, col):
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new(name, me)
	col.objects.link(ob)
	return ob


def apply_modifiers(ob):
	dg = bpy.context.evaluated_depsgraph_get()
	ev = ob.evaluated_get(dg)
	me = bpy.data.meshes.new_from_object(ev)
	old = ob.data
	ob.modifiers.clear()
	ob.data = me
	bpy.data.meshes.remove(old)


def select_only(*obs):
	for o in bpy.context.view_layer.objects:
		o.select_set(False)
	for o in obs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = obs[-1]


def fbm(p, octaves=5, lac=2.0, gain=0.5):
	a, f, s = 1.0, 1.0, 0.0
	for _ in range(octaves):
		s += a * noise.noise(p * f)
		a *= gain
		f *= lac
	return s


def tri_count(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)
