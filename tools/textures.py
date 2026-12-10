# Génère des textures PBR raccordables (couleur, normale, rugosité, métal) pour les MaterialVariant du jeu.
# Le bruit est filtré dans l'espace de Fourier : il est périodique, donc la texture se répète sans couture.
# Les cartes de couleur sont claires et neutres : Roblox les teinte avec la couleur de chaque pièce.
# Usage : python tools/textures.py  -> assets/textures/<nom>_{color,normal,rough,metal}.png
import os
import numpy as np
from PIL import Image

N = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
rng = np.random.default_rng(7)
fy = np.fft.fftfreq(N)[:, None]
fx = np.fft.fftfreq(N)[None, :]


def noise(lo, hi, sx=1.0, sy=1.0):
	"""Bruit périodique d'écart type 1 entre les fréquences lo et hi (cycles par texture), étirable."""
	f = np.sqrt((fx * N * sx) ** 2 + (fy * N * sy) ** 2)
	band = np.exp(-((np.log2(np.maximum(f, 1e-6)) - np.log2((lo * hi) ** 0.5)) ** 2) / (2 * (np.log2(hi / lo) / 2) ** 2))
	band[0, 0] = 0
	n = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * band))
	return n / n.std()


def normal_from(h, strength):
	dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
	dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
	n = np.dstack([-dx, dy, np.ones_like(h)])  # convention OpenGL (Y vers le haut), celle de Roblox
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	return n * 0.5 + 0.5


def save(name, color, h, strength, rough, metal):
	os.makedirs(OUT, exist_ok=True)
	c = np.clip(color, 0, 1)
	if c.ndim == 2:
		c = np.dstack([c, c, c])
	img = lambda a, mode="RGB": Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), mode)
	img(c).save(os.path.join(OUT, name + "_color.png"))
	img(normal_from(h, strength)).save(os.path.join(OUT, name + "_normal.png"))
	img(np.clip(rough, 0, 1), "L").save(os.path.join(OUT, name + "_rough.png"))
	img(np.clip(metal, 0, 1), "L").save(os.path.join(OUT, name + "_metal.png"))
	print("ok", name)


# asphalte : gravillons clairs et sombres serrés dans un liant sombre, taches d'usure
grain = noise(250, 500)
stones = np.clip((noise(120, 260) - 0.9) * 1.6, 0, 1)  # gravillons en relief
dark = np.clip((noise(120, 260) - 1.0) * 1.6, 0, 1)
pits = np.clip((-noise(200, 450) - 1.6) * 2, 0, 1)  # petits trous du liant
wear = noise(2, 8)
col = 0.62 + grain * 0.05 + stones * 0.30 - dark * 0.22 - pits * 0.3 + wear * 0.03
h = stones * 1.0 + dark * 0.6 + grain * 0.15 - pits * 0.8
save("asphalte", col, h, 4.0, 0.9 - stones * 0.15 + wear * 0.03, np.zeros((N, N)))

# béton : grain fin, coulures et taches douces, quelques bulles
grain = noise(200, 500)
stain = noise(3, 14)
drip = noise(2, 30, sx=0.4, sy=6.0)  # traînées verticales
pores = np.clip((-noise(150, 350) - 2.0) * 2, 0, 1)
col = 0.84 + grain * 0.025 + stain * 0.04 + drip * 0.02 - pores * 0.3
h = grain * 0.3 - pores * 1.0 + stain * 0.1
save("beton", col, h, 3.0, 0.82 + grain * 0.03 - stain * 0.03, np.zeros((N, N)))

# métal brossé : stries fines dans un seul sens
brush = noise(60, 500, sx=0.03, sy=1.0)
smudge = noise(2, 10)
col = 0.82 + brush * 0.04 + smudge * 0.012
save("metal", col, brush * 0.3, 2.0, 0.34 + brush * 0.03 + smudge * 0.03, np.full((N, N), 1.0))

# peinture de carrosserie : vernis brillant, léger « peau d'orange » et paillettes métalliques
peel = noise(25, 60)
flake = np.clip((noise(300, 500) - 1.5) * 2, 0, 1)
col = 0.95 + flake * 0.05
save("peinture", col, peel * 0.1, 1.0, 0.12 + flake * 0.08, 0.25 + flake * 0.35)
