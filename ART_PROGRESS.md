# ART_PROGRESS — Environment art, section 1

À lire au début de chaque session : reprendre à « Prochaine action ».
Règle : une étape n'est « validée » qu'avec une capture dans `captures/art_section1/`.

## Cible
- **Circuit Azur (Track1)**, épingle i = 480 → 720 (monde ≈ x 950…1200, z −20…420, y ≈ 0).
- Direction : circuit de la Riviera en fin d'après-midi. Falaises de calcaire ocre en strates,
  pins parasols, cyprès, arbustes méditerranéens, herbe sèche, rails Armco, murs de pneus, vibreurs.
- Référence « avant » : `captures/art_section1/avant_vue_piste.jpg`, `avant_vue_haute.jpg`.

## Diagnostic du système actuel (fait le 2026-12-10)
- `MapBuilder.build(1)` détruit puis reconstruit `Workspace.TurboMaps.Track1` et réécrit le terrain :
  - `writeTerrain` : 208 blocs de 128×128 studs écrits par `WriteVoxels` (« terrain : 208 blocs écrits »).
    Relief en paliers (`terrace`), matériaux par distance à la piste (Asphalt / Grass / Ground / strates Sand+Sandstone).
    **À garder** : c'est le sol roulable et le relief de gameplay.
  - `CircuitDecor.markings` (lignes, vibreurs en Parts), `guardrails` (poteaux + lisse en Parts, piles de pneus en cylindres).
    Gameplay : non (CanCollide = false). Rendu : plat, sans profil.
  - `CircuitDecor.grandstand` : **les 863 « spectateurs »** = buste Fabric + tête-boule (Parts). Rendu cause n°1 du côté « jouet ».
  - `decorate` (MapBuilder) : arbres/haies/cailloux du `PrairieKit` (Blender, couleurs unies, sans texture).
  - `DesertDecor.prairieCliffs` : 420 max « FalaiseVerte » du kit (cubes à sommet vert), posées à la pente → falaises
    en blocs et parfois **flottantes** (visible en vue haute).
- Gameplay à conserver : terrain sous la piste, `Depart`, `Boosts`, `Crevasses`, murs invisibles (Config.WALL, côté serveur).
- Le décor manuel doit vivre **hors** de `TurboMaps` (sinon effacé au prochain `build`).
  Si `MapBuilder.VERSION` change, le terrain de la section est réécrit : refaire l'étape terrain.

## Sauvegardes
- Studio : version 38 « Sauvegarde avant refonte art section 1 (Azur) » (2026-12-10).
- Fichiers : `backup/2026-12-10_avant_art/` (src, .mcp.json, default.project.json).
- Rien n'est supprimé : les éléments remplacés de la section sont déplacés dans `ServerStorage.ArtBackup_S1`.

## Organisation
- Scripts Blender : `tools/blender/art_s1/*.py` ; exports : `assets/art/` (dossier approuvé pour l'upload).
- Studio : bibliothèque `ServerStorage.ArtLibrary`, section construite `Workspace.TurboArt.Azur_S1`.

## Étapes
| # | Étape | État | Preuve |
|---|-------|------|--------|
| 1 | Analyse + sauvegarde | fait | ce fichier, version 38 |
| 2 | Références / brief visuel | en cours | |
| 3 | Modèles Blender | à faire | |
| 4 | Textures PBR | à faire | |
| 5 | Import Studio (Open Cloud, accord donné le 2026-12-10) | à faire | |
| 6 | SurfaceAppearance / MaterialVariant | à faire | |
| 7 | Construction de la section | à faire | |
| 8 | Éclairage / composition | à faire | |
| 9 | Optimisation + captures finales | à faire | |

## Journal
- 2026-12-10 — Rochers et falaises faits dans Blender (scène `ArtS1`, fichier `assets/art/azur_s1_source.blend`) :
  - `Rocher_A` (2 400 tris), `Rocher_B` (2 400), `Rocher_C` (2 200), `Rocher_D` (900), `Affleurement` (5 000),
    `Falaise_A` 22×11 m (9 000), `Falaise_B` 16×16 m (9 000), `Falaise_C` 12×7 m (6 000).
  - Méthode : HD sculptée par script (`rocks.py` : plans de fracture + lits + diaclases), matériau procédural
    calcaire (`materials.py`), décimation + UV + bake 1024 couleur / normale (OpenGL) / rugosité (`bake.py`).
  - Textures : `assets/art/textures/<Nom>_{color,normal,rough}.png`.
  - Vérifié en rendu Cycles (captures `look` dans la conversation) ; défauts corrigés : surface granuleuse
    (normales recalculées pendant le déplacement), falaise « mur de briques » (diaclases trop régulières).

## Problèmes connus
- Les captures Studio sortent noires si la fenêtre Studio est réduite : la remettre au premier plan.

## Prochaine action
Écrire `tools/blender/art_s1/` (textures roche, rochers, falaise) et vérifier le rendu dans Blender (`look`).
