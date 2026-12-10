# Export GLB (textures embarquées) d'objets de la scène ArtS1 vers assets/art/<nom>.glb
import bpy, os
import common as C


def glb(names, file_name):
	C.scene()
	obs = [bpy.data.objects[n] for n in names]
	saved = {o: (o.location.copy(), o.hide_get()) for o in obs}
	shift = obs[0].location.copy()  # les pièces d'un même asset partagent ce décalage
	for o in obs:
		o.hide_set(False)
		o.location = o.location - shift  # pivot au pied du modèle
	C.select_only(*obs)
	path = os.path.join(C.OUT, file_name + ".glb")
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, use_active_scene=True, export_apply=True,
		export_yup=True, export_image_format="AUTO", export_materials="EXPORT", export_cameras=False,
		export_lights=False, export_animations=False)
	for o, (loc, hid) in saved.items():
		o.location = loc
		o.hide_set(hid)
	return path, os.path.getsize(path)
