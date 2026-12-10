# Matériaux procéduraux « source » (haute définition) : ils ne vont pas dans Roblox tels quels,
# ils sont bakés en textures PBR (couleur, normale, rugosité) sur les versions basse définition.
import bpy


def _n(nt, kind, loc, **kw):
	n = nt.nodes.new(kind)
	n.location = loc
	for k, v in kw.items():
		if k.startswith("in_"):
			n.inputs[k[3:].replace("_", " ")].default_value = v
		else:
			setattr(n, k, v)
	return n


def lin(c):
	"""Couleur écrite en sRGB (comme dans un sélecteur) -> valeur linéaire attendue par Blender."""
	return tuple(x ** 2.2 for x in c)


def _ramp(nt, loc, stops):
	r = _n(nt, "ShaderNodeValToRGB", loc)
	els = r.color_ramp.elements
	while len(els) > 1:
		els.remove(els[-1])
	els[0].position, els[0].color = stops[0][0], (*lin(stops[0][1]), 1)
	for pos, col in stops[1:]:
		e = els.new(pos)
		e.color = (*lin(col), 1)
	return r


def limestone(name="M_Calcaire_HD", tint=(1, 1, 1), scale=1.0):
	"""Calcaire ocre de la Riviera : lits de teintes différentes, coulures grises verticales,
	lichens, terre au pied, cavités assombries (AO), relief fin par bump. Coordonnées objet (mètres).
	`scale` agrandit les motifs (1 = rochers de 2-3 m)."""
	m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	nt.nodes.clear()
	L = nt.links.new
	out = _n(nt, "ShaderNodeOutputMaterial", (1400, 0))
	bsdf = _n(nt, "ShaderNodeBsdfPrincipled", (1100, 0))
	L(bsdf.outputs[0], out.inputs[0])
	tc = _n(nt, "ShaderNodeTexCoord", (-1400, 0))
	sep = _n(nt, "ShaderNodeSeparateXYZ", (-1200, -300))
	L(tc.outputs["Object"], sep.inputs[0])
	mapc = _n(nt, "ShaderNodeMapping", (-1200, 0))
	mapc.inputs["Scale"].default_value = (1 / scale,) * 3
	L(tc.outputs["Object"], mapc.inputs[0])
	P = mapc.outputs[0]
	# 1. lits : bruit 1D sur Z (vague en bandes déformée)
	wave = _n(nt, "ShaderNodeTexWave", (-900, 300), wave_type="BANDS", bands_direction="Z",
		in_Scale=0.8, in_Distortion=2.0, in_Detail=3.0, in_Detail_Scale=1.0)
	L(P, wave.inputs["Vector"])
	beds = _ramp(nt, (-650, 300), [(0.0, (0.60, 0.53, 0.43)), (0.35, (0.69, 0.62, 0.51)), (0.6, (0.74, 0.68, 0.57)),
		(0.85, (0.64, 0.56, 0.45)), (1.0, (0.70, 0.63, 0.52))])
	L(wave.outputs["Fac"], beds.inputs[0])
	# 2. variation de surface (taches claires/sombres)
	big = _n(nt, "ShaderNodeTexNoise", (-900, 0), in_Scale=1.2, in_Detail=6.0, in_Roughness=0.6)
	L(P, big.inputs["Vector"])
	mix1 = _n(nt, "ShaderNodeMix", (-400, 250), data_type="RGBA", blend_type="OVERLAY", in_Factor=0.3)
	L(beds.outputs[0], mix1.inputs[6])
	L(big.outputs["Color"], mix1.inputs[7])
	# 3. coulures verticales grises (eau) : bruit étiré en Z
	streak_map = _n(nt, "ShaderNodeMapping", (-900, -250))
	streak_map.inputs["Scale"].default_value = (2.2, 2.2, 0.25)
	L(P, streak_map.inputs[0])
	streak = _n(nt, "ShaderNodeTexNoise", (-700, -250), in_Scale=2.0, in_Detail=4.0)
	L(streak_map.outputs[0], streak.inputs["Vector"])
	streak_r = _ramp(nt, (-500, -250), [(0.56, (0, 0, 0)), (0.75, (0.8, 0.8, 0.8))])
	L(streak.outputs["Fac"], streak_r.inputs[0])
	mix2 = _n(nt, "ShaderNodeMix", (-200, 250), data_type="RGBA", blend_type="MIX")
	mix2.inputs[7].default_value = (*lin((0.42, 0.40, 0.37)), 1)
	L(streak_r.outputs[0], mix2.inputs[0])
	L(mix1.outputs[2], mix2.inputs[6])
	# 4. lichens (taches gris-vert et orangées) sur les faces orientées vers le haut
	lich = _n(nt, "ShaderNodeTexVoronoi", (-700, -550), in_Scale=7.0)
	L(P, lich.inputs["Vector"])
	lnoise = _n(nt, "ShaderNodeTexNoise", (-700, -800), in_Scale=3.0, in_Detail=8.0)
	L(P, lnoise.inputs["Vector"])
	lmask = _ramp(nt, (-450, -700), [(0.62, (0, 0, 0)), (0.70, (1, 1, 1))])
	L(lnoise.outputs["Fac"], lmask.inputs[0])
	geo = _n(nt, "ShaderNodeNewGeometry", (-700, -1000))
	nz = _n(nt, "ShaderNodeSeparateXYZ", (-500, -1000))
	L(geo.outputs["Normal"], nz.inputs[0])
	up = _n(nt, "ShaderNodeMath", (-300, -900), operation="MULTIPLY")
	L(lmask.outputs[0], up.inputs[0])
	upr = _ramp(nt, (-450, -1150), [(0.2, (0, 0, 0)), (0.7, (1, 1, 1))])
	L(nz.outputs["Z"], upr.inputs[0])
	L(upr.outputs[0], up.inputs[1])
	lcol = _ramp(nt, (-450, -450), [(0.0, (0.36, 0.38, 0.30)), (0.6, (0.48, 0.50, 0.42)), (0.9, (0.70, 0.48, 0.22))])
	L(lich.outputs["Distance"], lcol.inputs[0])
	mix3 = _n(nt, "ShaderNodeMix", (0, 250), data_type="RGBA", blend_type="MIX")
	L(up.outputs[0], mix3.inputs[0])
	L(mix2.outputs[2], mix3.inputs[6])
	L(lcol.outputs[0], mix3.inputs[7])
	# 5. terre au pied (selon Z objet, en mètres)
	foot = _n(nt, "ShaderNodeMapRange", (-300, -350), in_From_Min=0.0, in_From_Max=0.5 * scale, in_To_Min=1.0, in_To_Max=0.0)
	L(sep.outputs["Z"], foot.inputs[0])
	footn = _n(nt, "ShaderNodeMath", (-100, -350), operation="MULTIPLY")
	footn.inputs[1].default_value = 0.75
	L(foot.outputs[0], footn.inputs[0])
	mix4 = _n(nt, "ShaderNodeMix", (200, 250), data_type="RGBA", blend_type="MIX")
	mix4.inputs[7].default_value = (*lin((0.36, 0.28, 0.20)), 1)
	L(footn.outputs[0], mix4.inputs[0])
	L(mix3.outputs[2], mix4.inputs[6])
	# 6. cavités : occlusion ambiante
	ao = _n(nt, "ShaderNodeAmbientOcclusion", (200, -100), in_Distance=0.35 * scale, samples=16)
	aor = _ramp(nt, (400, -100), [(0.0, (0.45, 0.45, 0.45)), (1.0, (1, 1, 1))])
	L(ao.outputs["AO"], aor.inputs[0])
	mix5 = _n(nt, "ShaderNodeMix", (600, 250), data_type="RGBA", blend_type="MULTIPLY", in_Factor=1.0)
	L(mix4.outputs[2], mix5.inputs[6])
	L(aor.outputs[0], mix5.inputs[7])
	tintn = _n(nt, "ShaderNodeMix", (800, 250), data_type="RGBA", blend_type="MULTIPLY", in_Factor=1.0)
	tintn.inputs[7].default_value = (*tint, 1)
	L(mix5.outputs[2], tintn.inputs[6])
	L(tintn.outputs[2], bsdf.inputs["Base Color"])
	# rugosité : 0.78-0.95, lichens plus mats, coulures un peu plus lisses
	rr = _n(nt, "ShaderNodeMapRange", (600, -350), in_To_Min=0.78, in_To_Max=0.95)
	L(big.outputs["Fac"], rr.inputs[0])
	L(rr.outputs[0], bsdf.inputs["Roughness"])
	# relief fin : grain + petites cassures (Voronoi F1 arêtes)
	grain = _n(nt, "ShaderNodeTexNoise", (200, -600), in_Scale=40.0, in_Detail=10.0, in_Roughness=0.7)
	L(P, grain.inputs["Vector"])
	# piqûres : creux arrondis (Voronoi F1), pas de réseau de lignes
	chips =_n(nt, "ShaderNodeTexVoronoi", (200, -850), feature="F1", in_Scale=14.0)
	L(P, chips.inputs["Vector"])
	chipr = _ramp(nt, (400, -850), [(0.0, (0, 0, 0)), (0.25, (1, 1, 1))])
	L(chips.outputs["Distance"], chipr.inputs[0])
	hsum = _n(nt, "ShaderNodeMath", (600, -700), operation="MULTIPLY_ADD")
	hsum.inputs[1].default_value = 0.6
	L(grain.outputs["Fac"], hsum.inputs[0])
	L(chipr.outputs[0], hsum.inputs[2])
	bump = _n(nt, "ShaderNodeBump", (850, -500), in_Strength=0.45, in_Distance=0.02 * scale)
	L(hsum.outputs[0], bump.inputs["Height"])
	L(bump.outputs[0], bsdf.inputs["Normal"])
	return m
