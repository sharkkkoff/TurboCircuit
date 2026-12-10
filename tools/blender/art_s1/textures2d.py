# Textures dessinées par calcul (numpy) : atlas d'aiguilles de pin et de brins d'herbe (avec alpha),
# écorce de pin raccordable. Sortie : images Blender + PNG dans assets/art/textures.
import bpy, os
import numpy as np
import common as C

rng = np.random.default_rng(5)


def _save(name, rgba, non_color=False):
	h, w, _ = rgba.shape
	img = bpy.data.images.get(name)
	if img:
		bpy.data.images.remove(img)
	img = bpy.data.images.new(name, w, h, alpha=True)
	if non_color:
		img.colorspace_settings.name = "Non-Color"
	img.pixels.foreach_set(np.ascontiguousarray(rgba[::-1]).astype(np.float32).ravel())  # Blender : origine en bas
	img.filepath_raw = os.path.join(C.TEX, name + ".png")
	img.file_format = "PNG"
	img.save()
	return img


def _periodic_noise(n, lo, hi, sx=1.0, sy=1.0):
	fy = np.fft.fftfreq(n)[:, None] * n * sy
	fx = np.fft.fftfreq(n)[None, :] * n * sx
	f = np.sqrt(fx ** 2 + fy ** 2)
	band = ((f >= lo) & (f <= hi)).astype(float)
	band[0, 0] = 0
	z = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * band))
	return z / (z.std() + 1e-9)


def _normal(h, k):
	dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
	dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
	nrm = np.dstack([-dx, dy, np.ones_like(h)])
	nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
	return nrm * 0.5 + 0.5


def _stroke(img, alpha, p0, p1, p2, width, color, steps=40):
	"""Trait courbe (Bézier quadratique) d'épaisseur décroissante, couleur avec dégradé vers la pointe."""
	H, W = alpha.shape
	ln = np.hypot(p1[0] - p0[0], p1[1] - p0[1]) + np.hypot(p2[0] - p1[0], p2[1] - p1[1])
	steps = max(steps, int(ln / 0.7))
	for i in range(steps + 1):
		t = i / steps
		x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
		y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
		r = max(0.6, width * (1 - 0.7 * t))
		x0, x1 = int(max(0, x - r - 1)), int(min(W, x + r + 2))
		y0, y1 = int(max(0, y - r - 1)), int(min(H, y + r + 2))
		if x0 >= x1 or y0 >= y1:
			continue
		yy, xx = np.mgrid[y0:y1, x0:x1]
		a = np.clip(r + 0.5 - np.sqrt((xx - x) ** 2 + (yy - y) ** 2), 0, 1)
		c = np.array(color) * (0.75 + 0.35 * t)
		sel = a > alpha[y0:y1, x0:x1]
		img[y0:y1, x0:x1][sel] = c
		alpha[y0:y1, x0:x1] = np.maximum(alpha[y0:y1, x0:x1], a)


def needle_atlas(size=1024):
	"""2×2 touffes d'aiguilles de pin parasol (vert grisé), vues de dessus/biais. Alpha découpé."""
	img = np.zeros((size, size, 3))
	alpha = np.zeros((size, size))
	half = size // 2
	greens = [(0.20, 0.30, 0.12), (0.26, 0.36, 0.15), (0.17, 0.26, 0.11), (0.30, 0.38, 0.18)]
	for ty in range(2):
		for tx in range(2):
			cx, cy = tx * half + half / 2, ty * half + half * 0.86
			# rameau central
			for n in range(420):
				ang = rng.uniform(-2.6, -0.55)  # éventail vers le haut
				ln = rng.uniform(0.35, 0.72) * half
				bend = rng.uniform(-0.25, 0.25)
				sx, sy = cx + rng.normal(0, half * 0.05), cy + rng.normal(0, half * 0.04)
				ex, ey = sx + np.cos(ang) * ln, sy + np.sin(ang) * ln
				mx, my = (sx + ex) / 2 + np.cos(ang + 1.57) * ln * bend, (sy + ey) / 2 + np.sin(ang + 1.57) * ln * bend
				g = np.array(greens[rng.integers(0, 4)]) * rng.uniform(0.8, 1.15)
				_stroke(img, alpha, (sx, sy), (mx, my), (ex, ey), rng.uniform(1.2, 2.2), g)
			# rameau brun
			_stroke(img, alpha, (cx, cy + half * 0.18), (cx, cy + half * 0.05), (cx, cy - half * 0.05), 3.5, (0.22, 0.15, 0.09))
	rgba = np.dstack([np.clip(img, 0, 1), alpha])
	return _save("Aiguilles_color", rgba)


def grass_atlas(size=1024):
	"""Brins d'herbe sèche méditerranéenne (paille, vert olive), 1 rangée de 2 touffes."""
	img = np.zeros((size, size, 3))
	alpha = np.zeros((size, size))
	cols = [(0.62, 0.55, 0.33), (0.52, 0.48, 0.28), (0.42, 0.44, 0.24), (0.70, 0.62, 0.40), (0.35, 0.38, 0.20)]
	for tx in range(2):
		cx = tx * size / 2 + size / 4
		for n in range(170):
			sx = cx + rng.normal(0, size * 0.035)
			sy = size - 2
			h = rng.uniform(0.35, 0.95) * size
			lean = rng.normal(0, 0.28) * h
			ex, ey = sx + lean, sy - h
			mx, my = sx + lean * 0.25, sy - h * 0.6
			c = np.array(cols[rng.integers(0, len(cols))]) * rng.uniform(0.85, 1.1)
			_stroke(img, alpha, (sx, sy), (mx, my), (ex, ey), rng.uniform(1.6, 3.0), c, steps=60)
	rgba = np.dstack([np.clip(img, 0, 1), alpha])
	return _save("Herbe_color", rgba)


def bark(size=1024):
	"""Écorce de pin parasol raccordable : plaques brun-rouge séparées par des sillons sombres verticaux."""
	plates = _periodic_noise(size, 3, 10, sx=0.3, sy=1.0)
	fine = _periodic_noise(size, 30, 120)
	ridge = 1 - np.abs(_periodic_noise(size, 5, 14, sx=0.25, sy=1.0))
	h = 0.45 * plates + 0.10 * fine - 3.0 * np.clip(ridge - 0.8, 0, 1) * 4
	hn = (h - h.min()) / (h.max() - h.min())
	base = np.array([0.46, 0.30, 0.20])
	dark = np.array([0.13, 0.09, 0.07])
	light = np.array([0.62, 0.45, 0.33])
	col = dark[None, None] * (1 - hn[..., None]) + base[None, None] * hn[..., None]
	col = col + (light - base)[None, None] * np.clip(plates[..., None] * 0.3, 0, 1) * hn[..., None]
	_save("Ecorce_color", np.dstack([np.clip(col, 0, 1), np.ones_like(hn)]))
	_save("Ecorce_normal", np.dstack([_normal(hn, 6.0), np.ones_like(hn)]), non_color=True)
	rough = 0.82 + 0.15 * (1 - hn)
	return _save("Ecorce_rough", np.dstack([rough, rough, rough, np.ones_like(hn)]), non_color=True)
