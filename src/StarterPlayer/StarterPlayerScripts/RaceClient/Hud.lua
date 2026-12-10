-- Interface de course (verre fumé, typographie Gotham, compte-tours circulaire) : position, tours, chrono, compteur, nitro, bonus avec roulette,
-- mini-carte, classement en direct, messages, salle d'attente avec choix de voiture, résultats,
-- boutons tactiles sur mobile.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Config = require(ReplicatedStorage:WaitForChild("TurboCircuit"):WaitForChild("Config"))
local CarModel = require(ReplicatedStorage:WaitForChild("TurboCircuit"):WaitForChild("CarModel"))

local Hud = {}
Hud.__index = Hud

local FONT = Enum.Font.GothamBlack
local FONT2 = Enum.Font.GothamBold
local YELLOW = Color3.fromRGB(255, 206, 64)
local ORANGE = Color3.fromRGB(255, 128, 44)
local BLUE = Color3.fromRGB(64, 196, 255)
local PANEL = Color3.fromRGB(10, 12, 18)
local TICKS = 28 -- graduations du compte-tours
local GAUGE_MAX = 260 -- km/h en bout de cadran

Hud.ICONS = { nitro = "💨", boost = "⚡", shield = "🛡️", oil = "🛢️", missile = "🚀", mine = "💣" }
local DRIFT_TXT = { "MINI-TURBO", "SUPER TURBO !", "ULTRA TURBO !!" }
local DRIFT_COL = { BLUE, ORANGE, Color3.fromRGB(200, 90, 255) }

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = o
end

local function stroke(o, th, col)
	local s = Instance.new("UIStroke")
	s.Thickness = th or 2
	s.Color = col or Color3.new(0, 0, 0)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = o
	return s
end

local function frame(parent, size, pos, color, transp, anchor)
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = color or PANEL
	f.BackgroundTransparency = transp or 0.25
	f.BorderSizePixel = 0
	if anchor then
		f.AnchorPoint = anchor
	end
	if (transp or 0.25) > 0.05 and (transp or 0.25) < 0.9 then
		-- panneau en verre fumé : liseré clair très discret
		local s = Instance.new("UIStroke")
		s.Color = Color3.new(1, 1, 1)
		s.Transparency = 0.86
		s.Thickness = 1
		s.Parent = f
	end
	f.Parent = parent
	return f
end

local function label(parent, text, size, pos, textSize, color, font, align)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Text = text
	t.TextSize = textSize or 24
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.Font = font or FONT
	t.TextStrokeTransparency = 0.55
	t.TextXAlignment = align or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end

local function ordinal(n)
	return if n == 1 then "1er" else (n .. "e")
end
Hud.ordinal = ordinal

local function fmt(t)
	if not t or t < 0 then
		return "0:00.00"
	end
	return ("%d:%05.2f"):format(math.floor(t / 60), t % 60)
end
Hud.fmt = fmt

function Hud.new(playerGui)
	local self = setmetatable({}, Hud)
	local gui = Instance.new("ScreenGui")
	gui.Name = "TurboHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false -- sous la barre de Roblox : la carte de position ne passe plus sous ses boutons
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self.gui = gui
	-- interface dessinée pour 1280 x 720 : réduite sur les petits écrans (téléphones) pour ne jamais déborder
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function rescale()
		local v = workspace.CurrentCamera.ViewportSize
		uiScale.Scale = math.min(1, v.X / 1280, v.Y / 720)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()
	self.touch = { left = false, right = false, brake = false, drift = false, nitro = false }
	self.mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	-- ---------------------------------------------------- course
	local race = Instance.new("Frame")
	race.BackgroundTransparency = 1
	race.Size = UDim2.fromScale(1, 1)
	race.Visible = false
	race.Parent = gui
	self.race = race

	local posBox = frame(race, UDim2.fromOffset(190, 120), UDim2.fromOffset(24, 24), PANEL, 0.3)
	corner(posBox, 18)
	self.posTxt = label(posBox, "1er", UDim2.new(1, 0, 0, 70), UDim2.fromOffset(0, 4), 64, YELLOW)
	self.posOf = label(posBox, "/ 6", UDim2.new(1, -16, 0, 24), UDim2.fromOffset(0, 70), 22, Color3.fromRGB(200, 205, 220), FONT2, Enum.TextXAlignment.Right)
	self.lapTxt = label(posBox, "Tour 1/3", UDim2.new(1, -16, 0, 24), UDim2.fromOffset(16, 70), 22, Color3.new(1, 1, 1), FONT, Enum.TextXAlignment.Left)
	self.timeTxt = label(race, "0:00.00", UDim2.fromOffset(190, 30), UDim2.fromOffset(24, 150), 26, Color3.new(1, 1, 1), FONT)
	self.timeTxt.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel

	-- classement en direct
	local board = frame(race, UDim2.fromOffset(190, 8 * 26 + 12), UDim2.fromOffset(24, 190), PANEL, 0.55)
	corner(board, 12)
	self.boardRows = {}
	for i = 1, 8 do
		local row = label(board, "", UDim2.new(1, -12, 0, 24), UDim2.fromOffset(6, 6 + (i - 1) * 26), 17, Color3.new(1, 1, 1), FONT2, Enum.TextXAlignment.Left)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BackgroundTransparency = 0.94
		row.TextStrokeTransparency = 1
		corner(row, 6)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.Parent = row
		self.boardRows[i] = row
	end
	self.board = board

	-- bonus
	local item = frame(race, UDim2.fromOffset(110, 110), UDim2.new(1, -24, 0, 24), PANEL, 0.3, Vector2.new(1, 0))
	corner(item, 22)
	self.itemStroke = stroke(item, 4, YELLOW)
	self.itemTxt = label(item, "", UDim2.fromScale(1, 1), UDim2.new(), 60, Color3.new(1, 1, 1), FONT)
	self.itemKey = label(item, if self.mobile then "" else "E", UDim2.fromOffset(30, 24), UDim2.new(1, -30, 1, -26), 18, Color3.fromRGB(200, 205, 220), FONT2)
	self.itemName = label(race, "", UDim2.fromOffset(200, 24), UDim2.new(1, -24, 0, 140), 20, YELLOW, FONT, Enum.TextXAlignment.Right)
	self.itemName.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel
	self.itemName.AnchorPoint = Vector2.new(1, 0)

	-- compteur : cadran rond, couronne de graduations qui s'allument avec la vitesse
	local speed = frame(race, UDim2.fromOffset(230, 230), UDim2.new(1, -24, 1, -24), PANEL, 0.35, Vector2.new(1, 1))
	corner(speed, 115)
	self.ticks = {}
	for k = 0, TICKS - 1 do
		local a = math.rad(135 + 270 * k / (TICKS - 1)) -- de bas-gauche à bas-droite par le haut
		local t = frame(speed, UDim2.fromOffset(4, if k % 4 == 0 then 16 else 10), UDim2.new(0.5, math.cos(a) * 96, 0.5, math.sin(a) * 96), Color3.fromRGB(70, 74, 86), 0, Vector2.new(0.5, 0.5))
		t.Rotation = math.deg(a) + 90
		corner(t, 2)
		self.ticks[k + 1] = t
	end
	self.speedTxt = label(speed, "0", UDim2.new(1, 0, 0, 70), UDim2.new(0, 0, 0.5, -46), 66, Color3.new(1, 1, 1), FONT)
	self.speedTxt.TextStrokeTransparency = 1
	label(speed, "KM/H", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0.5, 20), 14, Color3.fromRGB(160, 168, 185), FONT2)
	local gearBox = frame(speed, UDim2.fromOffset(38, 38), UDim2.new(0.5, 0, 0, 26), Color3.fromRGB(28, 32, 42), 0.1, Vector2.new(0.5, 0))
	corner(gearBox, 19)
	self.gearTxt = label(gearBox, "1", UDim2.fromScale(1, 1), UDim2.new(), 24, YELLOW, FONT)
	local nb = frame(speed, UDim2.fromOffset(120, 8), UDim2.new(0.5, 0, 1, -50), Color3.fromRGB(28, 32, 42), 0, Vector2.new(0.5, 0))
	corner(nb, 4)
	self.nitroBar = frame(nb, UDim2.fromScale(0.4, 1), UDim2.new(), BLUE, 0)
	corner(self.nitroBar, 4)
	label(speed, if self.mobile then "NITRO" else "NITRO · MAJ", UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -38), 11, Color3.fromRGB(150, 158, 175), FONT2)

	self.driftTxt = label(race, "", UDim2.fromOffset(400, 40), UDim2.new(0.5, 0, 1, -150), 34, BLUE, FONT)
	self.driftTxt.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel
	self.driftTxt.AnchorPoint = Vector2.new(0.5, 0)

	-- mini-carte
	local map = frame(race, UDim2.fromOffset(220, 220), UDim2.new(0, 24, 1, -24), PANEL, 0.45, Vector2.new(0, 1))
	corner(map, 18)
	self.map = map
	self.mapDots = {}

	-- messages
	self.flashTxt = label(gui, "", UDim2.fromOffset(900, 70), UDim2.new(0.5, 0, 0.24, 0), 54, Color3.new(1, 1, 1), FONT)
	self.flashTxt.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel
	self.flashTxt.AnchorPoint = Vector2.new(0.5, 0.5)
	self.flashTxt.TextStrokeTransparency = 0.2
	self.flashT = 0
	self.bigTxt = label(gui, "", UDim2.fromOffset(600, 200), UDim2.new(0.5, 0, 0.42, 0), 150, YELLOW, FONT)
	self.bigTxt.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel
	self.bigTxt.AnchorPoint = Vector2.new(0.5, 0.5)
	self.bigTxt.TextStrokeTransparency = 0.1
	self.hintTxt = label(gui, "", UDim2.fromOffset(900, 30), UDim2.new(0.5, 0, 1, -40), 20, Color3.new(1, 1, 1), FONT2)
	self.hintTxt.TextStrokeTransparency = 0 -- sans panneau derrière : contour plein pour rester lisible sur le ciel
	self.hintTxt.AnchorPoint = Vector2.new(0.5, 1)

	-- ---------------------------------------------------- salle d'attente
	local lobby = frame(gui, UDim2.fromOffset(760, 410), UDim2.new(0.5, 0, 1, -30), PANEL, 0.2, Vector2.new(0.5, 1))
	corner(lobby, 24)
	stroke(lobby, 1, Color3.fromRGB(70, 74, 90))
	lobby.Visible = false
	-- garage : la voiture choisie en 3D (modèle Blender), caméra qui tourne autour
	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromOffset(480, 230)
	vp.Position = UDim2.new(0.5, 0, 0, -6)
	vp.AnchorPoint = Vector2.new(0.5, 1)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(150, 150, 160)
	vp.LightColor = Color3.fromRGB(255, 246, 232)
	vp.LightDirection = Vector3.new(-1, -1.2, -0.6)
	vp.Parent = lobby
	self.vpWorld = Instance.new("WorldModel")
	self.vpWorld.Parent = vp
	self.vpCam = Instance.new("Camera")
	self.vpCam.FieldOfView = 30
	self.vpCam.Parent = vp
	vp.CurrentCamera = self.vpCam
	self.vpAngle = 0
	self.lobby = lobby
	label(lobby, "TURBO CIRCUIT", UDim2.new(1, 0, 0, 56), UDim2.fromOffset(0, 10), 50, YELLOW, FONT)
	self.lobbyInfo = label(lobby, "", UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 66), 24, Color3.new(1, 1, 1), FONT2)
	label(lobby, if self.mobile then "Choisis ta voiture" else "Choisis ta voiture  (flèches ← →)", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 104), 20, Color3.fromRGB(200, 205, 220), FONT2)
	self.carButtons = {}
	local n = #Config.CARS
	for i, car in ipairs(Config.CARS) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(110, 130)
		b.Position = UDim2.new(0.5, (i - (n + 1) / 2) * 120, 0, 140)
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.BackgroundColor3 = Color3.fromRGB(24, 27, 36)
		b.Text = ""
		b.AutoButtonColor = true
		b.Parent = lobby
		corner(b, 16)
		local st = stroke(b, 0, YELLOW)
		local stripe = frame(b, UDim2.new(1, -16, 0, 5), UDim2.fromOffset(8, 6), Config.color(car.color), 0)
		corner(stripe, 3)
		label(b, car.name, UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 14), 17, Color3.new(1, 1, 1), FONT)
		-- barres de caractéristiques (bornes : voitures les plus faibles / les plus fortes du jeu)
		for k, sv in ipairs({ { "VIT", (car.max * Config.KMH - 180) / 90 }, { "ACC", (car.accel - 300) / 160 }, { "MAN", (car.handling - 2.3) / 0.9 } }) do
			local y = 50 + (k - 1) * 24
			label(b, sv[1], UDim2.fromOffset(34, 14), UDim2.fromOffset(8, y), 11, Color3.fromRGB(150, 158, 175), FONT2, Enum.TextXAlignment.Left)
			local bg = frame(b, UDim2.new(1, -54, 0, 6), UDim2.fromOffset(44, y + 4), Color3.fromRGB(44, 48, 60), 0)
			corner(bg, 3)
			local fill = frame(bg, UDim2.fromScale(math.clamp(sv[2], 0.08, 1), 1), UDim2.new(), BLUE, 0)
			corner(fill, 3)
		end
		-- voile « verrouillée » avec le prix
		local lock = frame(b, UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(16, 18, 26), 0.08)
		corner(lock, 16)
		local lockTxt = label(lock, "", UDim2.new(1, -8, 1, 0), UDim2.fromOffset(4, 0), 18, YELLOW, FONT)
		lock.Visible = (Config.CAR_PRICE[i] or 0) > 0
		lockTxt.Text = ("%d\npièces\n(acheter)"):format(Config.CAR_PRICE[i] or 0)
		lockTxt.TextWrapped = true
		lockTxt.Position = UDim2.fromOffset(4, 20)
		lockTxt.Size = UDim2.new(1, -8, 1, -20)
		label(lock, car.name, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 8), 22, Color3.new(1, 1, 1), FONT)
		b.MouseButton1Click:Connect(function()
			if lock.Visible then
				if self.onBuyCar then
					self.onBuyCar(i)
				end
				return
			end
			if self.onCarPick then
				self.onCarPick(i)
			end
			self:selectCar(i)
		end)
		self.carButtons[i] = { button = b, stroke = st, lock = lock, stripe = stripe }
	end
	-- clavier : flèches gauche / droite pour passer d'une voiture possédée à l'autre
	-- pas de test « processed » : les contrôles par défaut de Roblox réservent déjà les flèches
	UserInputService.InputBegan:Connect(function(io)
		local dir = ({ [Enum.KeyCode.Left] = -1, [Enum.KeyCode.Right] = 1 })[io.KeyCode]
		if not dir or not lobby.Visible or UserInputService:GetFocusedTextBox() then
			return
		end
		local i = self.selected or 1
		for _ = 1, n do
			i = (i - 1 + dir) % n + 1
			if not self.carButtons[i].lock.Visible then
				if self.onCarPick then
					self.onCarPick(i)
				end
				self:selectCar(i)
				return
			end
		end
	end)

	-- progression : niveau, XP, pièces, passe, caisses, peinture
	self.lvlTxt = label(lobby, "Niveau 1", UDim2.fromOffset(120, 24), UDim2.fromOffset(30, 280), 22, YELLOW, FONT, Enum.TextXAlignment.Left)
	local xpBg = frame(lobby, UDim2.fromOffset(390, 18), UDim2.fromOffset(160, 283), Color3.fromRGB(10, 12, 20), 0.2)
	corner(xpBg, 9)
	self.xpBar = frame(xpBg, UDim2.fromScale(0, 1), UDim2.new(), Color3.fromRGB(110, 230, 90), 0)
	corner(self.xpBar, 9)
	self.xpTxt = label(xpBg, "", UDim2.fromScale(1, 1), UDim2.new(), 14, Color3.new(1, 1, 1), FONT2)
	self.coinTxt = label(lobby, "0 pièces", UDim2.fromOffset(170, 24), UDim2.fromOffset(560, 280), 22, YELLOW, FONT, Enum.TextXAlignment.Right)
	self.passTxt = label(lobby, "", UDim2.new(1, -40, 0, 20), UDim2.fromOffset(20, 308), 16, Color3.fromRGB(200, 205, 220), FONT2)
	local function button(text, x, w, color)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(w, 52)
		b.Position = UDim2.fromOffset(x, 338)
		b.BackgroundColor3 = color
		b.Text = text
		b.TextSize = 17
		b.TextWrapped = true
		b.Font = FONT
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = lobby
		corner(b, 12)
		return b
	end
	self.buyCrateBtn = button(("Acheter une caisse\n%d pièces"):format(Config.CRATE_PRICE), 30, 165, Color3.fromRGB(200, 120, 30))
	self.openCrateBtn = button("Ouvrir une caisse (0)", 205, 165, Color3.fromRGB(150, 70, 200))
	self.paintBtn = button("Peinture : origine", 380, 200, Color3.fromRGB(40, 120, 200))
	self.statsTxt = label(lobby, "", UDim2.fromOffset(140, 52), UDim2.fromOffset(590, 338), 16, Color3.fromRGB(200, 205, 220), FONT2, Enum.TextXAlignment.Right)
	self.buyCrateBtn.Activated:Connect(function()
		if self.onShop then
			self.onShop({ t = "buyCrate" })
		end
	end)
	self.openCrateBtn.Activated:Connect(function()
		if self.onShop then
			self.onShop({ t = "openCrate" })
		end
	end)
	self.paintBtn.Activated:Connect(function()
		-- peinture suivante parmi celles possédées
		local prof = self.profile
		if not prof or not self.onShop then
			return
		end
		local owned = {}
		for _, id in ipairs(prof.paints) do
			owned[id] = true
		end
		local list = {}
		for _, pt in ipairs(Config.PAINTS) do
			if owned[pt.id] then
				table.insert(list, pt.id)
			end
		end
		local cur = table.find(list, prof.paint) or 1
		self.onShop({ t = "paint", id = list[cur % #list + 1] })
	end)
	self.toastQ = {}

	-- ---------------------------------------------------- résultats
	local res = frame(gui, UDim2.fromOffset(560, 470), UDim2.fromScale(0.5, 0.5), PANEL, 0.12, Vector2.new(0.5, 0.5))
	corner(res, 24)
	stroke(res, 1, Color3.fromRGB(70, 74, 90))
	res.Visible = false
	self.results = res
	label(res, "RÉSULTATS", UDim2.new(1, 0, 0, 60), UDim2.fromOffset(0, 12), 48, YELLOW, FONT)
	self.resRows = {}
	for i = 1, 8 do
		local row = frame(res, UDim2.new(1, -60, 0, 40), UDim2.fromOffset(30, 80 + (i - 1) * 44), Color3.fromRGB(255, 255, 255), 0.92)
		corner(row, 10)
		local a = label(row, "", UDim2.fromOffset(60, 40), UDim2.fromOffset(8, 0), 26, YELLOW, FONT, Enum.TextXAlignment.Left)
		local b = label(row, "", UDim2.new(1, -260, 1, 0), UDim2.fromOffset(70, 0), 24, Color3.new(1, 1, 1), FONT, Enum.TextXAlignment.Left)
		local c = label(row, "", UDim2.fromOffset(170, 40), UDim2.new(1, -180, 0, 0), 22, Color3.fromRGB(210, 215, 230), FONT2, Enum.TextXAlignment.Right)
		self.resRows[i] = { row = row, place = a, name = b, time = c }
	end
	self.resNext = label(res, "", UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 1, -40), 20, Color3.fromRGB(200, 205, 220), FONT2)

	if self.mobile then
		self:_touchButtons()
	end
	return self
end

function Hud:_touchButtons()
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = self.race
	local function btn(text, pos, size, key)
		local b = Instance.new("TextButton")
		b.Size = size
		b.Position = pos
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BackgroundColor3 = PANEL
		b.BackgroundTransparency = 0.35
		b.Text = text
		b.TextSize = 30
		b.Font = FONT
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = holder
		corner(b, 40)
		if key == "item" then
			b.Activated:Connect(function()
				if self.onItem then
					self.onItem()
				end
			end)
		else
			b.InputBegan:Connect(function(io)
				if io.UserInputType == Enum.UserInputType.Touch then
					self.touch[key] = true
				end
			end)
			b.InputEnded:Connect(function(io)
				if io.UserInputType == Enum.UserInputType.Touch then
					self.touch[key] = false
				end
			end)
		end
	end
	btn("◀", UDim2.new(0, 90, 1, -110), UDim2.fromOffset(110, 110), "left")
	btn("▶", UDim2.new(0, 215, 1, -110), UDim2.fromOffset(110, 110), "right")
	btn("FREIN", UDim2.new(1, -330, 1, -90), UDim2.fromOffset(100, 80), "brake")
	btn("DRIFT", UDim2.new(1, -200, 1, -110), UDim2.fromOffset(120, 110), "drift")
	btn("NITRO", UDim2.new(1, -90, 1, -230), UDim2.fromOffset(100, 90), "nitro")
	btn("BONUS", UDim2.new(1, -210, 1, -240), UDim2.fromOffset(100, 90), "item")
	self.map.Visible = false
end

function Hud:mode(m)
	self.race.Visible = m == "race" or m == "spectate"
	self.lobby.Visible = m == "lobby"
	-- manette : sélection posée sur la voiture courante (A pour valider, croix pour les autres boutons)
	if m == "lobby" and UserInputService.GamepadEnabled and self.carButtons[self.selected or 1] then
		GuiService.SelectedObject = self.carButtons[self.selected or 1].button
	elseif m ~= "lobby" and GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(self.lobby) then
		GuiService.SelectedObject = nil
	end
	self.results.Visible = m == "results"
	if m ~= "race" then
		self.driftTxt.Text = ""
	end
end

function Hud:setProfile(d)
	self.profile = d
	self.lvlTxt.Text = ("Niveau %d"):format(d.level)
	self.xpBar.Size = UDim2.fromScale(math.clamp(d.xp / d.need, 0, 1), 1)
	self.xpTxt.Text = ("%d / %d XP"):format(d.xp, d.need)
	self.coinTxt.Text = ("%d pièces"):format(d.coins)
	local nextLvl = nil
	for l = d.level + 1, Config.PASS_MAX do
		if Config.PASS[l] then
			nextLvl = l
			break
		end
	end
	self.passTxt.Text = if nextLvl
		then ("Passe de course · niveau %d : %s"):format(nextLvl, Config.rewardText(Config.PASS[nextLvl]))
		else "Passe de course terminé !"
	if not d.saved then
		self.passTxt.Text ..= "   (progression non sauvegardée)"
	end
	self.openCrateBtn.Text = ("Ouvrir une caisse (%d)"):format(d.crates)
	self.openCrateBtn.AutoButtonColor = d.crates > 0
	self.openCrateBtn.BackgroundTransparency = if d.crates > 0 then 0 else 0.5
	local pt = Config.paintById(d.paint)
	self.paintBtn.Text = "Peinture : " .. (if pt then pt.name else "?") .. ("\n%d/%d · changer"):format(#d.paints, #Config.PAINTS)
	self.paintBtn.BackgroundColor3 = if pt and pt.color then Config.color(pt.color) else Color3.fromRGB(40, 120, 200)
	self.statsTxt.Text = ("%d courses\n%d victoires"):format(d.races, d.wins)
	local owned = {}
	for _, c in ipairs(d.cars) do
		owned[c] = true
	end
	for i, b in ipairs(self.carButtons) do
		b.lock.Visible = not owned[i]
		b.stripe.BackgroundColor3 = if pt and pt.color and owned[i] then Config.color(pt.color) else Config.color(Config.CARS[i].color)
	end
end

function Hud:toast(text, color)
	table.insert(self.toastQ, { text, color or YELLOW })
end

function Hud:selectCar(i)
	self.selected = i
	for k, b in ipairs(self.carButtons) do
		b.stroke.Thickness = if k == i then 3 else 0
	end
	-- voiture du garage : modèle 3D posé une fois (CFrames directes), la caméra tourne dans tickFlash
	self.vpWorld:ClearAllChildren()
	local car = Config.CARS[i]
	local pt = self.profile and Config.paintById(self.profile.paint)
	local m = CarModel.new(car.body, if pt and pt.color then Config.color(pt.color) else Config.color(car.color), nil, self.vpWorld)
	for _, e in ipairs(m.parts) do
		e[1].CFrame = e[2]
	end
	for _, e in ipairs(m.wheels) do
		e[1].CFrame = e[2] * (e[4] or CFrame.identity)
	end
	m.shield.Transparency = 1
	m.flame.Transparency = 1
	self.vpDist = m.length * 2.4
end

function Hud:setLobby(text)
	self.lobbyInfo.Text = text
end

function Hud:hint(text)
	self.hintTxt.Text = text or ""
end

function Hud:flash(text, color, dur)
	self.flashTxt.Text = text
	self.flashTxt.TextColor3 = color or Color3.new(1, 1, 1)
	self.flashT = dur or 1.6
	self.flashTxt.TextTransparency = 0
	self.flashTxt.TextStrokeTransparency = 0.2
	self.flashTxt.Size = UDim2.fromOffset(900, 90)
	TweenService:Create(self.flashTxt, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(900, 70) }):Play()
end

function Hud:big(text, color)
	self.bigTxt.Text = text
	self.bigTxt.TextColor3 = color or YELLOW
	self.bigTxt.TextSize = 190
	TweenService:Create(self.bigTxt, TweenInfo.new(0.35, Enum.EasingStyle.Back), { TextSize = 150 }):Play()
end

-- Mini-carte : tracé du circuit en points
function Hud:setupRace(track)
	for _, d in ipairs(self.mapDots) do
		d:Destroy()
	end
	self.mapDots = {}
	for _, c in ipairs(self.map:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local w = math.max(track.maxx - track.minx, track.maxy - track.miny)
	self.mapScale = 190 / w
	self.mapOx = (track.minx + track.maxx) / 2
	self.mapOy = (track.miny + track.maxy) / 2
	self.mapTrack = track
	for i = 0, track.N - 1, 6 do
		local x, y = self:_mapPos(track.px[i], track.py[i])
		local d = frame(self.map, UDim2.fromOffset(5, 5), UDim2.fromOffset(x - 2, y - 2), Color3.fromRGB(235, 225, 200), 0.1)
		corner(d, 3)
	end
	for _, b in ipairs(track.branches) do
		for k = 0, b.n - 1, 6 do
			local x, y = self:_mapPos(b.px[k], b.py[k])
			local d = frame(self.map, UDim2.fromOffset(4, 4), UDim2.fromOffset(x - 2, y - 2), Color3.fromRGB(170, 230, 140), 0.2)
			corner(d, 3)
		end
	end
end

function Hud:_mapPos(x, y)
	return 110 + (x - self.mapOx) * self.mapScale, 110 + (y - self.mapOy) * self.mapScale
end

-- cars = {{x, y, color, me}}
function Hud:mapCars(cars)
	for i, c in ipairs(cars) do
		local d = self.mapDots[i]
		if not d then
			d = frame(self.map, UDim2.fromOffset(12, 12), UDim2.new(), Color3.new(1, 1, 1), 0)
			d.ZIndex = 3
			corner(d, 6)
			stroke(d, 2, Color3.new(0, 0, 0))
			self.mapDots[i] = d
		end
		local x, y = self:_mapPos(c.x, c.y)
		local s = if c.me then 16 else 11
		d.Size = UDim2.fromOffset(s, s)
		d.Position = UDim2.fromOffset(x - s / 2, y - s / 2)
		d.BackgroundColor3 = c.color
		d.ZIndex = if c.me then 4 else 3
		d.Visible = true
	end
	for i = #cars + 1, #self.mapDots do
		self.mapDots[i].Visible = false
	end
end

-- info = {speed, gear, nitro, lap, laps, place, count, time, item, rolling, driftLvl, order = {{name, me}}}
function Hud:update(info, dt)
	self.speedTxt.Text = tostring(math.floor(info.speed + 0.5))
	local lit = math.clamp(info.speed / GAUGE_MAX, 0, 1) * TICKS
	for k, t in ipairs(self.ticks) do
		local f = (k - 1) / (TICKS - 1)
		t.BackgroundColor3 = if k <= lit
			then (if f < 0.6 then BLUE elseif f < 0.85 then ORANGE else Color3.fromRGB(255, 60, 60))
			else Color3.fromRGB(70, 74, 86)
	end
	self.gearTxt.Text = info.gear
	self.nitroBar.Size = UDim2.fromScale(math.clamp(info.nitro, 0, 1), 1)
	self.nitroBar.BackgroundColor3 = if info.nitroOn then Color3.fromRGB(150, 230, 255) else BLUE
	self.posTxt.Text = ordinal(info.place)
	self.posOf.Text = "/ " .. info.count
	self.lapTxt.Text = ("Tour %d/%d"):format(math.clamp(info.lap + 1, 1, info.laps), info.laps)
	self.timeTxt.Text = fmt(info.time)
	if info.rolling then
		local keys = Config.ITEM_LIST
		self.itemTxt.Text = Hud.ICONS[keys[math.floor(os.clock() * 14) % #keys + 1]]
		self.itemName.Text = "…"
		self.itemStroke.Color = Color3.fromHSV(os.clock() * 2 % 1, 0.7, 1)
	elseif info.item ~= "" then
		self.itemTxt.Text = Hud.ICONS[info.item] or "?"
		self.itemName.Text = Config.ITEMS[info.item] or ""
		self.itemStroke.Color = YELLOW
	else
		self.itemTxt.Text = ""
		self.itemName.Text = ""
		self.itemStroke.Color = Color3.fromRGB(90, 95, 115)
	end
	if info.driftLvl > 0 then
		self.driftTxt.Text = DRIFT_TXT[info.driftLvl]
		self.driftTxt.TextColor3 = DRIFT_COL[info.driftLvl]
	elseif info.drifting then
		self.driftTxt.Text = "DÉRAPAGE"
		self.driftTxt.TextColor3 = Color3.fromRGB(220, 225, 240)
	else
		self.driftTxt.Text = ""
	end
	for i, row in ipairs(self.boardRows) do
		local o = info.order[i]
		if o then
			row.Text = ("%d  %s"):format(i, o.name)
			row.TextColor3 = if o.me then Color3.fromRGB(20, 20, 24) elseif o.finished then Color3.fromRGB(140, 230, 140) else Color3.new(1, 1, 1)
			row.BackgroundColor3 = if o.me then YELLOW else Color3.new(1, 1, 1)
			row.BackgroundTransparency = if o.me then 0.05 else 0.94
		else
			row.Text = ""
			row.BackgroundTransparency = 1
		end
	end
	self.board.Size = UDim2.fromOffset(190, #info.order * 26 + 12)
end

function Hud:tickFlash(dt)
	if self.lobby.Visible and self.vpDist then
		self.vpAngle += dt * 0.45
		local a = self.vpAngle
		self.vpCam.CFrame = CFrame.lookAt(Vector3.new(math.cos(a) * self.vpDist, self.vpDist * 0.32, math.sin(a) * self.vpDist), Vector3.new(0, 1.8, 0))
	end
	if self.flashT <= 0.4 and #self.toastQ > 0 then
		local t = table.remove(self.toastQ, 1)
		self:flash(t[1], t[2], 1.8)
	end
	if self.flashT > 0 then
		self.flashT -= dt
		if self.flashT < 0.4 then
			local a = 1 - math.max(0, self.flashT) / 0.4
			self.flashTxt.TextTransparency = a
			self.flashTxt.TextStrokeTransparency = 0.2 + a * 0.8
		end
		if self.flashT <= 0 then
			self.flashTxt.Text = ""
		end
	end
end

function Hud:showResults(list, mySlot, nextName)
	for i, r in ipairs(self.resRows) do
		local e = list[i]
		r.row.Visible = e ~= nil
		if e then
			r.place.Text = ordinal(e.place)
			r.place.TextColor3 = ({ Color3.fromRGB(255, 206, 64), Color3.fromRGB(205, 212, 222), Color3.fromRGB(214, 140, 84) })[e.place] or Color3.fromRGB(150, 158, 175)
			r.name.Text = e.name .. (if e.bot then "  (bot)" else "")
			r.name.TextColor3 = if e.slot == mySlot then YELLOW else Color3.new(1, 1, 1)
			r.time.Text = if e.time then fmt(e.time) else "abandon"
			r.row.BackgroundColor3 = if e.slot == mySlot then YELLOW else Color3.new(1, 1, 1)
			r.row.BackgroundTransparency = if e.slot == mySlot then 0.8 else 0.94
		end
	end
	self.resNext.Text = if nextName then ("Prochain circuit : %s"):format(nextName) else ""
	for _, e in ipairs(list) do
		if e.slot == mySlot and e.gain then
			self.resNext.Text = ("+%d pièces · +%d XP     "):format(e.gain.coins, e.gain.xp) .. self.resNext.Text
		end
	end
end

return Hud
