-- Modèles de voitures construits en pièces (designs originaux, style cartoon Roblox).
-- Repère local : avant = -Z, haut = +Y, origine au sol au centre de la voiture. Dimensions en studs.
local CarModel = {}
CarModel.__index = CarModel

local GLASS = Color3.fromRGB(28, 38, 56)
local DARK = Color3.fromRGB(30, 30, 34)
local TIRE = Color3.fromRGB(26, 26, 28)
local RIM = Color3.fromRGB(200, 204, 210)

-- L longueur, W largeur, clr garde au sol, H hauteur de caisse, r rayon de roue,
-- cab = {longueur, hauteur, largeur, décalage z (+ = vers l'arrière)}, wing = taille d'aileron (0 = aucun)
local DESIGNS = {
	gt = { L = 15.5, W = 7.2, clr = 0.7, H = 2.1, r = 1.5, cab = { 6.2, 2.0, 5.8, 0.9 }, wing = 0.6, nose = 3.0 },
	fusee = { L = 17, W = 7.3, clr = 0.6, H = 1.9, r = 1.5, cab = { 5.2, 1.8, 5.5, 1.6 }, wing = 1.0, nose = 4.0 },
	lutin = { L = 12.4, W = 6.6, clr = 0.8, H = 2.5, r = 1.4, cab = { 6.6, 2.6, 5.9, 0.6 }, wing = 0, nose = 1.8 },
	spectre = { L = 18, W = 8.0, clr = 0.5, H = 1.7, r = 1.6, cab = { 5.0, 1.6, 5.4, 1.0 }, wing = 0.8, nose = 4.4 },
	bloc = { L = 14.2, W = 7.4, clr = 1.4, H = 2.7, r = 1.9, cab = { 8.0, 2.5, 6.6, 1.5 }, wing = 0, nose = 1.2, boxy = true },
	vortex = { L = 17.4, W = 8.0, clr = 0.5, H = 1.6, r = 1.6, cab = { 4.6, 1.5, 5.0, 1.5 }, wing = 1.1, nose = 4.6, fins = true },
}
CarModel.DESIGNS = DESIGNS

local function newPart(model, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

-- ------------------------------------------------------------------ modèles Blender (ReplicatedStorage.CarKit)
-- MeshParts nommées par matériau (tools/blender/car_kit.py) : apparence choisie ici, peinture = couleur de la voiture
local LOOK = {
	peinture = { nil, Enum.Material.SmoothPlastic, 0.1 },
	vitre = { Color3.fromRGB(22, 30, 42), Enum.Material.Glass, 0.15, 0.2 },
	noir = { Color3.fromRGB(20, 20, 22), Enum.Material.SmoothPlastic },
	chrome = { Color3.fromRGB(210, 212, 216), Enum.Material.Metal, 0.3 },
	phare = { Color3.fromRGB(255, 250, 230), Enum.Material.Neon },
	feu = { Color3.fromRGB(255, 30, 30), Enum.Material.Neon },
	pneu = { Color3.fromRGB(24, 24, 26), Enum.Material.SmoothPlastic },
	jante = { Color3.fromRGB(190, 194, 200), Enum.Material.Metal, 0.2 },
	bande = { Color3.fromRGB(240, 240, 240), Enum.Material.SmoothPlastic, 0.1 },
}

local function lookOf(name)
	local n = string.lower(name)
	for key, look in pairs(LOOK) do
		if string.sub(n, 1, #key) == key then
			return look
		end
	end
	return nil
end

-- clone un modèle du kit, mis à l'échelle (scale = facteur) et centré : renvoie {part, cf local} (avant = -Z)
local function kitParts(name, size, byHeight, color)
	local kit = game:GetService("ReplicatedStorage"):FindFirstChild("CarKit")
	local tpl = kit and kit:FindFirstChild(name)
	if not tpl then
		return nil
	end
	local m = tpl:Clone()
	local cf0, ext = m:GetBoundingBox()
	local k = if byHeight then size / ext.Y else size / math.max(ext.X, ext.Z)
	m:ScaleTo(m:GetScale() * k)
	cf0, ext = m:GetBoundingBox()
	-- recentre (bas du modèle à y = 0) et oriente l'avant vers -Z d'après les phares
	local base = CFrame.new(cf0.Position - Vector3.new(0, ext.Y / 2, 0))
	local turn = CFrame.new()
	if ext.X > ext.Z and not byHeight then
		turn = CFrame.Angles(0, math.pi / 2, 0)
	end
	local out = {}
	local lightZ, nLight = 0, 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local cf = turn * base:Inverse() * d.CFrame
			if string.sub(string.lower(d.Name), 1, 5) == "phare" then
				lightZ += cf.Position.Z
				nLight += 1
			end
			local look = lookOf(d.Name)
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if look then
				d.Color = look[1] or color
				if look == LOOK.bande and color.R + color.G + color.B > 2.2 then
					d.Color = Color3.fromRGB(30, 30, 34) -- bandes sombres sur une voiture claire
				end
				d.Material = look[2]
				d.MaterialVariant = if look == LOOK.peinture then "TC_peinture" else "" -- vernis à paillettes (tools/textures_studio.lua)
				d.Reflectance = look[3] or 0
				d.Transparency = look[4] or 0
			end
			table.insert(out, { d, cf })
		end
	end
	if nLight > 0 and lightZ / nLight > 0 then
		for _, e in ipairs(out) do
			e[2] = CFrame.Angles(0, math.pi, 0) * e[2]
		end
	end
	return out, m
end

-- body : clé de DESIGNS ; color : Color3 ; label : nom affiché au-dessus (nil = aucun)
function CarModel.new(body, color, label, parent)
	local d = DESIGNS[body] or DESIGNS.gt
	local self = setmetatable({}, CarModel)
	local model = Instance.new("Model")
	model.Name = "Car_" .. (label or "joueur")
	self.model = model
	self.parts = {}
	self.wheels = {}
	self.spin = 0
	local accent = Color3.new(1, 1, 1):Lerp(color, 0.15)
	if color.R + color.G + color.B > 2.4 then
		accent = Color3.fromRGB(30, 30, 34)
	end

	local function add(name, size, cf, col, mat, shape)
		local p = newPart(model, name, size, cf, col, mat, shape)
		table.insert(self.parts, { p, cf })
		return p
	end

	local L, W, clr, H, r = d.L, d.W, d.clr, d.H, d.r
	local yBody = clr + r * 0.55 + H / 2
	local bodyLen = L - d.nose
	local cl, ch, cw, cz = d.cab[1], d.cab[2], d.cab[3], d.cab[4]
	local yCab = yBody + H / 2 + ch / 2
	local front = -L / 2
	local back = bodyLen / 2 + d.nose / 2
	local wx = W / 2 - 0.35
	local wzF = front + d.nose * 0.75 + r * 0.6
	local wzR = back - r * 1.3
	local meshBody = kitParts("Car_" .. body, L, false, color)
	if meshBody then
		-- carrosserie Blender : le bas du modèle Blender est à la garde au sol + 0,25
		for _, e in ipairs(meshBody) do
			e[1].Parent = model
			table.insert(self.parts, { e[1], CFrame.new(0, clr + 0.25, 0) * e[2] })
		end
		for _, w in ipairs({ { -wx, wzF, true }, { wx, wzF, true }, { -wx, wzR, false }, { wx, wzR, false } }) do
			local wheel = kitParts("Roue", r * 2, true, color)
			for _, e in ipairs(wheel or {}) do
				e[1].Parent = model
				-- partie de roue : décalage par rapport au centre de la roue (rayon r au-dessus du sol)
				table.insert(self.wheels, { e[1], CFrame.new(w[1], r, w[2]), w[3], CFrame.new(0, -r, 0) * e[2] })
			end
		end
	else
	-- caisse principale
	add("Body", Vector3.new(W, H, bodyLen), CFrame.new(0, yBody, d.nose / 2), color, Enum.Material.SmoothPlastic)
	-- capot / nez incliné vers l'avant
	local noseAng = if d.boxy then 0.05 else 0.16
	add("Nose", Vector3.new(W * 0.96, H * 0.72, d.nose + 0.4),
		CFrame.new(0, yBody - H * 0.12, -bodyLen / 2 + d.nose / 2 - d.nose / 2 - 0.1) * CFrame.Angles(-noseAng, 0, 0), color)
	-- bas de caisse sombre et bandes
	add("Skirt", Vector3.new(W + 0.12, 0.5, L * 0.8), CFrame.new(0, yBody - H / 2 + 0.2, 0.3), DARK)
	add("Stripe", Vector3.new(1.0, 0.06, L * 0.92), CFrame.new(0, yBody + H / 2 + 0.02, 0), accent, Enum.Material.SmoothPlastic)
	-- habitacle : vitres sombres + toit couleur caisse
	add("Cabin", Vector3.new(cw, ch, cl), CFrame.new(0, yCab, cz), GLASS, Enum.Material.Glass)
	add("Roof", Vector3.new(cw - 0.2, 0.3, cl * 0.72), CFrame.new(0, yCab + ch / 2 + 0.1, cz + cl * 0.06), color)
	if not d.boxy then
		-- pare-brise incliné et lunette arrière
		local wsLen = ch / math.sin(0.55)
		add("Windshield", Vector3.new(cw - 0.1, 0.25, wsLen * 0.9),
			CFrame.new(0, yCab - 0.05, cz - cl / 2 - wsLen * 0.3) * CFrame.Angles(0.55, 0, 0), GLASS, Enum.Material.Glass)
		add("RearGlass", Vector3.new(cw - 0.2, 0.25, wsLen * 0.8),
			CFrame.new(0, yCab - 0.1, cz + cl / 2 + wsLen * 0.25) * CFrame.Angles(-0.65, 0, 0), GLASS, Enum.Material.Glass)
	end
	-- phares (néon) et feux arrière
	for _, s in ipairs({ -1, 1 }) do
		add("Headlight", Vector3.new(1.3, 0.45, 0.3), CFrame.new(s * (W / 2 - 1.0), yBody - H * 0.05, front + 0.35), Color3.fromRGB(255, 250, 225), Enum.Material.Neon)
		add("Taillight", Vector3.new(1.6, 0.4, 0.2), CFrame.new(s * (W / 2 - 1.1), yBody + H * 0.2, back + 0.05), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
		add("Mirror", Vector3.new(0.7, 0.4, 0.4), CFrame.new(s * (cw / 2 + 0.35), yCab - ch * 0.2, cz - cl / 2 + 0.4), color)
	end
	add("Grille", Vector3.new(W * 0.5, 0.5, 0.2), CFrame.new(0, yBody - H * 0.25, front + 0.3), DARK)
	-- aileron
	if d.wing > 0 then
		local wy = yBody + H / 2 + 0.5 + d.wing
		for _, s in ipairs({ -1, 1 }) do
			add("WingStrut", Vector3.new(0.3, d.wing + 0.6, 0.6), CFrame.new(s * W * 0.3, wy - d.wing / 2 - 0.2, back - 1.0), DARK)
		end
		add("Wing", Vector3.new(W * 0.95, 0.25, 1.6), CFrame.new(0, wy + 0.2, back - 0.9) * CFrame.Angles(0.08, 0, 0), color)
		add("WingEnd", Vector3.new(0.2, 0.8, 1.7), CFrame.new(W * 0.48, wy + 0.2, back - 0.9), accent)
		add("WingEnd", Vector3.new(0.2, 0.8, 1.7), CFrame.new(-W * 0.48, wy + 0.2, back - 0.9), accent)
	end
	if d.fins then
		for _, s in ipairs({ -1, 1 }) do
			add("Fin", Vector3.new(0.25, 1.0, 3.2), CFrame.new(s * (W / 2 - 0.4), yBody + H / 2 + 0.4, back - 2.6) * CFrame.Angles(-0.25, 0, 0), accent)
			add("Intake", Vector3.new(0.3, H * 0.6, 2.2), CFrame.new(s * (W / 2 + 0.05), yBody, 1.2), DARK)
		end
	end
	if d.boxy then
		add("RoofRack", Vector3.new(cw * 0.8, 0.25, cl * 0.6), CFrame.new(0, yCab + ch / 2 + 0.45, cz), DARK)
		add("Bumper", Vector3.new(W + 0.3, 0.8, 0.6), CFrame.new(0, clr + r * 0.6, front - 0.1), DARK)
	end
	-- roues (cylindres : axe X) avec jantes
	for _, w in ipairs({ { -wx, wzF, true }, { wx, wzF, true }, { -wx, wzR, false }, { wx, wzR, false } }) do
		local cf = CFrame.new(w[1], r, w[2])
		local tire = newPart(model, "Wheel", Vector3.new(1.3, r * 2, r * 2), cf, TIRE, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		local rim = newPart(model, "Rim", Vector3.new(1.36, r * 1.15, r * 1.15), cf, RIM, Enum.Material.Metal, Enum.PartType.Cylinder)
		table.insert(self.wheels, { tire, cf, w[3] })
		table.insert(self.wheels, { rim, cf, w[3] })
	end
	end -- fin des voitures en pièces (sans CarKit)
	-- bouclier (visible seulement quand actif)
	local sh = newPart(model, "Shield", Vector3.new(L * 1.15, L * 1.15, L * 1.15), CFrame.new(0, yBody, 0), Color3.fromRGB(80, 200, 255), Enum.Material.ForceField, Enum.PartType.Ball)
	sh.Transparency = 1
	sh.CastShadow = false
	table.insert(self.parts, { sh, CFrame.new(0, yBody, 0) })
	self.shield = sh
	-- flamme de nitro / turbo
	local fl = newPart(model, "Flame", Vector3.new(1.2, 1.2, 3), CFrame.new(0, yBody - 0.2, back + 1.6), Color3.fromRGB(80, 170, 255), Enum.Material.Neon)
	fl.Transparency = 1
	fl.CastShadow = false
	table.insert(self.parts, { fl, CFrame.new(0, yBody - 0.2, back + 1.6) })
	self.flame = fl

	local root = newPart(model, "Root", Vector3.new(1, 1, 1), CFrame.new(), DARK)
	root.Transparency = 1
	model.PrimaryPart = root
	if label then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(160, 34)
		bb.StudsOffset = Vector3.new(0, yCab + 4, 0)
		bb.AlwaysOnTop = false
		bb.MaxDistance = 400
		bb.Adornee = root
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = label
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeTransparency = 0.3
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.Parent = bb
		bb.Parent = root
	end
	self.root = root
	self.height = yCab + ch / 2
	self.length = L
	model.Parent = parent
	-- listes pour BulkMoveTo
	self._list = {}
	self._cfs = {}
	for _, e in ipairs(self.parts) do
		table.insert(self._list, e[1])
	end
	for _, e in ipairs(self.wheels) do
		table.insert(self._list, e[1])
	end
	table.insert(self._list, root)
	return self
end

-- cf : CFrame du centre de la voiture au sol ; steer -1..1 ; speed (studs/s) pour faire tourner les roues
function CarModel:update(cf, steer, speed, dt, fx)
	self.spin = (self.spin + speed * dt / 1.5) % (math.pi * 2)
	local cfs = self._cfs
	local n = 0
	for _, e in ipairs(self.parts) do
		n += 1
		cfs[n] = cf * e[2]
	end
	local steerRot = CFrame.Angles(0, -steer * 0.45, 0)
	local spinRot = CFrame.Angles(-self.spin, 0, 0)
	local none = CFrame.identity
	for _, e in ipairs(self.wheels) do
		n += 1
		if e[3] then
			cfs[n] = cf * e[2] * steerRot * spinRot * (e[4] or none)
		else
			cfs[n] = cf * e[2] * spinRot * (e[4] or none)
		end
	end
	n += 1
	cfs[n] = cf
	workspace:BulkMoveTo(self._list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	if fx then
		self.shield.Transparency = if fx.shield then 0.35 else 1
		local fire = fx.nitro or fx.boost
		self.flame.Transparency = if fire then 0.15 + math.random() * 0.3 else 1
		self.flame.Color = if fx.boost then Color3.fromRGB(255, 150, 40) else Color3.fromRGB(80, 170, 255)
	end
end

function CarModel:destroy()
	self.model:Destroy()
end

return CarModel
