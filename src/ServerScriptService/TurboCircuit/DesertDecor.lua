-- Décor du canyon (Désert Rouge), style désert stylisé : cactus saguaro, cactus tonneaux, figuiers de Barbarie,
-- arbres du désert, buissons secs, rochers de toutes tailles, cheminées de fée, grotte façon mine (voûte
-- rocheuse naturelle, cadres en bois, ampoules), arche de départ far west. Tous les modèles sont originaux.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TC = ReplicatedStorage:WaitForChild("TurboCircuit")
local Config = require(TC.Config)

local DesertDecor = {}

local P = Config.PALETTE
local S = Config.STUD
local SP = Config.SPACING
local M = Enum.Material
local CYL = Enum.PartType.Cylinder

local H -- fonctions communes fournies par MapBuilder : part, trackCf, sample, lantern, CG

function DesertDecor.init(helpers)
	H = helpers
end

local function pick(list, rng)
	return list[rng:NextInteger(1, #list)]
end

-- forme ovale (bloc + maillage sphère : les boules de Roblox restent rondes)
local function blob(parent, size, cf, color, mat)
	local p = H.part(parent, size, cf, color, mat or M.SmoothPlastic)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- cylindre vertical (l'axe des cylindres Roblox est X)
local function vcyl(parent, height, d, base, color, mat)
	return H.part(parent, Vector3.new(height, d, d), CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), color, mat or M.SmoothPlastic, CYL)
end

local function ball(parent, d, pos, color, mat)
	return H.part(parent, Vector3.new(d, d, d), CFrame.new(pos), color, mat or M.SmoothPlastic, Enum.PartType.Ball)
end

-- ------------------------------------------------------------------ kit 3D (Blender)
-- ServerStorage.DesertKit : un groupe par modèle (Falaise1, Saguaro2…), MeshParts nommées par couleur.
local kitTemplates = nil -- nom -> {model, size}
local kitChecked = false

-- clé de matériau d'une pièce de kit (début de son nom, la plus longue qui correspond)
local function kitKey(name)
	local n = string.lower(name)
	local best = nil
	for key in pairs(Config.KIT_COLORS) do
		if string.sub(n, 1, #key) == key and (not best or #key > #best) then
			best = key
		end
	end
	return best
end

local function loadKit()
	if kitChecked then
		return kitTemplates
	end
	kitChecked = true
	-- kits Blender : désert (canyon) et prairie (Azur, Vallée Sinueuse)
	local children = {}
	for _, n in ipairs({ "DesertKit", "desert_kit", "PrairieKit", "prairie_kit", "CityKit", "city_kit" }) do
		local root = ServerStorage:FindFirstChild(n)
		if root then
			for _, c in ipairs(root:GetChildren()) do
				table.insert(children, c)
			end
		end
	end
	if #children == 0 then
		return nil
	end
	kitTemplates = {}
	for _, child in ipairs(children) do
		local m = child
		if not child:IsA("Model") then
			m = Instance.new("Model")
			for _, c in ipairs(child:GetChildren()) do
				c:Clone().Parent = m
			end
			if child:IsA("BasePart") then
				child:Clone().Parent = m
			end
		else
			m = child:Clone()
		end
		m.Name = child.Name
		local n = 0
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				local key = kitKey(d.Name)
				d.Material = M[Config.KIT_MATERIAL[key or ""] or "SmoothPlastic"]
				if key then
					d.Color = Config.KIT_COLORS[key]
				end
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
				n += 1
			end
		end
		if n > 0 then
			local cf, size = m:GetBoundingBox()
			m.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
			kitTemplates[child.Name] = { model = m, size = size }
		end
	end
	if next(kitTemplates) == nil then
		kitTemplates = nil
	end
	return kitTemplates
end

-- falaises 3D du canyon disponibles (le relief en voxels s'adapte alors)
function DesertDecor.hasKit()
	return loadKit() ~= nil and kitTemplates.Falaise1 ~= nil
end

-- clone un modèle du kit, mis à l'échelle (hauteur ou plus grande dimension = target studs)
local function kitClone(parent, name, cf, target, byMax)
	local t = kitTemplates and kitTemplates[name]
	if not t then
		return nil
	end
	local dim = if byMax then math.max(t.size.X, t.size.Y, t.size.Z) else t.size.Y
	local m = t.model:Clone()
	m:ScaleTo(target / dim)
	m:PivotTo(cf)
	m.Parent = parent
	return m, target / dim
end

-- variante au hasard parmi des noms ; renvoie false si le kit n'en contient aucun
local function kitPlace(parent, names, pos, target, rng, byMax, angle)
	if not kitTemplates then
		return false
	end
	local list = {}
	for _, n in ipairs(names) do
		if kitTemplates[n] then
			table.insert(list, n)
		end
	end
	if #list == 0 then
		return false
	end
	return (kitClone(parent, list[rng:NextInteger(1, #list)], CFrame.new(pos) * CFrame.Angles(0, angle or rng:NextNumber(0, math.pi * 2), 0), target, byMax))
end

-- utilisé aussi par MapBuilder (prairie, ville) ; renvoie le modèle posé, ou false s'il manque (décor en blocs)
function DesertDecor.place(parent, names, pos, target, rng, byMax, angle)
	loadKit()
	return kitPlace(parent, names, pos, target, rng, byMax, angle)
end

local SAGUAROS = { "Saguaro1", "Saguaro2", "Saguaro3", "Saguaro4" }
local ROCKS = { "Rocher1", "Rocher2", "Rocher3", "Dalle1" }

-- ------------------------------------------------------------------ végétation
function DesertDecor.saguaro(parent, pos, h, rng)
	local m = Instance.new("Model")
	m.Name = "Saguaro"
	local col = pick(P.cactus, rng)
	local d = math.max(1.4, h * 0.13)
	vcyl(m, h - d / 2, d, pos, col)
	ball(m, d, pos + Vector3.new(0, h - d / 2, 0), col)
	local arms = rng:NextInteger(0, 3)
	local a0 = rng:NextNumber(0, math.pi * 2)
	for k = 1, arms do
		local a = a0 + k * (math.pi * 2 / 3) + rng:NextNumber(-0.4, 0.4)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local ad = d * rng:NextNumber(0.62, 0.8)
		local y = h * rng:NextNumber(0.32, 0.58)
		local L = d * rng:NextNumber(1.1, 1.7)
		local elbow = pos + Vector3.new(0, y, 0) + dir * L
		local mid = pos + Vector3.new(0, y, 0) + dir * (L / 2)
		H.part(m, Vector3.new(L, ad, ad), CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0), col, M.SmoothPlastic, CYL)
		ball(m, ad, elbow, col)
		local up = h * rng:NextNumber(0.2, 0.36)
		vcyl(m, up, ad, elbow, col)
		ball(m, ad, elbow + Vector3.new(0, up, 0), col)
	end
	if rng:NextNumber() < 0.25 then
		-- fleurs au sommet
		for _ = 1, 3 do
			ball(m, d * 0.3, pos + Vector3.new(rng:NextNumber(-0.3, 0.3) * d, h, rng:NextNumber(-0.3, 0.3) * d), Color3.fromRGB(255, 240, 200))
		end
	end
	m.Parent = parent
	return m
end

function DesertDecor.barrel(parent, pos, s, rng)
	local col = pick(P.cactus, rng)
	blob(parent, Vector3.new(s, s * 0.85, s), CFrame.new(pos + Vector3.new(0, s * 0.35, 0)), col)
	if rng:NextNumber() < 0.5 then
		local fl = pick({ Color3.fromRGB(255, 120, 150), Color3.fromRGB(255, 200, 70), Color3.fromRGB(255, 150, 60) }, rng)
		ball(parent, s * 0.28, pos + Vector3.new(0, s * 0.78, 0), fl)
	end
end

function DesertDecor.prickly(parent, pos, s, rng)
	local col = pick(P.cactus, rng):Lerp(Color3.fromRGB(150, 190, 90), 0.25)
	local pads = rng:NextInteger(3, 6)
	for k = 1, pads do
		local a = rng:NextNumber(0, math.pi * 2)
		local y = s * (0.4 + (k - 1) * 0.45 * rng:NextNumber(0.6, 1))
		local off = Vector3.new(math.cos(a), 0, math.sin(a)) * s * 0.35 * (k - 1) / pads
		blob(parent, Vector3.new(s * 0.9, s * 1.1, s * 0.25), CFrame.new(pos + off + Vector3.new(0, y, 0)) * CFrame.Angles(0, a, rng:NextNumber(-0.5, 0.5)), col)
	end
end

function DesertDecor.dryBush(parent, pos, s, rng)
	local col = pick(P.dryBush, rng)
	for _ = 1, rng:NextInteger(2, 4) do
		local r = s * rng:NextNumber(0.6, 1)
		blob(parent, Vector3.new(r * 2, r * 1.4, r * 2), CFrame.new(pos + Vector3.new(rng:NextNumber(-1, 1) * s, r * 0.5, rng:NextNumber(-1, 1) * s)), col:Lerp(Color3.new(1, 0.95, 0.8), rng:NextNumber(0, 0.15)))
	end
end

-- arbre du désert : tronc tordu, houppier plat et large
function DesertDecor.tree(parent, pos, s, rng)
	local m = Instance.new("Model")
	m.Name = "ArbreDesert"
	local trunk = Color3.fromRGB(122, 92, 66)
	local h1 = 6 * s
	local tilt = rng:NextNumber(-0.25, 0.25)
	local a = rng:NextNumber(0, math.pi * 2)
	local c1 = CFrame.new(pos) * CFrame.Angles(0, a, 0) * CFrame.Angles(tilt, 0, 0)
	H.part(m, Vector3.new(h1, 1.3 * s, 1.3 * s), c1 * CFrame.new(0, h1 / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), trunk, M.Wood, CYL)
	local top = (c1 * CFrame.new(0, h1, 0)).Position
	local leaves = pick(P.desertLeaves, rng)
	for k = 1, rng:NextInteger(2, 3) do
		local ba = a + k * 2.1
		local dir = Vector3.new(math.cos(ba), 0.8, math.sin(ba)).Unit
		local L = 3.5 * s
		local mid = top + dir * (L / 2)
		H.part(m, Vector3.new(L, 0.8 * s, 0.8 * s), CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0), trunk, M.Wood, CYL)
		local tip = top + dir * L
		blob(m, Vector3.new(9 * s, 2.6 * s, 9 * s) * rng:NextNumber(0.8, 1.15), CFrame.new(tip + Vector3.new(0, 0.6 * s, 0)), leaves:Lerp(Color3.new(1, 1, 0.7), rng:NextNumber(0, 0.1)))
	end
	blob(m, Vector3.new(11 * s, 3 * s, 11 * s), CFrame.new(top + Vector3.new(0, 2 * s, 0)), leaves)
	m.Parent = parent
end

function DesertDecor.deadTree(parent, pos, s, rng)
	local col = Color3.fromRGB(150, 130, 112)
	local h = 7 * s
	vcyl(parent, h, 0.9 * s, pos, col, M.Wood)
	for _ = 1, rng:NextInteger(2, 3) do
		local a = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(a), rng:NextNumber(0.5, 1.2), math.sin(a)).Unit
		local L = rng:NextNumber(2, 4) * s
		local base = pos + Vector3.new(0, h * rng:NextNumber(0.5, 0.95), 0)
		local mid = base + dir * (L / 2)
		H.part(parent, Vector3.new(L, 0.5 * s, 0.5 * s), CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0), col, M.Wood, CYL)
	end
end

-- ------------------------------------------------------------------ minéral
function DesertDecor.boulder(parent, pos, s, rng)
	local n = if s > 8 then rng:NextInteger(2, 4) else rng:NextInteger(1, 2)
	for k = 1, n do
		local sc = if k == 1 then s else s * rng:NextNumber(0.35, 0.6)
		local off = if k == 1 then Vector3.zero else Vector3.new(rng:NextNumber(-0.7, 0.7) * s, 0, rng:NextNumber(-0.7, 0.7) * s)
		local size = Vector3.new(sc * rng:NextNumber(1.1, 1.5), sc * rng:NextNumber(0.7, 1), sc * rng:NextNumber(1, 1.4))
		blob(parent, size, CFrame.new(pos + off + Vector3.new(0, size.Y * 0.3, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.3), rng:NextNumber(-0.3, 0.3)), pick(P.boulder, rng))
	end
end

-- cheminée de fée : empilement de galets en strates, chapeau plus sombre
function DesertDecor.hoodoo(parent, pos, s, rng)
	local m = Instance.new("Model")
	m.Name = "Cheminee"
	local y = 0
	local layers = rng:NextInteger(3, 5)
	for k = 1, layers do
		local w = s * (1.25 - k * 0.12) * rng:NextNumber(0.9, 1.1)
		local hh = s * rng:NextNumber(0.7, 1.1)
		local col = if k % 2 == 0 then P.limestone else P.sandstone
		blob(m, Vector3.new(w, hh * 1.25, w * rng:NextNumber(0.85, 1.1)), CFrame.new(pos + Vector3.new(rng:NextNumber(-0.08, 0.08) * s, y + hh * 0.55, 0)), col:Lerp(Color3.new(0.6, 0.45, 0.35), rng:NextNumber(0, 0.15)))
		y += hh * 0.9
	end
	blob(m, Vector3.new(s * 1.3, s * 0.45, s * 1.2), CFrame.new(pos + Vector3.new(0, y + s * 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), P.rock)
	m.Parent = parent
end

-- ------------------------------------------------------------------ répartition
function DesertDecor.decorate(track, g, folder)
	local f = Instance.new("Folder")
	f.Name = "Decor"
	f.Parent = folder
	local rng = Random.new(track.index * 131)
	local wall = Config.WALL
	local cnt = { sag = 0, bar = 0, pri = 0, bush = 0, rock = 0, tree = 0, dead = 0, hoo = 0 }
	local CG = H.CG
	loadKit()
	for iz = 2, g.nz - 3, 2 do
		for ix = 2, g.nx - 3, 2 do
			local k = iz * g.nx + ix + 1
			local de = g.DE[k]
			local gr = g.G[k]
			if de > wall + 22 then
				local x = g.wx0 + ix * CG + rng:NextNumber(-3, 3)
				local z = g.wz0 + iz * CG + rng:NextNumber(-3, 3)
				local h = H.sample(g, g.H, x, z)
				local rel = h - g.RH[k]
				local pos = Vector3.new(x, h - 0.4, z)
				local r = rng:NextNumber()
				if gr < 0.35 then
					local forest = math.noise(x / 320, z / 320, 4.4) > 0.22
					local top = rel > 30
					local pS = if forest then 0.07 else 0.012
					local pT = if top then 0.012 else 0.004
					if r < pS then
						if cnt.sag < 650 then
							local hh = rng:NextNumber(9, 30)
							if not kitPlace(f, SAGUAROS, pos, hh, rng) then
								DesertDecor.saguaro(f, pos, hh, rng)
							end
							cnt.sag += 1
						end
					elseif r < pS + 0.008 then
						if cnt.bar < 350 then
							local ss = rng:NextNumber(2, 4.5)
							if not kitPlace(f, { "Tonneau1", "Tonneau2" }, pos, ss, rng) then
								DesertDecor.barrel(f, pos, ss, rng)
							end
							cnt.bar += 1
						end
					elseif r < pS + 0.016 then
						if cnt.pri < 300 then
							local ss = rng:NextNumber(2, 4)
							if not kitPlace(f, { "Figuier1", "Figuier2" }, pos, ss * 1.6, rng) then
								DesertDecor.prickly(f, pos, ss, rng)
							end
							cnt.pri += 1
						end
					elseif r < pS + 0.04 then
						if cnt.bush < 600 then
							local ss = rng:NextNumber(1.5, 3.5)
							if not kitPlace(f, { "Buisson1", "Buisson2" }, pos, ss * 1.2, rng) then
								DesertDecor.dryBush(f, pos, ss, rng)
							end
							cnt.bush += 1
						end
					elseif r < pS + 0.052 then
						if cnt.rock < 500 then
							local big = rng:NextNumber() < 0.15
							local ss = if big then rng:NextNumber(14, 34) else rng:NextNumber(2, 9)
							if not kitPlace(f, ROCKS, pos, ss * 1.3, rng, true) then
								DesertDecor.boulder(f, pos, ss, rng)
							end
							cnt.rock += 1
						end
					elseif r < pS + 0.052 + pT then
						if cnt.tree < 220 then
							local ss = rng:NextNumber(0.9, 1.7)
							if not kitPlace(f, { "Arbre1", "Arbre2" }, pos, ss * 10, rng) then
								DesertDecor.tree(f, pos, ss, rng)
							end
							cnt.tree += 1
						end
					elseif r < pS + 0.054 + pT then
						if cnt.dead < 80 then
							local ss = rng:NextNumber(0.9, 1.6)
							if not kitPlace(f, { "ArbreMort1" }, pos, ss * 8, rng) then
								DesertDecor.deadTree(f, pos, ss, rng)
							end
							cnt.dead += 1
						end
					elseif r < pS + 0.0555 + pT and not top and de > wall + 150 then
						if cnt.hoo < 60 then
							local ss = rng:NextNumber(6, 14)
							if not kitPlace(f, { "Cheminee1", "Cheminee2" }, pos, ss * 3.4, rng) then
								DesertDecor.hoodoo(f, pos, ss, rng)
							end
							cnt.hoo += 1
						end
					end
				elseif gr < 0.9 and r < 0.025 and cnt.rock < 500 then
					-- éboulis au pied des falaises
					local ss = rng:NextNumber(3, 16)
					if not kitPlace(f, ROCKS, pos, ss * 1.3, rng, true) then
						DesertDecor.boulder(f, pos, ss, rng)
					end
					cnt.rock += 1
				end
			end
		end
		if iz % 30 == 0 then
			task.wait()
		end
	end
	return cnt.sag + cnt.tree
end

-- ------------------------------------------------------------------ falaises 3D le long du canyon
local CLIFFS = { "Falaise1", "Falaise2", "Falaise3", "Falaise4" }

function DesertDecor.kitCliffs(track, g, folder)
	if not loadKit() then
		return 0
	end
	local f = Instance.new("Folder")
	f.Name = "Falaises3D"
	f.Parent = folder
	local rng = Random.new(track.index * 6151)
	local N = track.N
	local lim = track.half + Config.WALL
	local count = 0
	local loops = 0
	local function nearBranchEnds(i)
		for _, b in ipairs(track.branches) do
			if math.abs(i - b.A) < 45 or math.abs(i - b.B) < 45 then
				return true
			end
		end
		return false
	end
	-- un point (unités du circuit) est libre s'il est loin de la piste et des embranchements
	local function clear(x, y, margin)
		local _, nd = track:globalNearest(x, y)
		if nd < lim + margin then
			return false
		end
		local bi, _, bd = track:branchNear(x, y)
		if bi and bd < track:bhalf(bi) + 60 then
			return false
		end
		return true
	end
	for _, side in ipairs({ -1, 1 }) do
		local i = 110
		while i < N - 110 do
			local name = CLIFFS[rng:NextInteger(1, #CLIFFS)]
			local t = kitTemplates[name]
			local placed = false
			if t and not track:inBigCave(i) and not nearBranchEnds(i) then
				local Hs = rng:NextNumber(110, 190) -- hauteur visée (studs)
				local k = Hs / t.size.Y
				local long = math.max(t.size.X, t.size.Z) * k
				local deep = math.min(t.size.X, t.size.Z) * k
				local lat = side * (lim + 12 + deep / 2 / S)
				local x, y = track:pointAt(i, lat)
				local a = track.ang[i]
				local tx, ty = math.cos(a), math.sin(a)
				local half = long / 2 / S * 0.85
				local fx, fy = track:pointAt(i, side * (lim + 12))
				if clear(x, y, 20) and clear(fx + tx * half, fy + ty * half, 4) and clear(fx - tx * half, fy - ty * half, 4) then
					local pos = track:toWorld(x, y, track.hgt[i]) - Vector3.new(0, 5, 0)
					local toTrack = Vector3.new(-math.sin(a), 0, math.cos(a)) * -side
					local cf = CFrame.lookAt(pos, pos + toTrack)
					if t.size.Z > t.size.X then
						cf *= CFrame.Angles(0, math.pi / 2, 0)
					end
					kitClone(f, name, cf * CFrame.Angles(0, if rng:NextNumber() < 0.5 then 0 else math.pi, 0), Hs)
					count += 1
					placed = true
					i += math.max(8, math.floor(long * 0.62 / (SP * S)))
				end
			end
			if not placed then
				i += 6
			end
			loops += 1
			if loops % 30 == 0 then
				task.wait()
			end
		end
	end
	-- buttes isolées dans le désert
	local CG = H.CG
	local buttes = 0
	for _ = 1, 4000 do
		if buttes >= 28 then
			break
		end
		local ix, iz = rng:NextInteger(2, g.nx - 3), rng:NextInteger(2, g.nz - 3)
		local kk = iz * g.nx + ix + 1
		if g.DE[kk] > Config.WALL + 350 and g.G[kk] < 0.3 then
			local x = g.wx0 + ix * CG
			local z = g.wz0 + iz * CG
			local hgt = H.sample(g, g.H, x, z)
			if kitPlace(f, { "Butte1", "Butte2" }, Vector3.new(x, hgt - 3, z), rng:NextNumber(40, 120), rng) then
				buttes += 1
			end
		end
	end
	return count
end

-- ------------------------------------------------------------------ falaises vertes (prairie)
-- posées sur les pentes raides du relief (paliers), face vers le bas de la pente
function DesertDecor.prairieCliffs(track, g, folder)
	if not (loadKit() and kitTemplates.FalaiseVerte1) then
		return 0
	end
	local f = Instance.new("Folder")
	f.Name = "FalaisesVertes"
	f.Parent = folder
	local rng = Random.new(track.index * 811)
	local CG = H.CG
	local names = { "FalaiseVerte1", "FalaiseVerte2", "FalaiseVerte3" }
	local count = 0
	for iz = 3, g.nz - 4, 5 do
		for ix = 3, g.nx - 4, 5 do
			local k = iz * g.nx + ix + 1
			if count < 420 and g.G[k] > 0.6 and g.DE[k] > Config.WALL + 60 and rng:NextNumber() < 0.75 then
				local dx = g.H[k + 1] - g.H[k - 1]
				local dz = g.H[k + g.nx] - g.H[k - g.nx]
				local down = Vector3.new(-dx, 0, -dz)
				if down.Magnitude > 0.01 then
					local x = g.wx0 + ix * CG
					local z = g.wz0 + iz * CG
					local hLow = math.min(g.H[k + 1], g.H[k - 1], g.H[k + g.nx], g.H[k - g.nx])
					local pos = Vector3.new(x, hLow - 2, z) + down.Unit * 6
					kitClone(f, names[rng:NextInteger(1, #names)], CFrame.lookAt(pos, pos + down.Unit), rng:NextNumber(35, 70))
					count += 1
				end
			end
		end
		task.wait()
	end
	return count
end

-- ------------------------------------------------------------------ grotte façon mine
local function mineFrame(parent, cf, halfW, height, withLight)
	local wood = Color3.fromRGB(110, 78, 50)
	for _, s in ipairs({ -1, 1 }) do
		H.part(parent, Vector3.new(2.6, height, 2.6), cf * CFrame.new(s * halfW, height / 2, 0), wood, M.WoodPlanks)
		-- jambe de force en diagonale
		local a = (cf * CFrame.new(s * halfW, height - 9, 0)).Position
		local b = (cf * CFrame.new(s * (halfW - 9), height - 1, 0)).Position
		H.part(parent, Vector3.new(1.4, 1.4, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), wood, M.WoodPlanks)
	end
	H.part(parent, Vector3.new(halfW * 2 + 3, 2.8, 2.8), cf * CFrame.new(0, height, 0), wood, M.WoodPlanks)
	-- guirlande d'ampoules sous la poutre
	local n = math.max(3, math.floor(halfW / 14))
	for k = -n, n do
		local x = k * (halfW - 4) / n
		local bulbPos = (cf * CFrame.new(x, height - 3.2, 0)).Position
		H.part(parent, Vector3.new(0.15, 1.8, 0.15), CFrame.new(bulbPos + Vector3.new(0, 1.1, 0)), Color3.fromRGB(30, 26, 22), M.Metal)
		local bulb = H.part(parent, Vector3.new(0.9, 0.9, 0.9), CFrame.new(bulbPos), Color3.fromRGB(255, 196, 110), M.Neon, Enum.PartType.Ball)
		if withLight and k == 0 then
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 180, 100)
			l.Range = 60
			l.Brightness = 1.6
			l.Shadows = false
			l.Parent = bulb
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		H.lantern(parent, (cf * CFrame.new(s * (halfW - 2.5), height * 0.45, 1.8)).Position)
	end
end

-- voûte naturelle : boules de roche qui se chevauchent (au lieu d'un bloc), stalactites
local function vault(terrain, cf, w, ceil, rng)
	local R = w * 0.3
	for _, k in ipairs({ -1, 0, 1 }) do
		local lift = if k == 0 then 0 else R * 0.55
		local pos = cf * CFrame.new(k * w * 0.32 + rng:NextNumber(-6, 6), ceil + R + lift - (if k == 0 then 0 else 18) + rng:NextNumber(-3, 5), rng:NextNumber(-4, 4))
		local mat = pick({ M.Sandstone, M.Sandstone, M.Sand }, rng) -- (Ground prend une teinte verdâtre en grand)
		terrain:FillBall(pos.Position, R + rng:NextNumber(-5, 5), mat)
	end
	for _ = 1, 2 do
		local pos = cf * CFrame.new(rng:NextNumber(-0.35, 0.35) * w, ceil + rng:NextNumber(-2, 3), rng:NextNumber(-8, 8))
		terrain:FillBall(pos.Position, rng:NextNumber(4, 8), M.Sandstone)
	end
end

-- toit de grotte avec le kit : une montagne en strates (butte) que la route traverse
local function mountainRoof(parent, cf, w, ceil, rng)
	if not kitTemplates then
		return 0
	end
	local name = if rng:NextNumber() < 0.5 then "Butte1" else "Butte2"
	local t = kitTemplates[name]
	if not t then
		return 0
	end
	local k = w * 1.1 / math.min(t.size.X, t.size.Z)
	kitClone(parent, name, cf * CFrame.new(rng:NextNumber(-6, 6), ceil - 2, 0) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), t.size.Y * k)
	return math.min(t.size.X, t.size.Z) * k -- empreinte (studs)
end

function DesertDecor.caves(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Grottes"
	f.Parent = folder
	local terrain = workspace.Terrain
	local rng = Random.new(track.index * 4242)
	-- grande grotte sur le parcours principal
	if track.cave_i0 >= 0 then
		local w = (track.half + Config.WALL + 80) * 2 * S
		local halfW = (track.half + Config.WALL - 8) * S
		local n = 0
		if loadKit() then
			local i = track.cave_i0
			while i <= track.cave_i1 do
				local foot = mountainRoof(f, H.trackCf(track, i, 0, 0), w, 60, rng)
				i += math.max(6, math.floor(foot * 0.5 / (SP * S)))
			end
		else
			for i = track.cave_i0, track.cave_i1, 6 do
				vault(terrain, H.trackCf(track, i, 0, 0), w, 60, rng)
				n += 1
				if n % 10 == 0 then
					task.wait()
				end
			end
		end
		for i = track.cave_i0 + 8, track.cave_i1 - 8, 26 do
			mineFrame(f, H.trackCf(track, i, 0, 0), halfW, 40, true)
		end
		-- rails, chariots et caisses le long d'une paroi
		local railLat = track.half + Config.WALL - 22
		for i = track.cave_i0, track.cave_i1 - 6, 6 do
			local a = H.trackCf(track, i, railLat, 0.2).Position
			local b = H.trackCf(track, i + 6, railLat, 0.2).Position
			local mid = CFrame.lookAt((a + b) / 2, b)
			local len = (b - a).Magnitude + 0.3
			for _, s in ipairs({ -1.6, 1.6 }) do
				H.part(f, Vector3.new(0.35, 0.4, len), mid * CFrame.new(s, 0.5, 0), Color3.fromRGB(90, 86, 84), M.Metal)
			end
			H.part(f, Vector3.new(4.6, 0.4, 0.9), mid * CFrame.new(0, 0.15, 0), Color3.fromRGB(96, 70, 46), M.Wood)
			if rng:NextNumber() < 0.08 then
				local cart = mid * CFrame.new(0, 2.2, 0)
				H.part(f, Vector3.new(4.4, 2.6, 6), cart, Color3.fromRGB(110, 84, 60), M.WoodPlanks)
				blob(f, Vector3.new(3.6, 1.6, 5), cart * CFrame.new(0, 1.5, 0), Color3.fromRGB(210, 170, 90))
			elseif rng:NextNumber() < 0.08 then
				H.part(f, Vector3.new(3, 3, 3), H.trackCf(track, i, railLat + 10, 1.5) * CFrame.Angles(0, rng:NextNumber(0, 1), 0), Color3.fromRGB(150, 110, 70), M.WoodPlanks)
			end
		end
	end
	-- grotte-raccourci
	for _, b in ipairs(track.branches) do
		if b.kind == "cave" then
			local w = (b.half + 110) * 2 * S
			local k = 7
			while k < b.n - 7 do
				local pos = track:toWorld(b.px[k], b.py[k], b.h[k])
				local a = b.ang[k]
				local cf = CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a)))
				if loadKit() then
					local foot = mountainRoof(f, cf, w, 46, rng)
					k += math.max(6, math.floor(foot * 0.5 / (SP * S)))
				else
					vault(terrain, cf, w, 46, rng)
					k += 6
				end
			end
			for k = 12, b.n - 12, 20 do
				local pos = track:toWorld(b.px[k], b.py[k], b.h[k])
				local a = b.ang[k]
				mineFrame(f, CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a))), (b.half + 12) * S, 30, true)
			end
			task.wait()
		end
	end
end

-- ------------------------------------------------------------------ arche de départ far west
local function wagonWheel(parent, cf, r)
	local wood = Color3.fromRGB(96, 66, 42)
	H.part(parent, Vector3.new(0.8, r * 2, r * 2), cf, wood, M.Wood, CYL)
	H.part(parent, Vector3.new(1, r * 2 - 1.6, r * 2 - 1.6), cf, Color3.fromRGB(150, 112, 74), M.Wood, CYL)
	for k = 0, 5 do
		H.part(parent, Vector3.new(1.1, r * 1.8, 0.45), cf * CFrame.Angles(k * math.pi / 6, 0, 0), wood, M.Wood)
	end
	H.part(parent, Vector3.new(1.3, 1.4, 1.4), cf, Color3.fromRGB(60, 50, 44), M.Metal, CYL)
end

function DesertDecor.startArch(track, f)
	local logCol = Color3.fromRGB(128, 88, 56)
	local dark = Color3.fromRGB(86, 58, 36)
	local lat = track.half + 34
	local height = 36
	local towers = {}
	for _, s in ipairs({ -1, 1 }) do
		local base = H.trackCf(track, 0, s * lat, 0)
		towers[s] = base
		-- deux rondins par côté, entretoises en X
		for _, z in ipairs({ -3.5, 3.5 }) do
			H.part(f, Vector3.new(height, 3.4, 3.4), base * CFrame.new(0, height / 2, z) * CFrame.Angles(0, 0, math.pi / 2), logCol, M.Wood, CYL)
			H.part(f, Vector3.new(1.2, 4.2, 4.2), base * CFrame.new(0, height + 0.4, z) * CFrame.Angles(0, 0, math.pi / 2), dark, M.Wood, CYL)
		end
		for _, y in ipairs({ 8, 20 }) do
			H.part(f, Vector3.new(1.4, 1.4, 10.5), base * CFrame.new(0, y, 0) * CFrame.Angles(0.75, 0, 0), dark, M.WoodPlanks)
			H.part(f, Vector3.new(1.4, 1.4, 10.5), base * CFrame.new(0, y, 0) * CFrame.Angles(-0.75, 0, 0), dark, M.WoodPlanks)
		end
		-- roue de chariot, lanterne, tonneaux et botte de foin au pied
		wagonWheel(f, base * CFrame.new(-s * 2.3, height - 6, 0) * CFrame.Angles(0, math.pi / 2, 0), 4.5)
		H.lantern(f, (base * CFrame.new(-s * 2.6, height - 13, 0)).Position)
		for k = 0, 1 do
			H.part(f, Vector3.new(4.2, 3.4, 3.4), base * CFrame.new(s * 6, 2.1, -6 + k * 4) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(140, 96, 58), M.WoodPlanks, CYL)
		end
		H.part(f, Vector3.new(5, 3.2, 3.6), base * CFrame.new(s * 6, 1.6, 6), Color3.fromRGB(222, 188, 100), M.Fabric)
		DesertDecor.saguaro(f, (base * CFrame.new(s * 14, 0, 4)).Position, 14, Random.new(7 + s))
	end
	-- poutres transversales en rondins
	local a, b = towers[-1], towers[1]
	for _, y in ipairs({ height - 2, height + 2.6 }) do
		local p1 = (a * CFrame.new(0, y, 0)).Position
		local p2 = (b * CFrame.new(0, y, 0)).Position
		local len = (p2 - p1).Magnitude + 8
		H.part(f, Vector3.new(len, 2.8, 2.8), CFrame.lookAt((p1 + p2) / 2, p2) * CFrame.Angles(0, math.pi / 2, 0), logCol, M.Wood, CYL)
	end
	-- enseigne en planches suspendue par des chaînes
	local mid = H.trackCf(track, 0, 0, height - 10)
	local span = lat * 2 * S * 0.55
	for k = -1, 1 do
		local board = H.part(f, Vector3.new(span + k * 1.5, 2.6, 0.9), mid * CFrame.new(k * 0.6, k * 2.5, 0) * CFrame.Angles(0, 0, k * 0.012), Color3.fromRGB(150 - k * 12, 104 - k * 8, 64), M.WoodPlanks)
		board.Name = "Planche"
	end
	local sign = H.part(f, Vector3.new(span - 2, 7, 0.4), mid * CFrame.new(0, 0, 0), Color3.fromRGB(140, 96, 60), M.WoodPlanks)
	sign.Transparency = 1
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 20
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "TURBO CIRCUIT"
		t.Font = Enum.Font.Antique
		t.TextScaled = true
		t.TextColor3 = Color3.fromRGB(255, 236, 190)
		t.TextStrokeColor3 = Color3.fromRGB(60, 34, 18)
		t.TextStrokeTransparency = 0
		t.Parent = sg
		sg.Parent = sign
	end
	for _, s in ipairs({ -1, 1 }) do
		local top = (mid * CFrame.new(s * span * 0.42, 9.5, 0)).Position
		local bot = (mid * CFrame.new(s * span * 0.42, 3.8, 0)).Position
		H.part(f, Vector3.new(0.35, (top - bot).Magnitude, 0.35), CFrame.new((top + bot) / 2), Color3.fromRGB(50, 46, 42), M.Metal)
	end
	-- crâne stylisé au centre de la poutre (forme géométrique simple)
	local skull = (mid * CFrame.new(0, 13.5, -1.8)).Position
	blob(f, Vector3.new(3, 2.6, 2.2), CFrame.new(skull), Color3.fromRGB(240, 232, 214))
	for _, s in ipairs({ -1, 1 }) do
		-- cornes : cylindres orientés vers l'extérieur et un peu relevés
		local dir = (mid.RightVector * s + Vector3.new(0, 0.45, 0)).Unit
		local c = skull + Vector3.new(0, 0.6, 0) + dir * 2.4
		H.part(f, Vector3.new(4, 0.8, 0.8), CFrame.lookAt(c, c + dir) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(236, 226, 200), M.SmoothPlastic, CYL)
	end
end

return DesertDecor
