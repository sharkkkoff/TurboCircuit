-- Construction des circuits dans le moteur Roblox, style des images de référence :
-- terrain lisse, herbe vive avec taches de terre, chemins de sable, falaises de grès en paliers avec
-- sommets herbeux, arbres ronds, clôtures en bois et montgolfières rayées (designs originaux).
--
-- À lancer UNE FOIS dans Studio (barre de commande, en mode édition) puis enregistrer la place :
--   require(game.ServerScriptService.TurboCircuit.MapBuilder).buildAll()
-- Sinon le serveur construit automatiquement un circuit manquant au lancement (plus lent).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local TC = ReplicatedStorage:WaitForChild("TurboCircuit")
local Config = require(TC:WaitForChild("Config"))
local Track = require(TC:WaitForChild("Track"))

local MapBuilder = {}
MapBuilder.VERSION = 7 -- à augmenter quand le relief change (les circuits enregistrés sont reconstruits)

local DesertDecor = require(script.Parent:WaitForChild("DesertDecor"))
local CircuitDecor = require(script.Parent:WaitForChild("CircuitDecor"))

local S = Config.STUD
local P = Config.PALETTE
local SP = Config.SPACING
local CG = 8 -- pas de la grille de relief (studs)
local CHUNK = 32 -- colonnes de voxels (4 studs) par bloc d'écriture
local MARGIN = 1100 -- marge autour du circuit (unités)

local M = Enum.Material

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- paliers : marches plates séparées par des falaises raides (strates de grès)
local function terrace(h, k)
	local f = h / k
	local fl = math.floor(f)
	return (fl + smooth(((f - fl) - 0.62) / 0.38)) * k
end

local function yieldEvery(counter, n)
	if counter % n == 0 then
		task.wait()
	end
end

local function folderFor(index)
	local maps = workspace:FindFirstChild("TurboMaps")
	if not maps then
		maps = Instance.new("Folder")
		maps.Name = "TurboMaps"
		maps.Parent = workspace
	end
	return maps, maps:FindFirstChild("Track" .. index)
end

function MapBuilder.isBuilt(index)
	local _, f = folderFor(index)
	return f ~= nil and f:GetAttribute("Built") == true and f:GetAttribute("Version") == MapBuilder.VERSION
end

-- ------------------------------------------------------------------ ambiance
function MapBuilder.setupLook()
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(M.Grass, P.grass)
	terrain:SetMaterialColor(M.LeafyGrass, P.grassDark)
	terrain:SetMaterialColor(M.Sand, P.sand)
	terrain:SetMaterialColor(M.Ground, P.ground)
	terrain:SetMaterialColor(M.Sandstone, P.sandstone)
	terrain:SetMaterialColor(M.Rock, P.rock)
	terrain:SetMaterialColor(M.Limestone, P.limestone)
	terrain:SetMaterialColor(M.Slate, Color3.fromRGB(150, 140, 130))
	terrain:SetMaterialColor(M.Salt, Color3.fromRGB(238, 204, 164))
	terrain:SetMaterialColor(M.Mud, Color3.fromRGB(190, 128, 90))
	terrain:SetMaterialColor(M.Asphalt, P.asphalt)
	terrain:SetMaterialColor(M.Pavement, P.pavement)
	terrain:SetMaterialColor(M.Concrete, P.concrete)
	-- brins d'herbe animés (modifiable seulement depuis Studio : sinon on ignore)
	pcall(function()
		terrain.Decoration = true
	end)
	local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.5
	clouds.Density = 0.7
	clouds.Color = Color3.new(1, 1, 1)
	clouds.Parent = terrain
end

function MapBuilder.applyLighting(style)
	Lighting.ExposureCompensation = 0
	Lighting.ClockTime = 14.3
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.8
	Lighting.Ambient = Color3.fromRGB(105, 105, 118)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 165)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	local function get(class)
		local o = Lighting:FindFirstChildOfClass(class)
		if not o then
			o = Instance.new(class)
			o.Parent = Lighting
		end
		return o
	end
	local atm = get("Atmosphere")
	atm.Density = if style == "canyon" then 0.3 else 0.26
	atm.Offset = 0.2
	atm.Color = if style == "canyon" then Color3.fromRGB(235, 214, 190) else Color3.fromRGB(205, 222, 240)
	atm.Decay = Color3.fromRGB(110, 140, 185)
	atm.Glare = 0.25
	atm.Haze = 1.1
	local cc = get("ColorCorrectionEffect")
	cc.Saturation = 0.2
	cc.Contrast = 0.06
	cc.Brightness = 0.02
	cc.TintColor = Color3.new(1, 1, 1)
	local bloom = get("BloomEffect")
	bloom.Intensity = 0.45
	bloom.Size = 24
	bloom.Threshold = 1.6
	local rays = get("SunRaysEffect")
	rays.Intensity = 0.05
	rays.Spread = 0.6
	get("Sky")
	local dof = get("DepthOfFieldEffect")
	dof.FarIntensity = 0.12
	dof.FocusDistance = 80
	dof.InFocusRadius = 120
	dof.NearIntensity = 0
	if style == "prairie" or style == "coucher" then
		-- fin d'après-midi : soleil bas et doré, ombres longues, léger voile
		Lighting.ClockTime = 17.1
		Lighting.GeographicLatitude = 42
		Lighting.Brightness = 3.2
		Lighting.Ambient = Color3.fromRGB(96, 88, 84)
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 136, 126)
		Lighting.EnvironmentSpecularScale = 1
		Lighting.ShadowSoftness = 0.25
		atm.Density = 0.32
		atm.Offset = 0.12
		atm.Color = Color3.fromRGB(255, 214, 176)
		atm.Decay = Color3.fromRGB(214, 150, 112)
		atm.Glare = 0.45
		atm.Haze = 1.6
		cc.Saturation = 0.12
		cc.Contrast = 0.14
		cc.Brightness = 0
		cc.TintColor = Color3.fromRGB(255, 240, 224)
		bloom.Intensity = 0.7
		bloom.Size = 30
		bloom.Threshold = 1.3
		rays.Intensity = 0.13
		rays.Spread = 0.8
		if style == "coucher" then
			-- route de montagne au coucher du soleil : soleil rasant, voile orangé, contre-jour
			Lighting.ClockTime = 17.5
			Lighting.Brightness = 3.4
			Lighting.ExposureCompensation = 0.25
			atm.Color = Color3.fromRGB(255, 190, 140)
			atm.Decay = Color3.fromRGB(200, 110, 90)
			atm.Density = 0.36
			atm.Glare = 0.8
			cc.TintColor = Color3.fromRGB(255, 226, 200)
			rays.Intensity = 0.22
		end
	elseif style == "canyon" then
		-- désert : lumière chaude, pas de teinte bleue dans les ombres
		Lighting.ClockTime = 15
		Lighting.Ambient = Color3.fromRGB(128, 108, 92)
		Lighting.OutdoorAmbient = Color3.fromRGB(176, 150, 128)
		atm.Decay = Color3.fromRGB(196, 150, 116)
		atm.Color = Color3.fromRGB(240, 214, 184)
		atm.Density = 0.24
		cc.TintColor = Color3.fromRGB(255, 244, 228)
		cc.Saturation = 0.28
	elseif style == "city" then
		-- Port Néon : nuit bleu marine, ambiance neutre et sombre pour que néons et enseignes éclairent la rue
		Lighting.ClockTime = 0.3
		Lighting.Brightness = 1.8
		Lighting.Ambient = Color3.fromRGB(64, 68, 90)
		Lighting.OutdoorAmbient = Color3.fromRGB(92, 98, 126)
		Lighting.EnvironmentSpecularScale = 1
		Lighting.ShadowSoftness = 0.5
		atm.Density = 0.34
		atm.Offset = 0.05
		atm.Color = Color3.fromRGB(40, 44, 70)
		atm.Decay = Color3.fromRGB(30, 24, 60)
		atm.Glare = 0
		atm.Haze = 2.2
		cc.Saturation = 0.15
		cc.Contrast = 0.2
		cc.TintColor = Color3.fromRGB(232, 236, 255)
		bloom.Intensity = 1.3
		bloom.Size = 32
		bloom.Threshold = 0.9
		rays.Intensity = 0
	end
end

-- ------------------------------------------------------------------ relief
-- Grille grossière (8 studs) : distance au circuit (par "tampon" autour de chaque point), puis hauteur.
local function buildGrid(track, log)
	local O = track.origin
	local wx0 = math.floor((O.X + (track.minx - MARGIN) * S) / 32) * 32
	local wz0 = math.floor((O.Z + (track.miny - MARGIN) * S) / 32) * 32
	local wx1 = math.ceil((O.X + (track.maxx + MARGIN) * S) / 32) * 32
	local wz1 = math.ceil((O.Z + (track.maxy + MARGIN) * S) / 32) * 32
	local nx = (wx1 - wx0) // CG + 1
	local nz = (wz1 - wz0) // CG + 1
	local cnt = nx * nz
	local ux, uz = {}, {}
	for ix = 0, nx - 1 do
		ux[ix] = (wx0 + ix * CG - O.X) / S
	end
	for iz = 0, nz - 1 do
		uz[iz] = (wz0 + iz * CG - O.Z) / S
	end
	local canyon = track.style == "canyon"
	local R = 1000
	local Rc = math.ceil(R * S / CG)
	local bestD = table.create(cnt, R * R)
	local bestI = table.create(cnt, -1)
	local px, py = track.px, track.py
	for i = 0, track.N - 1, 2 do
		local cx = math.floor((O.X + px[i] * S - wx0) / CG + 0.5)
		local cz = math.floor((O.Z + py[i] * S - wz0) / CG + 0.5)
		local x, y = px[i], py[i]
		for iz = math.max(0, cz - Rc), math.min(nz - 1, cz + Rc) do
			local dz = uz[iz] - y
			local dz2 = dz * dz
			local row = iz * nx + 1
			for ix = math.max(0, cx - Rc), math.min(nx - 1, cx + Rc) do
				local dx = ux[ix] - x
				local d2 = dx * dx + dz2
				local k = row + ix
				if d2 < bestD[k] then
					bestD[k] = d2
					bestI[k] = i
				end
			end
		end
		yieldEvery(i, 120)
	end
	-- embranchements
	local Rb = 520
	local Rbc = math.ceil(Rb * S / CG)
	local bD = table.create(cnt, Rb * Rb)
	local bB = table.create(cnt, 0)
	local bK = table.create(cnt, 0)
	for bi, b in ipairs(track.branches) do
		for k = 0, b.n - 1 do
			local cx = math.floor((O.X + b.px[k] * S - wx0) / CG + 0.5)
			local cz = math.floor((O.Z + b.py[k] * S - wz0) / CG + 0.5)
			for iz = math.max(0, cz - Rbc), math.min(nz - 1, cz + Rbc) do
				local dz = uz[iz] - b.py[k]
				local row = iz * nx + 1
				for ix = math.max(0, cx - Rbc), math.min(nx - 1, cx + Rbc) do
					local dx = ux[ix] - b.px[k]
					local d2 = dx * dx + dz * dz
					local j = row + ix
					if d2 < bD[j] then
						bD[j] = d2
						bB[j] = bi
						bK[j] = k
					end
				end
			end
		end
		task.wait()
	end
	log("  relief : distances calculées")

	-- hauteurs (unités puis studs), distance au bord de la route, hauteur de route locale
	local H = table.create(cnt, 0)
	local DE = table.create(cnt, 1e4)
	local RH = table.create(cnt, 0)
	local half = track.half
	local lim = half + Config.WALL
	local terr = track.def.terr or 70
	local N = track.N
	for iz = 0, nz - 1 do
		for ix = 0, nx - 1 do
			local k = iz * nx + ix + 1
			local x, z = ux[ix], uz[iz]
			local i = bestI[k]
			local d = math.sqrt(bestD[k])
			local n1 = math.noise(x / 900, z / 900, 5.1)
			local th, h
			if i >= 0 then
				local a = track.ang[i]
				local along = (x - px[i]) * math.cos(a) + (z - py[i]) * math.sin(a)
				th = track:h_at((i * SP + along) % track.L) - 2.2 / S -- mesuré : 2,2 studs sous la piste, les voxels remontent la surface de ~1,2 stud
			else
				th = 0
			end
			if canyon then
				-- avec le kit 3D, les falaises sont des modèles : le relief en voxels reste plus bas et en retrait
				local kitC = DesertDecor.hasKit()
				local p0 = if kitC then 300 else 520
				local rs = if kitC then 130 else 10
				local far = p0 + n1 * 180
				local of = math.clamp((math.min(i, N - i) - 70) / 90, 0, 1)
				if i < 0 then
					of = 1
				end
				local plateau = lerp(th + p0 + n1 * 180, far, math.clamp((d - 300) / 200, 0, 1))
				plateau = plateau * of + (th + 40 + math.noise(x / 400, z / 400, 2.2) * 60) * (1 - of)
				if d < lim + rs then
					h = th
				else
					local t = smooth((d - lim - rs) / 150)
					h = lerp(th, plateau, t)
					h = th + terrace(h - th, 115)
				end
			elseif i >= 0 and math.min(i, N - i) < 75 and d < lim + 260 then
				h = th -- zone de départ à plat (tribune, stands)
			elseif track.style == "city" then
				-- ville : sol presque plat, quelques terrasses de quartier
				local base = 10 + terrace(math.max(0, n1 * 90), 30)
				if d < lim + 10 then
					h = th
				else
					h = lerp(th, base, smooth((d - lim - 10) / 200))
				end
			else
				local hills = 30 + terr * (n1 * 1.4 + math.noise(x / 650, z / 650, 1.7) * 0.6)
				local rcl = 640 + math.noise(x / 1500, z / 1500, 9.3) * 260
				local rise = smooth((d - rcl) / 170) * (430 + math.noise(x / 500, z / 500, 4.4) * 120)
				if rise > 0 then
					hills += terrace(rise, 110)
				end
				if d < lim + 10 then
					h = th
				else
					h = lerp(th, hills, smooth((d - lim - 10) / 260))
				end
			end
			-- crevasse / gouffre : fosse profonde sous la piste
			if i >= 0 and d < lim + 60 then
				local a = track.ang[i]
				local sg = i * SP + (x - px[i]) * math.cos(a) + (z - py[i]) * math.sin(a)
				local gp = track:gapAt(sg)
				if gp then
					h = math.min(h, th - (if gp.big then 450 else 280))
				end
			end
			local de = d - half
			-- embranchements (canyon : grotte en tranchée, vallée des vignes, corniche)
			local bi = bB[k]
			if bi > 0 then
				local bd = math.sqrt(bD[k])
				local b = track.branches[bi]
				local bf = b.h[bK[k]] - 2.2 / S -- même correction que la piste principale
				local bhf = b.half
				if b.kind == "cave" then
					if bd < bhf + 90 then
						h = bf
					end
				elseif b.kind == "ledge" then
					if bd < bhf + 20 then
						h = bf
					elseif bd < bhf + 140 then
						h = math.min(h, lerp(bf, bf + 330, smooth((bd - bhf - 20) / 120)))
					end
				else
					local vl = bhf + 150
					if bd < vl then
						h = bf
					elseif bd < vl + 260 then
						h = math.min(h, lerp(bf, h, smooth((bd - vl) / 260)))
					end
				end
				if bd - bhf < de then
					de = bd - bhf
					th = bf
				end
			end
			H[k] = O.Y + h * S
			DE[k] = de
			RH[k] = O.Y + th * S
		end
		yieldEvery(iz, 40)
	end
	-- pente (studs par stud)
	local G = table.create(cnt, 0)
	for iz = 1, nz - 2 do
		for ix = 1, nx - 2 do
			local k = iz * nx + ix + 1
			local gx = math.abs(H[k + 1] - H[k - 1])
			local gz = math.abs(H[k + nx] - H[k - nx])
			G[k] = math.max(gx, gz) / (2 * CG)
		end
	end
	log("  relief : hauteurs calculées")
	return { wx0 = wx0, wz0 = wz0, wx1 = wx1, wz1 = wz1, nx = nx, nz = nz, H = H, DE = DE, RH = RH, G = G, track = track }
end

-- interpolation bilinéaire d'un tableau de la grille en position monde (studs)
local function sample(g, arr, x, z)
	local fx = math.clamp((x - g.wx0) / CG, 0, g.nx - 1.001)
	local fz = math.clamp((z - g.wz0) / CG, 0, g.nz - 1.001)
	local ix, iz = math.floor(fx), math.floor(fz)
	local tx, tz = fx - ix, fz - iz
	local k = iz * g.nx + ix + 1
	local a = arr[k] + (arr[k + 1] - arr[k]) * tx
	local b = arr[k + g.nx] + (arr[k + g.nx + 1] - arr[k + g.nx]) * tx
	return a + (b - a) * tz
end
MapBuilder.sample = sample

-- strates d'épaisseurs variées : grès, calcaire pâle, bandes plus foncées
-- (Rock et Limestone restent bleutés même teintés, Salt reste blanc : grès, sable et terre à la place)
local STRATA = { M.Sand, M.Sandstone, M.Sandstone, M.Sand, M.Sandstone, M.Sand, M.Sandstone, M.Sandstone }
local function strata(y)
	local band = math.floor((y + math.sin(y / 31) * 5) / 10) % #STRATA
	return STRATA[band + 1]
end

local function writeTerrain(g, log)
	local terrain = workspace.Terrain
	local canyon = g.track.style == "canyon"
	local city = g.track.style == "city"
	local minY, maxY = math.huge, -math.huge
	for k = 1, #g.H do
		minY = math.min(minY, g.H[k])
		maxY = math.max(maxY, g.H[k])
	end
	local bottom = math.floor((minY - 24) / 4) * 4
	local top = math.ceil((maxY + 24) / 4) * 4
	local span = CHUNK * 4
	local count = 0
	local total = math.ceil((g.wx1 - g.wx0) / span) * math.ceil((g.wz1 - g.wz0) / span)
	for X0 = g.wx0, g.wx1 - 1, span do
		for Z0 = g.wz0, g.wz1 - 1, span do
			-- hauteurs et matériaux de surface des colonnes du bloc
			local colH, colM, colDeep = {}, {}, {}
			local lo, hi = math.huge, -math.huge
			for cx = 1, CHUNK do
				local hx, mx, dx = {}, {}, {}
				local x = X0 + (cx - 1) * 4 + 2
				for cz = 1, CHUNK do
					local z = Z0 + (cz - 1) * 4 + 2
					local h = sample(g, g.H, x, z)
					local de = sample(g, g.DE, x, z)
					local gr = sample(g, g.G, x, z)
					local rel = h - sample(g, g.RH, x, z)
					local edge = math.noise(x / 45, z / 45, 0.7) * 9
					local mat
					local deep = if canyon then M.Sandstone else M.Ground -- (Ground devient verdâtre en grand)
					if city then
						deep = M.Concrete
						if de < 2 then
							mat = M.Asphalt
						elseif de < 22 then
							mat = M.Concrete -- trottoir
						elseif gr > 0.5 then
							mat = M.Concrete
						else
							mat = if math.noise(x / 160, z / 160, 6.6) > 0.45 then M.Grass else M.Pavement
						end
					elseif gr > 0.72 then
						mat = "strata"
						deep = "strata"
					elseif not canyon and de < 0 then
						mat = M.Asphalt -- prairie : vraie route, bord net (les lignes blanches cachent les marches des voxels)
					elseif not canyon and de < 14 then
						mat = M.Grass
					elseif de < edge then
						mat = M.Sand
					elseif de < 16 + edge then
						mat = if canyon then M.Sand else M.Ground
					elseif canyon then
						-- sable clair partout (fond et sommets), taches de grès et de terre
						local n = math.noise(x / 90, z / 90, 3.3)
						mat = if n > 0.32 or n < -0.38 then M.Sandstone else M.Sand
					else
						local n = math.noise(x / 110, z / 110, 6.6)
						if n > 0.36 then
							mat = M.Ground -- taches de terre dans l'herbe
						elseif n < -0.3 then
							mat = M.LeafyGrass
						else
							mat = M.Grass
						end
					end
					if rel > 20 and not city then
						deep = "strata"
					end
					hx[cz] = h
					mx[cz] = mat
					dx[cz] = deep
					lo = math.min(lo, h)
					hi = math.max(hi, h)
				end
				colH[cx] = hx
				colM[cx] = mx
				colDeep[cx] = dx
			end
			local yLo = math.floor((lo - 12) / 4) * 4
			local yHi = math.ceil((hi + 4) / 4) * 4
			local cxw, czw = X0 + span / 2, Z0 + span / 2
			-- dessous : plein ; dessus : vide (efface une construction précédente)
			if yLo - bottom >= 4 then
				terrain:FillBlock(CFrame.new(cxw, (bottom + yLo) / 2, czw), Vector3.new(span, yLo - bottom, span), M.Ground)
			end
			if top - yHi >= 4 then
				terrain:FillBlock(CFrame.new(cxw, (yHi + top) / 2, czw), Vector3.new(span, top - yHi, span), M.Air)
			end
			local ny = (yHi - yLo) // 4
			local mats, occ = table.create(CHUNK), table.create(CHUNK)
			for cx = 1, CHUNK do
				local mX, oX = table.create(ny), table.create(ny)
				local hx, mx, dx = colH[cx], colM[cx], colDeep[cx]
				for vy = 1, ny do
					local y0 = yLo + (vy - 1) * 4
					local mY, oY = table.create(CHUNK), table.create(CHUNK)
					local st = strata(y0)
					for cz = 1, CHUNK do
						local h = hx[cz]
						local o = (h - y0) / 4
						if o <= 0 then
							mY[cz] = M.Air
							oY[cz] = 0
						else
							if o > 1 then
								o = 1
							end
							local depth = h - y0
							local m
							if depth < 6 then
								m = mx[cz]
							else
								m = dx[cz]
							end
							if m == "strata" then
								m = st
							end
							mY[cz] = m
							oY[cz] = o
						end
					end
					mX[vy] = mY
					oX[vy] = oY
				end
				mats[cx] = mX
				occ[cx] = oX
			end
			local region = Region3.new(Vector3.new(X0, yLo, Z0), Vector3.new(X0 + span, yHi, Z0 + span))
			terrain:WriteVoxels(region, 4, mats, occ)
			count += 1
			if count % 6 == 0 then
				task.wait()
			end
			if count % 150 == 0 then
				log(("  terrain : %d / %d blocs"):format(count, total))
			end
		end
	end
	log(("  terrain : %d blocs écrits"):format(count))
end

-- ------------------------------------------------------------------ pièces de décor
local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- arbre rond façon cartoon : tronc + 2 ou 3 boules de feuillage
local function tree(parent, pos, scale, rng)
	local m = Instance.new("Model")
	m.Name = "Arbre"
	local th = 7 * scale
	part(m, Vector3.new(th, 1.6 * scale, 1.6 * scale), CFrame.new(pos + Vector3.new(0, th / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), P.trunk, M.Wood, Enum.PartType.Cylinder)
	local leaf = P.leaves[rng:NextInteger(1, #P.leaves)]
	local r = 6 * scale
	part(m, Vector3.new(r * 2, r * 2, r * 2), CFrame.new(pos + Vector3.new(0, th + r * 0.6, 0)), leaf, M.SmoothPlastic, Enum.PartType.Ball)
	local n = rng:NextInteger(1, 3)
	for _ = 1, n do
		local a = rng:NextNumber(0, math.pi * 2)
		local rr = r * rng:NextNumber(0.55, 0.75)
		local off = Vector3.new(math.cos(a) * r * 0.7, th + r * rng:NextNumber(0.2, 0.9), math.sin(a) * r * 0.7)
		part(m, Vector3.new(rr * 2, rr * 2, rr * 2), CFrame.new(pos + off), leaf:Lerp(Color3.new(1, 1, 0.6), 0.08), M.SmoothPlastic, Enum.PartType.Ball)
	end
	m.Parent = parent
end

local function bush(parent, pos, scale, rng)
	local leaf = P.leaves[rng:NextInteger(1, #P.leaves)]
	for _ = 1, 2 do
		local r = scale * rng:NextNumber(1.6, 2.6)
		part(parent, Vector3.new(r * 2, r * 2, r * 2), CFrame.new(pos + Vector3.new(rng:NextNumber(-2, 2), r * 0.5, rng:NextNumber(-2, 2))), leaf, M.SmoothPlastic, Enum.PartType.Ball)
	end
end

local function rock(parent, pos, scale, rng)
	local c = P.sandstone:Lerp(Color3.fromRGB(120, 100, 90), rng:NextNumber(0.1, 0.6))
	part(parent, Vector3.new(scale * rng:NextNumber(1, 1.6), scale * rng:NextNumber(0.6, 1), scale * rng:NextNumber(1, 1.5)),
		CFrame.new(pos + Vector3.new(0, scale * 0.25, 0)) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6.3), rng:NextNumber(-0.4, 0.4)), c, M.Slate)
end

local function lantern(parent, pos)
	local p = part(parent, Vector3.new(1.4, 2.2, 1.4), CFrame.new(pos), Color3.fromRGB(255, 170, 80), M.Neon)
	p.Transparency = 0.15
	part(parent, Vector3.new(1.8, 0.4, 1.8), CFrame.new(pos + Vector3.new(0, 1.3, 0)), Color3.fromRGB(40, 36, 32), M.Metal)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 190, 110)
	l.Range = 40
	l.Brightness = 0.9
	l.Shadows = false
	l.Parent = p
end

local function trackCf(track, i, lat, dy)
	local x, y, h = track:pointAt(i, lat)
	local a = track.ang[i % track.N]
	local pos = track:toWorld(x, y, h) + Vector3.new(0, dy or 0, 0)
	return CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a)))
end

local function startLine(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Depart"
	f.Parent = folder
	local western = track.style == "canyon"
	local w = track.half * 2 * S
	local n = math.floor(w / 4)
	for row = 0, 1 do
		for k = 0, n - 1 do
			local lat = (-w / 2 + (k + 0.5) * 4) / S
			local cf = trackCf(track, 0, lat, -0.4) * CFrame.new(0, 0, (row - 0.5) * 4) -- enterré : ne flotte pas sur l'asphalte
			local white = (k + row) % 2 == 0
			part(f, Vector3.new(4, 1.2, 4), cf, if white then Color3.new(1, 1, 1) else Color3.fromRGB(25, 25, 28), M.SmoothPlastic)
		end
	end
	if western then
		DesertDecor.startArch(track, f) -- ailleurs : portique acier de CircuitDecor.startZone
	end
end

local function boostPads(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Boosts"
	f.Parent = folder
	for _, b in ipairs(track.features.boosts) do
		local cf = trackCf(track, b.i, b.lat, 0.2)
		part(f, Vector3.new(28, 0.3, 17), cf, Color3.fromRGB(255, 120, 30), M.SmoothPlastic)
		for k = -1, 1 do
			for _, s in ipairs({ -1, 1 }) do
				local c = cf * CFrame.new(s * 3.2, 0.12, k * 5) * CFrame.Angles(0, s * 0.75, 0)
				part(f, Vector3.new(1.4, 0.3, 9), c, Color3.fromRGB(255, 235, 80), M.Neon)
			end
		end
	end
end

-- tremplin avant chaque crevasse, panneaux d'avertissement
local function gapRamps(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Crevasses"
	f.Parent = folder
	for _, gp in ipairs(track.features.gaps) do
		local w = track.half * 2 * S
		local len = gp.ramp * SP * S
		local cf = trackCf(track, gp.i0 - 4, 0, 1.25) * CFrame.new(0, 0, -0.5 * SP * S)
		-- la pente monte dans le sens de la course
		part(f, Vector3.new(w, 2.5, len), cf * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(240, 120, 30), M.WoodPlanks, Enum.PartType.Wedge)
		for k = -3, 3 do
			local lat = k * track.half / 3.6
			part(f, Vector3.new(2, 0.4, 2.5), trackCf(track, gp.i0, lat, 2.4), Color3.new(1, 1, 1), M.SmoothPlastic)
		end
		for _, side in ipairs({ -1, 1 }) do
			local post = trackCf(track, gp.i0 - 30, side * (track.half + 20), 6)
			part(f, Vector3.new(1, 12, 1), post, P.wood, M.Wood)
			local board = part(f, Vector3.new(12, 4, 0.6), post * CFrame.new(0, 7, 0), Color3.fromRGB(255, 205, 40), M.SmoothPlastic)
			for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
				local sgui = Instance.new("SurfaceGui")
				sgui.Face = face
				sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				sgui.PixelsPerStud = 20
				local t = Instance.new("TextLabel")
				t.Size = UDim2.fromScale(1, 1)
				t.BackgroundTransparency = 1
				t.Text = if gp.big then "⚠ GOUFFRE" else "⚠ CREVASSE"
				t.Font = Enum.Font.GothamBlack
				t.TextScaled = true
				t.TextColor3 = Color3.fromRGB(30, 30, 30)
				t.Parent = sgui
				sgui.Parent = board
			end
		end
	end
end

local function caves(track, folder)
	if track.style == "canyon" then
		return DesertDecor.caves(track, folder) -- voûte naturelle et décor de mine
	end
	local f = Instance.new("Folder")
	f.Name = "Grottes"
	f.Parent = folder
	local terrain = workspace.Terrain
	-- grande grotte sur le parcours principal : plafond de grès au-dessus de la piste
	if track.cave_i0 >= 0 then
		local w = (track.half + Config.WALL + 80) * 2 * S
		for i = track.cave_i0, track.cave_i1, 2 do
			local cf = trackCf(track, i, 0, 0)
			terrain:FillBlock(cf * CFrame.new(0, 58 + 60, 0), Vector3.new(w, 120, SP * 2 * S + 4), M.Sandstone)
			if (i - track.cave_i0) % 12 == 0 then
				for _, s in ipairs({ -1, 1 }) do
					lantern(f, trackCf(track, i, s * (track.half + Config.WALL + 2), 6).Position)
				end
			end
		end
	end
	-- grotte-raccourci : plafond au-dessus de la tranchée
	for _, b in ipairs(track.branches) do
		if b.kind == "cave" then
			local w = (b.half + 110) * 2 * S
			for k = 0, b.n - 1, 2 do
				local pos = track:toWorld(b.px[k], b.py[k], b.h[k])
				local a = b.ang[k]
				local cf = CFrame.lookAt(pos, pos + Vector3.new(math.cos(a), 0, math.sin(a)))
				local edge = math.min(k, b.n - 1 - k)
				if edge > 6 then
					terrain:FillBlock(cf * CFrame.new(0, 46 + 60, 0), Vector3.new(w, 120, SP * 2 * S + 4), M.Sandstone)
				end
				if k % 12 == 0 then
					for _, s in ipairs({ -1, 1 }) do
						local p = pos + Vector3.new(-math.sin(a), 0, math.cos(a)) * (s * (b.half + 14) * S) + Vector3.new(0, 6, 0)
						lantern(f, p)
					end
				end
			end
		end
	end
end

local ROUND_TREES = { "ArbreRond1", "ArbreRond2", "ArbreRond3", "ArbreRond4" }
local PINES = { "Sapin1", "Sapin2" }
local HEDGES = { "Haie1", "Haie2" }
local PEBBLES = { "Caillou1", "Caillou2", "Caillou3" }

local function decorate(track, g, folder)
	local f = Instance.new("Folder")
	f.Name = "Decor"
	f.Parent = folder
	local rng = Random.new(track.index * 131)
	local canyon = track.style == "canyon"
	local lim = track.half + Config.WALL
	local trees, bushes, rocks = 0, 0, 0
	local forest = track.def.deco == "pine" -- Vallée : forêt de sapins dense
	local maxTrees = if canyon then 260 elseif forest then 1100 else 650
	for iz = 2, g.nz - 3, 2 do
		for ix = 2, g.nx - 3, 2 do
			local k = iz * g.nx + ix + 1
			local de = g.DE[k]
			local gr = g.G[k]
			local x = g.wx0 + ix * CG + rng:NextNumber(-3, 3)
			local z = g.wz0 + iz * CG + rng:NextNumber(-3, 3)
			local h = sample(g, g.H, x, z)
			local rel = h - g.RH[k]
			local pos = Vector3.new(x, h - 0.6, z)
			if de > lim - track.half + 25 and gr < 0.35 then
				local grassy = (not canyon) or rel > 30
				local dense = math.noise(x / 260, z / 260, 8.8) > 0.05
				if grassy and trees < maxTrees and rng:NextNumber() < (if dense then (if forest then 0.08 else 0.045) else (if forest then 0.02 else 0.008)) then
					-- arbres du kit Blender (sapins surtout dans la Vallée), sinon arbres en blocs
					local sc = rng:NextNumber(0.9, 1.7)
					local names = if track.def.deco == "pine" and rng:NextNumber() < 0.65 then PINES else ROUND_TREES
					if not DesertDecor.place(f, names, pos, sc * 18, rng) then
						tree(f, pos, sc, rng)
					end
					trees += 1
				elseif grassy and bushes < 500 and rng:NextNumber() < 0.012 then
					local sc = rng:NextNumber(0.8, 1.4)
					if not DesertDecor.place(f, HEDGES, pos, sc * 4, rng) then
						bush(f, pos, sc, rng)
					end
					bushes += 1
				elseif not canyon and rocks < 200 and rng:NextNumber() < 0.004 then
					DesertDecor.place(f, PEBBLES, pos, rng:NextNumber(3, 14), rng, true)
					rocks += 1
				elseif canyon and not grassy and rocks < 300 and rng:NextNumber() < 0.03 then
					rock(f, pos, rng:NextNumber(3, 10), rng)
					rocks += 1
				end
			elseif canyon and de > lim - track.half and gr >= 0.35 and gr < 0.9 and rocks < 300 and rng:NextNumber() < 0.04 then
				rock(f, pos, rng:NextNumber(4, 12), rng)
				rocks += 1
			end
		end
		yieldEvery(iz, 30)
	end
	return trees
end

-- ------------------------------------------------------------------ Port Néon
-- barrières basses avec une bande de néon (cyan à gauche, magenta à droite) et lampadaires
local function neonBarriers(track, folder)
	local f = Instance.new("Folder")
	f.Name = "Barrieres"
	f.Parent = folder
	local lat = track.half + Config.WALL - 6
	-- ligne centrale en pointillés (bien visible la nuit)
	for i = 0, track.N - 1, 6 do
		local skip = false
		for _, gp in ipairs(track.features.gaps) do
			if i > gp.i0 - 8 and i < gp.i1 + 2 then
				skip = true
			end
		end
		if not skip then
			part(f, Vector3.new(0.9, 0.2, 8), trackCf(track, i, 0, 0.12), Color3.fromRGB(245, 245, 235), M.SmoothPlastic)
		end
	end
	for si, s in ipairs({ -1, 1 }) do
		local col = P.neon[si]
		local prev
		for i = 0, track.N - 1, 5 do
			local skip = false
			for _, gp in ipairs(track.features.gaps) do
				if i > gp.i0 - 6 and i < gp.i1 + 6 then
					skip = true
				end
			end
			if skip then
				prev = nil
			else
				local cf = trackCf(track, i, s * lat, 0)
				if prev then
					local a, b = prev.Position, cf.Position
					local len = (b - a).Magnitude
					if len < 30 then
						local mid = CFrame.lookAt((a + b) / 2, b)
						part(f, Vector3.new(1.2, 2.2, len + 0.4), mid * CFrame.new(0, 1.1, 0), Color3.fromRGB(34, 36, 46), M.Metal)
						part(f, Vector3.new(1.3, 0.35, len + 0.4), mid * CFrame.new(0, 2.0, 0), col, M.Neon)
					end
				end
				prev = cf
				if i % 25 == 0 then
					-- lampadaire penché vers la piste
					local base = trackCf(track, i, s * (lat + 8), 0)
					part(f, Vector3.new(0.8, 18, 0.8), base * CFrame.new(0, 9, 0), Color3.fromRGB(50, 52, 62), M.Metal)
					local head = part(f, Vector3.new(4, 0.6, 1.4), base * CFrame.new(-s * 1.6, 18, 0), Color3.fromRGB(255, 240, 210), M.Neon)
					local l = Instance.new("SpotLight")
					l.Face = Enum.NormalId.Bottom
					l.Angle = 120
					l.Range = 60
					l.Brightness = 5
					l.Color = Color3.fromRGB(255, 225, 180)
					l.Parent = head
				end
			end
		end
		task.wait()
	end
end

local SIGNS = { "NÉON", "TURBO", "CAFÉ", "HÔTEL", "PIZZA", "ARCADE", "RAMEN", "GARAGE", "DISCO", "24/24", "CINÉ", "KARAOKÉ" }

-- enseigne lumineuse sur la façade avant (un immeuble sur trois environ)
local function addSign(m, pos, w, d, hgt, rng)
	if rng:NextNumber() < 0.35 then
		local sw = math.min(w * 0.9, 22)
		local sign = part(m, Vector3.new(sw, sw * 0.32, 0.6), CFrame.new(pos + Vector3.new(0, math.min(hgt * 0.5, 30), d / 2 + 0.5)), Color3.fromRGB(12, 12, 20), M.SmoothPlastic)
		local txt = SIGNS[rng:NextInteger(1, #SIGNS)]
		local tc = P.neon[rng:NextInteger(1, #P.neon)]
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local sg = Instance.new("SurfaceGui")
			sg.Face = face
			sg.LightInfluence = 0
			sg.Brightness = 2.5
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 16
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = txt
			t.Font = Enum.Font.GothamBlack
			t.TextScaled = true
			t.TextColor3 = tc
			t.Parent = sg
			sg.Parent = sign
		end
		do
			-- l'enseigne colore la rue et la façade
			local glow = Instance.new("PointLight")
			glow.Color = tc
			glow.Range = 28
			glow.Brightness = 2
			glow.Shadows = false
			glow.Parent = sign
		end
	end
end

local function tower(parent, pos, w, d, hgt, rng)
	local m = Instance.new("Model")
	m.Name = "Immeuble"
	local body = part(m, Vector3.new(w, hgt, d), CFrame.new(pos + Vector3.new(0, hgt / 2, 0)), P.tower[rng:NextInteger(1, #P.tower)], M.SmoothPlastic)
	body.CastShadow = false
	local col = P.neon[rng:NextInteger(1, #P.neon)]
	-- fenêtres : bandes lumineuses, certains étages éteints
	local warm = Color3.fromRGB(255, 220, 150)
	for k = 1, math.floor(hgt / 7) do
		if rng:NextNumber() < 0.55 then
			local lit = if rng:NextNumber() < 0.75 then warm else Color3.fromRGB(120, 200, 255)
			part(m, Vector3.new(w + 0.3, 1.6, d * 0.86), CFrame.new(pos.X, pos.Y + k * 7 - 2, pos.Z), lit, M.Neon)
		end
	end
	-- arêtes en néon, liseré de toit, antenne
	if rng:NextNumber() < 0.6 then
		for _, sx in ipairs({ -1, 1 }) do
			part(m, Vector3.new(0.6, hgt, 0.6), CFrame.new(pos + Vector3.new(sx * w / 2, hgt / 2, d / 2)), col, M.Neon)
		end
	end
	part(m, Vector3.new(w + 0.6, 0.6, d + 0.6), CFrame.new(pos + Vector3.new(0, hgt, 0)), col, M.Neon)
	if rng:NextNumber() < 0.3 then
		part(m, Vector3.new(0.5, 14, 0.5), CFrame.new(pos + Vector3.new(0, hgt + 7, 0)), Color3.fromRGB(255, 50, 50), M.Neon)
	end
	addSign(m, pos, w, d, hgt, rng)
	m.Parent = parent
	return m
end

-- immeubles sur une grille d'îlots (un tous les 40 studs), plus hauts loin de la piste
local TOWERS = { "Tour1", "Tour2", "Tour3", "Tour4" }
local BLOCKS = { "Immeuble1", "Immeuble2", "Tour4" }

local function buildCity(track, g, folder)
	local f = Instance.new("Folder")
	f.Name = "Ville"
	f.Parent = folder
	local rng = Random.new(track.index * 977)
	local count = 0
	for iz = 2, g.nz - 3, 5 do
		for ix = 2, g.nx - 3, 5 do
			if count < 420 then
				local k = iz * g.nx + ix + 1
				local w = rng:NextNumber(16, 32)
				local d = rng:NextNumber(16, 32)
				local clear = Config.WALL + 18 + math.max(w, d) / S * 0.75 -- rues bordées d'immeubles, sans grands vides
				local de = g.DE[k]
				if de > clear and g.G[k] < 0.35 and rng:NextNumber() < 0.8 then
					local x = g.wx0 + ix * CG + rng:NextNumber(-4, 4)
					local z = g.wz0 + iz * CG + rng:NextNumber(-4, 4)
					local h = sample(g, g.H, x, z)
					local far = math.clamp((de - clear) / 900, 0, 1)
					local hgt = rng:NextNumber(30, 70) + far * rng:NextNumber(40, 160)
					if rng:NextNumber() < 0.06 then
						hgt += 120
					end
					-- immeubles Blender (kit ville) alignés sur la grille des rues, sinon immeubles en blocs
					local m = DesertDecor.place(f, if hgt > 75 then TOWERS else BLOCKS, Vector3.new(x, h - 1, z), hgt, rng, false, rng:NextInteger(0, 3) * math.pi / 2)
					if m then
						local col = P.neon[rng:NextInteger(1, #P.neon)]
						local wall = P.tower[rng:NextInteger(1, #P.tower)]
						-- teinte des fenêtres par immeuble (néon : valeurs basses, sinon blanc saturé)
						local win = ({ Color3.fromRGB(160, 128, 92), Color3.fromRGB(110, 130, 160), Color3.fromRGB(150, 148, 140), Color3.fromRGB(170, 120, 80) })[rng:NextInteger(1, 4)]
						for _, p in ipairs(m:GetDescendants()) do
							if p:IsA("BasePart") then
								local n = string.lower(p.Name)
								if string.sub(n, 1, 4) == "neon" then
									p.Color = col
								elseif string.sub(n, 1, 5) == "beton" then
									p.Color = wall
								elseif string.sub(n, 1, 7) == "fenetre" then
									p.Color = win
								end
							end
						end
						local _, size = m:GetBoundingBox()
						addSign(m, Vector3.new(x, h - 1, z), size.X, size.Z, hgt, rng)
					else
						tower(f, Vector3.new(x, h - 1, z), w, d, hgt, rng)
					end
					count += 1
				end
			end
		end
		task.wait()
	end
	return count
end

DesertDecor.init({ part = part, trackCf = trackCf, sample = sample, lantern = lantern, CG = CG })
CircuitDecor.init({ part = part, trackCf = trackCf })

-- ------------------------------------------------------------------ construction
function MapBuilder.build(index, log)
	log = log or print
	local t0 = os.clock()
	local track = Track.new(index)
	log(("Construction du circuit %d : %s (%s, %d points)"):format(index, track.def.name, track.style, track.N))
	local maps, old = folderFor(index)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Track" .. index
	MapBuilder.setupLook()
	local g = buildGrid(track, log)
	writeTerrain(g, log)
	folder.Parent = maps
	caves(track, folder)
	startLine(track, folder)
	boostPads(track, folder)
	gapRamps(track, folder)
	local trees
	if track.style == "city" then
		neonBarriers(track, folder)
		CircuitDecor.startZone(track, folder)
		trees = buildCity(track, g, folder)
	else
		if track.style == "canyon" then
			trees = DesertDecor.decorate(track, g, folder)
			DesertDecor.kitCliffs(track, g, folder)
		else
			CircuitDecor.markings(track, folder)
			CircuitDecor.guardrails(track, folder)
			CircuitDecor.startZone(track, folder)
			trees = decorate(track, g, folder)
			DesertDecor.prairieCliffs(track, g, folder)
		end
	end
	folder:SetAttribute("Built", true)
	folder:SetAttribute("Version", MapBuilder.VERSION)
	folder:SetAttribute("Name", track.def.name)
	log(("Circuit %d terminé en %.1f s (%d %s)"):format(index, os.clock() - t0, trees, if track.style == "city" then "immeubles" else "arbres"))
	return folder
end

function MapBuilder.buildAll()
	MapBuilder.applyLighting("prairie")
	for _, i in ipairs(Config.ROTATION) do
		MapBuilder.build(i)
	end
	print("Tous les circuits sont construits : enregistrez la place (Ctrl+S) pour les garder.")
end

return MapBuilder
