# Turbo Circuit — version Roblox

Portage du jeu Godot (sauvegardé dans `godot/turbo-circuit-sauvegarde-2026-12-03`).
Style graphique : herbe vive, chemins de sable, falaises en paliers avec sommet herbeux, arbres ronds,
clôtures en bois, montgolfières rayées.

## Contenu
- `TurboCircuit.rbxlx` : place complète, à ouvrir directement dans Roblox Studio puis à lancer avec **Play**.
- `import/` : les 3 dossiers de scripts, à insérer dans un jeu existant (par ex. le jeu partagé « race »).
- `src/` : les sources Luau (compatibles Rojo via `default.project.json`).
- `tools/export_config.py` : réexporte les circuits et les voitures depuis `game.gd` (version Godot).
- `tools/build_place.py` : régénère `TurboCircuit.rbxlx` et les fichiers de `import/`.

## Ajouter le jeu dans « race » (Team Create)
1. Ouvrir « race » dans Studio (la vérification de l'âge Roblox est obligatoire pour collaborer).
2. Dans l'Explorateur, clic droit sur chaque service > **Insérer depuis un fichier…** :
   - `ReplicatedStorage` ← `import/ReplicatedStorage__TurboCircuit.rbxmx`
   - `ServerScriptService` ← `import/ServerScriptService__TurboCircuit.rbxmx`
   - `StarterPlayer > StarterPlayerScripts` ← `import/StarterPlayerScripts__RaceClient.rbxmx`
3. (Conseillé) `Players` > propriété `CharacterAutoLoads` = décoché ; `Lighting` > `Technology` = ShadowMap.
4. **Play** : les circuits se construisent automatiquement (4 à 25 s chacun) au premier passage.
   Pour les garder dans la place : barre de commande
   `require(game.ServerScriptService.TurboCircuit.MapBuilder).buildAll()` puis enregistrer.

Attention : le jeu désactive l'apparition des avatars et prend le contrôle de la caméra pour tous les joueurs.

## Commandes
Z/W accélérer · S freiner/reculer · Q/A et D tourner · Espace déraper (mini-turbo) · Maj nitro · E bonus · R se replacer.
Manette : RT/LT, stick gauche, A dérapage, X nitro, Y bonus. Mobile : boutons à l'écran (accélération auto).

## Déjà porté
Circuits Azur, Vallée Sinueuse, Désert Rouge (canyon, grande grotte, raccourcis grotte/vignes/corniche)
et **Port Néon** (ville la nuit : immeubles éclairés, enseignes, barrières néon, lampadaires),
physique arcade (dérapage, mini-turbo 3 niveaux, nitro, aspiration, sauts sur les bosses), bots avec l'IA Godot,
6 voitures (designs originaux), boîtes à bonus avec roulette, 6 bonus (nitro, turbo, bouclier, huile, missile, mine),
multijoueur (salle d'attente, choix de voiture, classement, résultats, rotation des circuits).
- **Sons** (`Config.SOUNDS`) : moteur, dérapage, turbo, bonus, chocs, compte à rebours, missile, explosion, arrivée
  (sons gratuits de la Boutique des créateurs et sons fournis avec Roblox).
- **Crevasse** avec tremplin sur chaque circuit de prairie, **gouffre** dans Désert Rouge (trop lent = chute, replacé après).
- **Gros rochers** : 2 par rangée avec une voie libre ; turbo, nitro ou bouclier pour les pulvériser (reviennent après 15 s).
  En se brisant, ils projettent 4 gros débris sur la route (obstacles pendant 15 s) et des éclats avec la physique Roblox.
- **Désert Rouge façon désert stylisé** (`DesertDecor.lua`) : falaises en strates de grès, sable clair, lumière chaude,
  saguaros, cactus tonneaux, figuiers de Barbarie, arbres du désert, arbres morts, buissons secs, rochers de 2 à 34 studs,
  cheminées de fée ; grotte façon mine (voûte rocheuse naturelle, cadres en bois, ampoules, lanternes, rails, chariots) ;
  arche de départ far west (rondins, roues de chariot, enseigne en planches, crâne). Pas de montgolfières sur ce circuit.
- **Progression** (`ServerScriptService/TurboCircuit/Progression.lua`, DataStore `TurboCircuit_Profils_v1`) : XP et niveaux,
  pièces gagnées en course (monnaie du jeu uniquement), voitures à acheter, caisses, 12 peintures,
  passe de course gratuit (une récompense par niveau jusqu'au niveau 20). Réglages dans `Config.lua`.
  Dans Studio, la sauvegarde ne marche que dans le jeu publié avec *Paramètres du jeu > Sécurité >
  Activer l'accès de Studio aux services API* ; sinon tout marche en mémoire (« progression non sauvegardée »).
- Les touches sont suivies par événements (plus de touche « collée » qui faisait partir la voiture toute seule).

- Diagnostic : si la voiture dépasse 30 km/h dans les 30 premières secondes, la Sortie affiche
  « [TurboCircuit] diagnostic départ … source=… » (touches, manette, tactile ou pilote automatique).
  La voiture qui roule seule s'est reproduite une fois sur Port Néon (elle suivait les virages) : à surveiller.

## Kit 3D du désert (Blender)
- `tools/blender/desert_kit.py` génère 22 modèles originaux (falaises en strates, buttes, saguaros, cactus, arbres,
  rochers, cheminées de fée) : `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python tools/blender/desert_kit.py`
  → `assets/desert_kit.fbx` + aperçus `assets/apercu_kit*.png`.
- Importé dans Studio (Importer 3D, maillages mis en ligne sur le compte) puis enregistré dans `assets/DesertKit.rbxmx`.
  `build_place.py` le met dans `ServerStorage.DesertKit` et en copie dans `import/ServerStorage__DesertKit.rbxmx`.
- S'il est présent, Désert Rouge utilise ses falaises le long de la gorge, des montagnes en strates au-dessus des grottes,
  et ses cactus, arbres et rochers (recolorés d'après le nom des pièces, `Config.KIT_COLORS`). Sans kit : décor en blocs.
- Pour le jeu publié : insérer aussi `import/ServerStorage__DesertKit.rbxmx` dans `ServerStorage`.

## Refonte graphique (en cours)
- Direction : semi-réaliste et cinématographique (asphalte, béton, acier, lumière de fin d'après-midi) ; Port Néon de nuit ;
  végétation des kits Blender conservée ; marques et voitures 100 % fictives.
- Fait : route en asphalte sur les circuits de prairie, lignes blanches, vibreurs rouges/blancs, glissières en acier,
  zone de départ premium (`CircuitDecor.lua` : portique treillis + écran LED + feux, cases de grille, muret des stands
  avec banderoles, tribune couverte, bâtiment des stands), éclairage « fin d'après-midi » + profondeur de champ,
  Technology Future dans la place générée, kit prairie Blender (`tools/blender/prairie_kit.py`, données dans
  `assets/PrairieKit.json`), montgolfières supprimées. Surface de la route recalée (−6,2 u) pour coller aux voitures.
- Mise à jour d'une place sans « Insérer depuis un fichier » : `python tools/studio_installer.py <dossier>` puis coller
  les fichiers générés dans la barre de commande de Studio.
- Voitures : `tools/blender/car_kit.py` (6 carrosseries + roue, pièces nommées par matériau), importé dans
  `ReplicatedStorage.CarKit` (données : `assets/CarKit.json`) ; `CarModel.lua` l'utilise s'il existe, sinon voitures en blocs.
- Port Néon : kit d'immeubles Blender (`tools/blender/city_kit.py`, `ServerStorage.CityKit`, données `assets/CityKit.json`),
  fenêtres et arêtes néon recolorées par immeuble, enseignes lumineuses, nuit bleu marine, LightingStyle Realistic.
- HUD, salle d'attente (garage 3D) et résultats modernisés ; Vallée Sinueuse en route de montagne au coucher du soleil.
- À faire, Vallée Sinueuse et Port Néon au même niveau, presets météo/nuit.

## Pas encore porté
Tout le contenu de la version Godot est porté. Rotation : Azur, Désert Rouge, Vallée Sinueuse, Port Néon.
