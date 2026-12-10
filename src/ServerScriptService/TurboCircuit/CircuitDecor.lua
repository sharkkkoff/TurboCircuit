-- Habillage « circuit pro » des pistes de prairie : lignes blanches, vibreurs rouges/blancs dans les virages,
-- glissières métalliques, et zone de départ premium (portique acier avec écran LED et feux, cases de grille,
-- muret des stands avec banderoles, tribune couverte, bâtiment des stands). Marques fictives uniquement.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("TurboCircuit"):WaitForChild("Config"))

local CircuitDecor = {}
local S = Config.STUD
local M = Enum.Material
local H -- part, trackCf (fournis par MapBuilder)

local WHITE = Color3.fromRGB(236, 236, 232)
local RED = Color3.fromRGB(200, 36, 36)
local STEEL = Color3.fromRGB(150, 156, 164)
local DARK = Color3.fromRGB(34, 36, 40)
local CONCRETE = Color3.fromRGB(176, 176, 172)
local SPONSORS = { "VELOX", "NOVA OIL", "APEX TYRES", "TURBO CIRCUIT", "KESTREL", "ORBIT FUEL" }

function CircuitDecor.init(helpers)
	H = helpers
end

-- zones sans décor de bord (crevasses, jonctions des raccourcis)
local function blocked(track, i)
	for _, gp in ipairs(track.features.gaps) do
		if i > gp.i0 - 6 and i < gp.i1 + 6 then
			return true
		end
	end
	for _, b in ipairs(track.branches) do
		if math.abs(i - b.A) < 12 or math.abs(i - b.B) < 12 then
			return true
		end
	end
	return false
end

-- bande posée sur la piste entre deux index, enterrée pour ne jamais flotter au-dessus du terrain
local function strip(parent, track, i, j, lat, width, top, color, mat)
	local a = H.trackCf(track, i, lat, 0).Position
	local b = H.trackCf(track, j % track.N, lat, 0).Position
	local len = (b - a).Magnitude
	if len < 0.1 or len > 40 then
		return
	end
	local depth = 1.2
	return H.part(parent, Vector3.new(width, depth, len + 0.2), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, top - depth / 2, 0), color, mat or M.SmoothPlastic)
end

function CircuitDecor.markings(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Marquages"
	f.Parent = folder
	local N = track.N
	for i = 0, N - 1, 3 do
		if not blocked(track, i) then
			for _, s in ipairs({ -1, 1 }) do
				strip(f, track, i, i + 3, s * (track.half - 11), 0.8, 0.2, WHITE)
			end
			-- route de montagne (Vallée) : ligne centrale jaune en pointillés
			if track.def.deco == "pine" and (i // 3) % 2 == 0 then
				strip(f, track, i, i + 3, 0, 0.7, 0.2, Color3.fromRGB(240, 190, 40))
			end
			-- vibreurs dans les virages, des deux côtés, alternés rouge/blanc
			local bend = track:bendAt(i, 8)
			if bend > 0.13 then
				-- traces de pneus (paire de roues) vers la corde : le détail qui « use » la piste
				local side = if (i // 60) % 2 == 0 then -1 else 1
				for _, d in ipairs({ -7, 7 }) do
					local m = strip(f, track, i, i + 3, side * track.half * 0.35 + d, 0.9, 0.04, Color3.fromRGB(16, 16, 18))
					if m then
						m.Transparency = 0.45 + (i % 7) * 0.05
					end
				end
				for _, s in ipairs({ -1, 1 }) do
					strip(f, track, i, i + 3, s * (track.half - 7), 2.4, 0.3, -- sur le bord de l'asphalte (dehors, l'herbe remonte)
						 if (i // 3) % 2 == 0 then RED else WHITE)
				end
			end
		end
		if i % 300 == 0 then
			task.wait()
		end
	end
end

-- glissières de sécurité (type Armco) : poteaux et lisse en acier ; murs de pneus devant, dans les virages serrés
function CircuitDecor.guardrails(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Glissieres"
	f.Parent = folder
	local lat = track.half + Config.WALL - 6
	for i = 0, track.N - 1, 2 do
		if track:bendAt(i, 8) > 0.2 and not blocked(track, i) then
			for _, s in ipairs({ -1, 1 }) do
				local cf = H.trackCf(track, i, s * (lat - 12), 0)
				for k = 0, 2 do -- pile de 3 pneus, le haut peint en blanc une pile sur deux
					local tyre = H.part(f, Vector3.new(1, 2.4, 2.4), cf * CFrame.new(0, 0.5 + k * 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
						if k == 2 and (i // 2) % 2 == 0 then WHITE else Color3.fromRGB(22, 22, 24), M.SmoothPlastic)
					tyre.Shape = Enum.PartType.Cylinder
				end
			end
		end
		if i % 200 == 0 then
			task.wait()
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		local prev
		for i = 0, track.N - 1, 5 do
			if blocked(track, i) then
				prev = nil
			else
				local cf = H.trackCf(track, i, s * lat, 0)
				H.part(f, Vector3.new(0.45, 3.4, 0.45), cf * CFrame.new(0, 1.2, 0), DARK, M.Metal)
				if prev then
					local a, b = prev.Position + Vector3.new(0, 2.2, 0), cf.Position + Vector3.new(0, 2.2, 0)
					local len = (b - a).Magnitude
					if len < 30 then
						H.part(f, Vector3.new(0.3, 1.1, len + 0.3), CFrame.lookAt((a + b) / 2, b), STEEL, M.DiamondPlate)
					end
				end
				prev = cf
			end
		end
		task.wait()
	end
end

local function sign(part, text, color, face)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face or Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = 1.6
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = color
	t.Parent = sg
	sg.Parent = part
end

-- portique de départ : deux tours en treillis, poutre treillis, écran LED et 5 feux rouges
local function gantry(f, track)
	local lat = track.half + 26
	local hgt = 30
	local towers = {}
	for _, s in ipairs({ -1, 1 }) do
		local base = H.trackCf(track, 0, s * lat, 0)
		towers[s] = base
		H.part(f, Vector3.new(6, 1, 6), base * CFrame.new(0, 0.3, 0), CONCRETE, M.Concrete)
		for _, c in ipairs({ { -1.8, -1.8 }, { 1.8, -1.8 }, { -1.8, 1.8 }, { 1.8, 1.8 } }) do
			H.part(f, Vector3.new(0.5, hgt, 0.5), base * CFrame.new(c[1], hgt / 2, c[2]), STEEL, M.Metal)
		end
		for y = 3, hgt - 3, 5 do
			for _, z in ipairs({ -1.8, 1.8 }) do
				H.part(f, Vector3.new(0.25, 0.25, 5.2), base * CFrame.new(0, y + 2.5, z) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0.76, 0, 0), STEEL, M.Metal)
			end
		end
	end
	local mid = H.trackCf(track, 0, 0, hgt)
	local span = lat * 2 * S + 4
	for _, y in ipairs({ -1.6, 1.6 }) do
		for _, z in ipairs({ -1.6, 1.6 }) do
			H.part(f, Vector3.new(span, 0.5, 0.5), mid * CFrame.new(0, y, z), STEEL, M.Metal)
		end
	end
	for x = -span / 2 + 2, span / 2 - 2, 4 do
		H.part(f, Vector3.new(0.25, 4.4, 0.25), mid * CFrame.new(x, 0, -1.6) * CFrame.Angles(0, 0, 0.75), STEEL, M.Metal)
		H.part(f, Vector3.new(0.25, 4.4, 0.25), mid * CFrame.new(x, 0, 1.6) * CFrame.Angles(0, 0, -0.75), STEEL, M.Metal)
	end
	-- écran LED (deux faces)
	local board = H.part(f, Vector3.new(span * 0.5, 6, 0.8), mid * CFrame.new(0, -5.6, 0), Color3.fromRGB(12, 12, 16), M.SmoothPlastic)
	sign(board, "TURBO CIRCUIT", Color3.fromRGB(80, 200, 255), Enum.NormalId.Front)
	sign(board, "TURBO CIRCUIT", Color3.fromRGB(80, 200, 255), Enum.NormalId.Back)
	-- feux de départ
	for k = -2, 2 do
		local box = mid * CFrame.new(k * 3.2, -10.2, 0)
		H.part(f, Vector3.new(2.6, 3.2, 1.2), box, DARK, M.Metal)
		for _, y in ipairs({ 0.7, -0.7 }) do
			-- face aux voitures de la grille (+Z) ; l'axe des cylindres est X
			H.part(f, Vector3.new(0.4, 1.2, 1.2), box * CFrame.new(0, y, 0.65) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(255, 40, 30), M.Neon, Enum.PartType.Cylinder)
		end
	end
end

-- cases de la grille de départ (mêmes positions que CarPhysics.placeOnGrid)
local function gridBoxes(f, track)
	for slot = 0, 7 do
		local row = slot // 2
		local side = if slot % 2 == 1 then 1 else -1
		local i = (track.N - (6 + row * 7)) % track.N
		local cf = H.trackCf(track, i, side * track.half * 0.42, 0)
		H.part(f, Vector3.new(7, 1.2, 0.5), cf * CFrame.new(0, -0.4, -5), WHITE, M.SmoothPlastic)
		H.part(f, Vector3.new(0.5, 1.2, 4), cf * CFrame.new(-side * 3.3, -0.4, -3.2), WHITE, M.SmoothPlastic)
	end
end

-- élément répété le long de la ligne droite (de -span à +span index autour du départ)
local function along(track, span, step, fn)
	for k = -span, span, step do
		fn((k + track.N) % track.N, k)
	end
end

local function pitWall(f, track)
	local lat = track.half + 12
	along(track, 66, 6, function(i, k)
		local a = H.trackCf(track, i, lat, 0).Position
		local b = H.trackCf(track, (i + 6) % track.N, lat, 0).Position
		local cf = CFrame.lookAt((a + b) / 2, b)
		local len = (b - a).Magnitude + 0.3
		H.part(f, Vector3.new(1.6, 4, len), cf * CFrame.new(0, 1.4, 0), CONCRETE, M.Concrete)
		H.part(f, Vector3.new(0.2, 2.6, len), cf * CFrame.new(-0.9, 2, 0), WHITE, M.SmoothPlastic)
		-- grillage au-dessus du muret
		H.part(f, Vector3.new(0.1, 5, len), cf * CFrame.new(0, 5.9, 0), DARK, M.ForceField)
		if (k // 6) % 2 == 0 then
			local banner = H.part(f, Vector3.new(0.15, 2.2, len - 0.4), cf * CFrame.new(-0.92, 2, 0), Color3.fromRGB(20, 22, 30), M.SmoothPlastic)
			sign(banner, SPONSORS[(k // 12) % #SPONSORS + 1], Color3.fromRGB(255, 205, 60), Enum.NormalId.Left)
		end
	end)
end

-- tribune couverte : gradins en béton, sièges colorés, poteaux et toit en tôle
local SHIRTS = { Color3.fromRGB(210, 40, 40), Color3.fromRGB(240, 200, 40), Color3.fromRGB(30, 90, 200), Color3.fromRGB(235, 235, 235),
	Color3.fromRGB(30, 30, 34), Color3.fromRGB(40, 160, 80), Color3.fromRGB(240, 120, 30), Color3.fromRGB(120, 60, 170) }
local SKIN = { Color3.fromRGB(240, 200, 165), Color3.fromRGB(205, 150, 110), Color3.fromRGB(150, 100, 70), Color3.fromRGB(95, 62, 45) }
local function grandstand(f, track)
	local rng = Random.new(42)
	local lat = -(track.half + Config.WALL + 40)
	along(track, 48, 8, function(i)
		local a = H.trackCf(track, i, lat, 0)
		local b = H.trackCf(track, (i + 8) % track.N, lat, 0)
		local cf = CFrame.lookAt((a.Position + b.Position) / 2, b.Position)
		local len = (b.Position - a.Position).Magnitude + 0.4
		H.part(f, Vector3.new(34, 12, len), cf * CFrame.new(-17, -6, 0), CONCRETE, M.Concrete) -- fondation
		for step = 0, 7 do
			local x = -(step * 4 + 2)
			H.part(f, Vector3.new(4, step * 2.2 + 1, len), cf * CFrame.new(x, (step * 2.2 + 1) / 2, 0), CONCRETE, M.Concrete)
			H.part(f, Vector3.new(1.4, 0.9, len - 0.6), cf * CFrame.new(x + 1, step * 2.2 + 1.45, 0), Color3.fromRGB(30, 90, 190), M.SmoothPlastic)	-- public assis, tourné vers la piste : buste aux couleurs variées + tête (environ 2 places sur 3 occupées)
			local y = step * 2.2 + 1.9
			for z = -len / 2 + 0.9, len / 2 - 0.9, 1.6 do
				if rng:NextNumber() < 0.68 then
					local at = cf * CFrame.new(x + 1.1, y, z + rng:NextNumber(-0.2, 0.2))
					H.part(f, Vector3.new(0.8, 1.5, 1.2), at * CFrame.new(0, 0.75, 0), SHIRTS[rng:NextInteger(1, #SHIRTS)], M.Fabric)
					H.part(f, Vector3.new(0.8, 0.8, 0.8), at * CFrame.new(0.05, 1.95, 0), SKIN[rng:NextInteger(1, #SKIN)], M.SmoothPlastic, Enum.PartType.Ball)
				end
			end
		end
		for _, x in ipairs({ -1, -33 }) do
			H.part(f, Vector3.new(0.8, 26, 0.8), cf * CFrame.new(x, 13, 0), STEEL, M.Metal)
		end
		H.part(f, Vector3.new(38, 0.6, len), cf * CFrame.new(-17, 26, 0) * CFrame.Angles(0, 0, -0.12), Color3.fromRGB(210, 214, 220), M.CorrodedMetal)
	end)
end

-- bâtiment des stands : garages au rez-de-chaussée, étage vitré, toit-terrasse
local function pitBuilding(f, track)
	local lat = track.half + Config.WALL + 46
	along(track, 54, 9, function(i, k)
		local a = H.trackCf(track, i, lat, 0)
		local b = H.trackCf(track, (i + 9) % track.N, lat, 0)
		local cf = CFrame.lookAt((a.Position + b.Position) / 2, b.Position)
		local len = (b.Position - a.Position).Magnitude + 0.4
		H.part(f, Vector3.new(26, 12, len), cf * CFrame.new(13, -5, 0), CONCRETE, M.Concrete) -- fondation
		H.part(f, Vector3.new(24, 10, len), cf * CFrame.new(13, 5, 0), Color3.fromRGB(226, 228, 230), M.Concrete)
		H.part(f, Vector3.new(0.4, 7, len - 3), cf * CFrame.new(0.9, 4, 0), DARK, M.Metal) -- porte de garage
		H.part(f, Vector3.new(22, 7, len), cf * CFrame.new(12, 13.5, 0), Color3.fromRGB(110, 150, 180), M.Glass).Transparency = 0.25
		H.part(f, Vector3.new(27, 1, len), cf * CFrame.new(12.5, 17.5, 0), Color3.fromRGB(60, 62, 68), M.Metal)
		local plate = H.part(f, Vector3.new(0.3, 2, len - 1), cf * CFrame.new(0.5, 9, 0), Color3.fromRGB(200, 30, 40), M.SmoothPlastic)
		sign(plate, "STAND " .. tostring((k + 54) // 9 + 1), WHITE, Enum.NormalId.Left)
	end)
end

function CircuitDecor.startZone(track, folder)
	local f = Instance.new("Folder")
	f.Name = "ZoneDepart"
	f.Parent = folder
	gantry(f, track)
	gridBoxes(f, track)
	pitWall(f, track)
	grandstand(f, track)
	pitBuilding(f, track)
end

return CircuitDecor
