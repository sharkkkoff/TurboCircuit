-- Réglages du jeu côté Roblox (les circuits et les voitures viennent de TrackData, exporté depuis Godot).
local TrackData = require(script.Parent.TrackData)

local Config = {}

-- 1 unité de simulation = 10 cm ; 1 stud Roblox ≈ 28 cm
Config.STUD = 0.2 -- 1 u = 10 cm ; 0,2 stud/u : route d'environ 70 studs, voitures à la bonne taille (avant : 0,357)
Config.WALL = 75
Config.SPACING = 10
Config.GRAV = 200
Config.GEARS = { 0.2, 0.36, 0.52, 0.68, 0.84, 1.0 }
Config.KMH = 0.4 -- vitesse (u/s) -> km/h affichés, comme dans la version Godot

Config.TRACKS = TrackData.TRACKS
Config.CARS = TrackData.CARS

-- Style "prairie" (herbe vive…), "canyon" (gorge de grès) ou "city" (Port Néon : ville la nuit, néons)
Config.TRACK_STYLE = { "prairie", "prairie", "canyon", "city" }
-- Ambiance lumineuse de chaque circuit (MapBuilder.applyLighting) : la Vallée au coucher du soleil
Config.TRACK_LIGHT = { "prairie", "coucher", "canyon", "city" }
-- Circuits joués à tour de rôle
Config.ROTATION = { 1, 3, 2, 4 }
-- Chaque circuit est construit à son propre endroit du monde (en studs) : tous peuvent coexister dans la place
Config.TRACK_ORIGIN = {
	Vector3.new(0, 0, 0),
	Vector3.new(6500, 0, 0),
	Vector3.new(0, 0, 6500),
	Vector3.new(6500, 0, 6500),
}

Config.LAPS = 3
Config.MAX_RACERS = 6 -- complété par des bots
Config.LOBBY_TIME = 12 -- secondes avant la course suivante
Config.COUNTDOWN = 3
Config.FINISH_WAIT = 25 -- après le premier joueur arrivé
Config.FINISH_WAIT_ANY = 90 -- après la première voiture arrivée (bot compris)
Config.RESULTS_TIME = 9

Config.BOT_NAMES = { "Vipère", "Orage", "Comète", "Zéphyr", "Rafale", "Brindille", "Silex" }
Config.BOT_COLORS = { "18b858", "9a3fd6", "f07a1a", "20c7c7", "ff4fa3", "8a6a3a", "151515" }
Config.BOT_SKILL = 0.97 -- 0.86 facile … 1.12 légende

Config.ITEMS = {
	nitro = "Nitro plein",
	boost = "Turbo",
	shield = "Bouclier",
	oil = "Huile",
	missile = "Missile",
	mine = "Mine",
}
Config.ITEM_LIST = { "nitro", "boost", "shield", "oil", "missile", "mine" }
-- Bonus plus forts quand on est loin derrière (comme la roulette de la version Godot)
Config.ITEM_WEIGHTS_FRONT = { nitro = 3, boost = 2, shield = 3, oil = 4, missile = 1, mine = 3 }
Config.ITEM_WEIGHTS_BACK = { nitro = 3, boost = 4, shield = 1, oil = 1, missile = 4, mine = 1 }

-- Sons gratuits de la Boutique des créateurs (Roblox Resources / Roblox et créateurs vérifiés) ou fournis avec
-- Roblox (rbxasset://) ; vide = pas de son
Config.SOUNDS = {
	engine = "rbxassetid://80317022777602", -- Car-Engine-Loop (Roblox Resources), la hauteur suit le régime
	drift = "rbxassetid://109487442763183", -- crissement de pneus en boucle
	boost = "rbxassetid://12222095", -- Rocket whoosh (Roblox)
	item = "rbxassetid://127645268874265", -- CoinTransfer (Roblox) : boîte à bonus
	hit = "rbxassetid://138307089384990", -- choc
	countdown = "rbxassetid://117751546358455", -- bip du compte à rebours
	launch = "rbxassetid://12222065", -- départ d'un missile (Roblox)
	explode = "rbxasset://sounds/impact_explosion_03.mp3",
	land = "rbxasset://sounds/action_jump_land.mp3",
	finish = "rbxassetid://12222253", -- victory (Roblox)
}

-- Couleurs du style graphique (images de référence : herbe vive, sable clair, grès orangé)
Config.PALETTE = {
	grass = Color3.fromRGB(104, 178, 64),
	grassDark = Color3.fromRGB(78, 150, 50),
	sand = Color3.fromRGB(230, 184, 136),
	ground = Color3.fromRGB(176, 138, 92),
	-- désert stylisé : grès pâle en strates, sable clair rosé
	sandstone = Color3.fromRGB(208, 150, 106),
	rock = Color3.fromRGB(184, 124, 92),
	limestone = Color3.fromRGB(236, 198, 156),
	cactus = { Color3.fromRGB(62, 138, 74), Color3.fromRGB(74, 152, 82), Color3.fromRGB(52, 124, 70), Color3.fromRGB(88, 160, 90) },
	desertLeaves = { Color3.fromRGB(128, 156, 70), Color3.fromRGB(150, 168, 82), Color3.fromRGB(110, 140, 64) },
	dryBush = { Color3.fromRGB(168, 150, 92), Color3.fromRGB(140, 132, 80), Color3.fromRGB(122, 128, 72) },
	boulder = { Color3.fromRGB(212, 162, 120), Color3.fromRGB(196, 146, 108), Color3.fromRGB(226, 186, 146), Color3.fromRGB(176, 128, 96) },
	leaves = { Color3.fromRGB(92, 168, 58), Color3.fromRGB(120, 186, 66), Color3.fromRGB(70, 140, 48), Color3.fromRGB(150, 196, 74) },
	trunk = Color3.fromRGB(120, 82, 52),
	-- Port Néon
	asphalt = Color3.fromRGB(62, 64, 68),
	pavement = Color3.fromRGB(96, 98, 116),
	concrete = Color3.fromRGB(128, 130, 148),
	neon = { Color3.fromRGB(0, 230, 255), Color3.fromRGB(255, 40, 200), Color3.fromRGB(255, 214, 40), Color3.fromRGB(120, 255, 90), Color3.fromRGB(150, 90, 255) },
	tower = { Color3.fromRGB(44, 47, 58), Color3.fromRGB(52, 54, 64), Color3.fromRGB(36, 40, 50), Color3.fromRGB(60, 60, 70), Color3.fromRGB(30, 33, 42) }, -- façades sombres : les néons ressortent
	wood = Color3.fromRGB(150, 108, 70),
}

-- ------------------------------------------------------------------ progression (sauvegardée, DataStoreService)
-- Monnaie du jeu uniquement (pièces gagnées en course) : aucun achat en argent réel.
Config.DATASTORE = "TurboCircuit_Profils_v1"
-- prix des voitures en pièces (0 = gratuite dès le début), même ordre que Config.CARS
Config.CAR_PRICE = { 0, 0, 0, 1200, 800, 2000 }
Config.RACE_COINS = { 120, 95, 80, 65, 55, 45, 40, 35 } -- selon la place
Config.RACE_XP_BASE = 100
Config.RACE_XP_PER_BEATEN = 30 -- par adversaire battu
Config.FINISH_XP = 50 -- bonus si on franchit la ligne
Config.CRATE_PRICE = 250

function Config.xpForLevel(level) -- XP nécessaire pour passer du niveau `level` au suivant
	return 300 + 100 * (level - 1)
end

-- peintures (couleurs originales) ; la première = couleur d'origine de la voiture
Config.PAINTS = {
	{ id = "origine", name = "Couleur d'origine" },
	{ id = "braise", name = "Rouge braise", color = "e2401c" },
	{ id = "lagon", name = "Bleu lagon", color = "13a8c9" },
	{ id = "menthe", name = "Menthe", color = "5fe0a6" },
	{ id = "prune", name = "Prune", color = "7a2c8f" },
	{ id = "soleil", name = "Jaune soleil", color = "ffcf1f" },
	{ id = "nuit", name = "Bleu nuit", color = "1b2550" },
	{ id = "corail", name = "Corail", color = "ff7a6b" },
	{ id = "graphite", name = "Graphite", color = "3b3f46" },
	{ id = "nacre", name = "Nacre", color = "f3efe6" },
	{ id = "lime", name = "Citron vert", color = "a6e22e" },
	{ id = "rose", name = "Rose bonbon", color = "ff5fb0" },
}

-- contenu d'une caisse (poids)
Config.CRATE_LOOT = {
	{ kind = "coins", min = 100, max = 300, w = 50 },
	{ kind = "coins", min = 400, max = 700, w = 12 },
	{ kind = "xp", amount = 250, w = 18 },
	{ kind = "paint", w = 20 }, -- une peinture pas encore possédée (sinon des pièces)
}

-- Passe de course (gratuit) : récompense reçue en atteignant chaque niveau
Config.PASS = {
	[2] = { kind = "coins", amount = 150 },
	[3] = { kind = "crate" },
	[4] = { kind = "paint", id = "braise" },
	[5] = { kind = "coins", amount = 300 },
	[6] = { kind = "car", car = 5 },
	[7] = { kind = "crate" },
	[8] = { kind = "paint", id = "lagon" },
	[9] = { kind = "coins", amount = 400 },
	[10] = { kind = "crate", count = 2 },
	[11] = { kind = "paint", id = "nuit" },
	[12] = { kind = "coins", amount = 500 },
	[13] = { kind = "car", car = 4 },
	[14] = { kind = "crate" },
	[15] = { kind = "paint", id = "nacre" },
	[16] = { kind = "coins", amount = 600 },
	[17] = { kind = "crate", count = 2 },
	[18] = { kind = "paint", id = "prune" },
	[19] = { kind = "coins", amount = 800 },
	[20] = { kind = "car", car = 6 },
}
Config.PASS_MAX = 20

function Config.paintById(id)
	for _, p in ipairs(Config.PAINTS) do
		if p.id == id then
			return p
		end
	end
	return nil
end

function Config.rewardText(rw)
	if not rw then
		return ""
	elseif rw.kind == "coins" then
		return ("%d pièces"):format(rw.amount)
	elseif rw.kind == "xp" then
		return ("%d XP"):format(rw.amount)
	elseif rw.kind == "crate" then
		return if (rw.count or 1) > 1 then ("%d caisses"):format(rw.count) else "1 caisse"
	elseif rw.kind == "paint" then
		local p = Config.paintById(rw.id)
		return "Peinture " .. (if p then p.name else "?")
	elseif rw.kind == "car" then
		return "Voiture " .. Config.CARS[rw.car].name
	end
	return ""
end

-- Kit 3D du désert (tools/blender/desert_kit.py, importé dans ServerStorage.DesertKit) : couleur des MeshParts
-- d'après le début de leur nom. Mêmes valeurs que COLORS dans le script Blender (sRVB).
Config.KIT_COLORS = {
	strate1 = Color3.new(0.93, 0.78, 0.62), strate2 = Color3.new(0.85, 0.62, 0.45),
	strate3 = Color3.new(0.95, 0.84, 0.70), strate4 = Color3.new(0.78, 0.52, 0.38),
	cactus = Color3.new(0.30, 0.62, 0.36), fleur = Color3.new(1.0, 0.55, 0.65),
	tronc = Color3.new(0.48, 0.36, 0.26), feuille = Color3.new(0.55, 0.66, 0.30),
	boismort = Color3.new(0.62, 0.54, 0.46), buisson = Color3.new(0.64, 0.60, 0.38),
	rocher1 = Color3.new(0.86, 0.66, 0.50), rocher2 = Color3.new(0.76, 0.55, 0.41),
	-- kit prairie (tools/blender/prairie_kit.py)
	herbe = Color3.new(0.47, 0.74, 0.30), feuille1 = Color3.new(0.27, 0.55, 0.22),
	feuille2 = Color3.new(0.38, 0.66, 0.26), feuille3 = Color3.new(0.52, 0.77, 0.32),
	troncfonce = Color3.new(0.36, 0.25, 0.17), sapin = Color3.new(0.18, 0.44, 0.27),
	roche1 = Color3.new(0.86, 0.66, 0.46), roche2 = Color3.new(0.74, 0.54, 0.38),
	-- kit ville (tools/blender/city_kit.py) ; « neon » et « beton » sont recolorés par immeuble
	beton = Color3.new(0.2, 0.21, 0.25), fenetre = Color3.fromRGB(214, 150, 80), vitrenoire = Color3.new(0.08, 0.1, 0.14),
	neon = Color3.fromRGB(0, 230, 255), toit = Color3.new(0.12, 0.12, 0.14),
}

-- matériau des pièces de kit dont le nom commence par ces clés (sinon SmoothPlastic)
Config.KIT_MATERIAL = { fenetre = "Neon", neon = "Neon", vitrenoire = "Glass" }

function Config.color(hex)
	return Color3.fromHex(hex)
end

-- Statistiques d'une voiture (même formule que make_stats sans les pièces : à compléter plus tard)
function Config.carStats(carIndex)
	local c = Config.CARS[carIndex]
	return {
		max = c.max,
		accel = c.accel,
		handling = c.handling,
		grip = 1,
		offroad = 1,
		mass = 1,
		drift = 1,
		boost = 1,
		regen = 1,
		n_pow = 0,
		n_drain = 1,
	}
end

return Config
