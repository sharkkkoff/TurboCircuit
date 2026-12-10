-- Client : pilotage de sa voiture (physique arcade locale, comme la version Godot), caméra de poursuite,
-- affichage des autres voitures (interpolées), boîtes à bonus, effets des bonus, interface.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local TC = ReplicatedStorage:WaitForChild("TurboCircuit")
local Config = require(TC:WaitForChild("Config"))
local Track = require(TC:WaitForChild("Track"))
local CarPhysics = require(TC:WaitForChild("CarPhysics"))
local CarModel = require(TC:WaitForChild("CarModel"))
local AI = require(TC:WaitForChild("AI"))
local Hud = require(script:WaitForChild("Hud"))

local Remotes = TC:WaitForChild("Remotes")
local RaceEvent = Remotes:WaitForChild("RaceEvent")
local CarSync = Remotes:WaitForChild("CarSync")
local PlayerState = Remotes:WaitForChild("PlayerState")

local S = Config.STUD
local SP = Config.SPACING
local camera = workspace.CurrentCamera
local hud = Hud.new(player:WaitForChild("PlayerGui"))

-- ------------------------------------------------------------------ état
local phase = "wait" -- wait, lobby, building, grid, race, results
local trackCache = {}
local track = nil
local laps = Config.LAPS
local startAt = 0
local racers = {} -- slot -> {desc, car, model, net, netT, isMe}
local mySlot = nil
local me = nil
local places = {} -- slot -> place d'arrivée
local finishedSent = false
local world = nil -- dossier local (boîtes, flaques, missiles)
local boxes = {}
local rocks = {} -- id -> {parts}
local rocksDown = {}
local debrisByRock = {} -- id du rocher -> {débris : x, y, h, r, part}
local debrisList = {} -- liste à plat pour la physique
local hazards = {}
local missiles = {}
local myCar = 2
local shake = 0
local hazCd = 0
local respawnHeld = 0
local lobbyEndsAt = 0
local nextTrack = nil
local diagDone = false -- diagnostic de départ déjà écrit pour cette course

local function now()
	return workspace:GetServerTimeNow()
end

local function getTrack(i)
	if not trackCache[i] then
		trackCache[i] = Track.new(i)
	end
	return trackCache[i]
end

-- ------------------------------------------------------------------ sons (facultatifs, voir Config.SOUNDS)
local function makeSound(id, looped, vol)
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = looped
	s.Volume = vol or 0.5
	s.Parent = SoundService
	return s
end
local sndEngine = makeSound(Config.SOUNDS.engine, true, 0.35)
local sndDrift = makeSound(Config.SOUNDS.drift, true, 0.3)
local sndBoost = makeSound(Config.SOUNDS.boost, false, 0.6)
local sndItem = makeSound(Config.SOUNDS.item, false, 0.6)
local sndHit = makeSound(Config.SOUNDS.hit, false, 0.7)
local sndCount = makeSound(Config.SOUNDS.countdown, false, 0.6)
local sndLaunch = makeSound(Config.SOUNDS.launch, false, 0.5)
local sndExplode = makeSound(Config.SOUNDS.explode, false, 0.6)
local sndLand = makeSound(Config.SOUNDS.land, false, 0.5)
local sndFinish = makeSound(Config.SOUNDS.finish, false, 0.7)
local function play(s)
	if s then
		s:Play()
	end
end

-- ------------------------------------------------------------------ nettoyage / mise en place
local function clearRace()
	for _, r in pairs(racers) do
		r.model:destroy()
	end
	racers = {}
	if world then
		world:Destroy()
	end
	world = nil
	boxes, hazards, missiles = {}, {}, {}
	rocks, rocksDown = {}, {}
	debrisByRock, debrisList = {}, {}
	me, mySlot = nil, nil
	places = {}
	finishedSent = false
end

local function buildBoxes()
	for ri, row in ipairs(track.features.items) do
		for _, lat in ipairs(row.lats) do
			local x, y, h = track:pointAt(row.i, lat)
			local p = Instance.new("Part")
			p.Size = Vector3.new(5, 5, 5)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.Material = Enum.Material.Glass
			p.Transparency = 0.2
			p.Color = Color3.fromHSV((ri * 0.17 + lat * 0.001) % 1, 0.6, 1)
			p.Parent = world
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(60, 60)
			bb.AlwaysOnTop = false
			bb.MaxDistance = 300
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = "?"
			t.TextScaled = true
			t.Font = Enum.Font.FredokaOne
			t.TextColor3 = Color3.new(1, 1, 1)
			t.TextStrokeTransparency = 0.2
			t.Parent = bb
			bb.Parent = p
			table.insert(boxes, { part = p, gui = bb, x = x, y = y, h = h, s = row.i * SP, lat = lat, hidden = 0, base = track:toWorld(x, y, h) + Vector3.new(0, 4.5, 0) })
		end
	end
end

local function buildRocks()
	local rng = Random.new(track.index * 31)
	for _, rk in ipairs(track.features.rocks) do
		local base = track:toWorld(rk.x, rk.y, rk.h)
		local d = rk.r * 2 * S
		local parts = {}
		for k = 1, 3 do
			local p = Instance.new("Part")
			p.Shape = Enum.PartType.Ball
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = if track.canyon then Config.PALETTE.boulder[rng:NextInteger(1, #Config.PALETTE.boulder)] else Color3.fromRGB(140, 134, 126)
			local sz = d * (if k == 1 then 1 else rng:NextNumber(0.45, 0.65))
			p.Size = Vector3.new(sz, sz * 0.85, sz)
			local off = if k == 1 then Vector3.zero else Vector3.new(rng:NextNumber(-0.4, 0.4) * d, 0, rng:NextNumber(-0.4, 0.4) * d)
			p.CFrame = CFrame.new(base + off + Vector3.new(0, sz * 0.32, 0)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0)
			p.Parent = world
			table.insert(parts, p)
		end
		rocks[rk.id] = { parts = parts, pos = base + Vector3.new(0, d * 0.4, 0) }
	end
end

local function onSetup(msg)
	clearRace()
	diagDone = false
	track = getTrack(msg.track)
	laps = msg.laps
	startAt = msg.startAt
	world = Instance.new("Folder")
	world.Name = "TurboLocal"
	world.Parent = workspace
	for _, d in ipairs(msg.racers) do
		local isMe = (not d.bot) and d.userId == player.UserId
		local car = CarPhysics.new(d.car, d.slot, track, { name = d.name, isPlayer = not d.bot })
		local model = CarModel.new(Config.CARS[d.car].body, Config.color(d.color), if isMe then nil else d.name, world)
		local r = { desc = d, car = car, model = model, isMe = isMe, disp = { x = car.x, y = car.y, h = car.h, angle = car.angle } }
		racers[d.slot] = r
		if isMe then
			mySlot = d.slot
			me = car
		end
	end
	buildBoxes()
	buildRocks()
	hud:setupRace(track)
	hud.flashT = 0
	hud.flashTxt.Text = ""
	phase = if now() < startAt then "grid" else "race"
	hud:mode(if me then "race" else "spectate")
	if not me then
		hud:flash("Course en cours : tu joueras la prochaine !", Color3.fromRGB(255, 214, 60), 4)
	end
	hud:hint(if me then "Z/W accélérer · S freiner · Q/A D tourner · Espace déraper · Maj nitro · E bonus · R replacer" else "")
end

-- ------------------------------------------------------------------ réseau
CarSync.OnClientEvent:Connect(function(b)
	if typeof(b) ~= "buffer" then
		return
	end
	local n = buffer.len(b) // CarPhysics.REC
	local t = os.clock()
	for k = 0, n - 1 do
		local slot = buffer.readu8(b, k * CarPhysics.REC)
		local r = racers[slot]
		if r and not r.isMe then
			local _, st = CarPhysics.read(b, k * CarPhysics.REC, r.net)
			r.net = st
			r.netT = t
			r.car.lap = st.lap
			r.car.idx = st.idx
		end
	end
end)

local function spawnHazard(h)
	if not world or hazards[h.id] then
		return
	end
	local pos = track:toWorld(h.x, h.y, h.h)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	if h.kind == "oil" then
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.2, 20, 20)
		p.CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		p.Color = Color3.fromRGB(12, 11, 14)
		p.Material = Enum.Material.SmoothPlastic -- en verre, la flaque reflétait le ciel et ressemblait à de l'eau
		p.Reflectance = 0.06
	else
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(3.5, 3.5, 3.5)
		p.CFrame = CFrame.new(pos + Vector3.new(0, 1.6, 0))
		p.Color = Color3.fromRGB(220, 40, 40)
		p.Material = Enum.Material.Neon
	end
	p.Parent = world
	hazards[h.id] = { id = h.id, kind = h.kind, x = h.x, y = h.y, h = h.h, part = p }
end

local function explosion(pos, color)
	if not world then
		return
	end
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Material = Enum.Material.Neon
	p.Color = color or Color3.fromRGB(255, 150, 40)
	p.Size = Vector3.new(2, 2, 2)
	p.CFrame = CFrame.new(pos)
	p.Parent = world
	local tw = TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Size = Vector3.new(22, 22, 22), Transparency = 1 })
	tw:Play()
	tw.Completed:Connect(function()
		p:Destroy()
	end)
end

local function rebuildDebris()
	debrisList = {}
	for _, list in pairs(debrisByRock) do
		for _, db in ipairs(list) do
			table.insert(debrisList, db)
		end
	end
end

local function rockColor()
	local pal = Config.PALETTE.boulder
	return if track and track.canyon then pal[math.random(1, #pal)] else Color3.fromRGB(140, 134, 126)
end

-- gros débris : volent du rocher jusqu'à leur place sur la route (collision gérée par CarPhysics)
local function placeDebris(id, list, from)
	for _, old in ipairs(debrisByRock[id] or {}) do
		if old.part then
			old.part:Destroy()
		end
	end
	debrisByRock[id] = nil
	if list and world then
		local mine = {}
		for _, d in ipairs(list) do
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = rockColor()
			local sz = d.r * 2 * S
			p.Size = Vector3.new(sz * 1.2, sz * 0.8, sz)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			local target = track:toWorld(d.x, d.y, d.h) + Vector3.new(0, sz * 0.3, 0)
			local rot = CFrame.Angles(math.random() * 6, math.random() * 6, 0)
			p.CFrame = CFrame.new(from or target) * rot
			p.Parent = world
			if from then
				task.spawn(function()
					local t = 0
					while t < 0.55 and p.Parent do
						t += RunService.Heartbeat:Wait()
						local u = math.min(1, t / 0.55)
						p.CFrame = CFrame.new(from:Lerp(target, u) + Vector3.new(0, math.sin(u * math.pi) * 10, 0)) * rot * CFrame.Angles(u * 4, 0, u * 2)
					end
					if p.Parent then
						p.CFrame = CFrame.new(target) * rot
					end
				end)
			end
			table.insert(mine, { x = d.x, y = d.y, h = d.h, r = d.r, part = p })
		end
		debrisByRock[id] = mine
	end
	rebuildDebris()
end

-- petits éclats avec la vraie physique de Roblox (décor seulement)
local function shards(pos)
	if not world then
		return
	end
	for _ = 1, 12 do
		local p = Instance.new("Part")
		local sz = math.random() * 1.6 + 0.6
		p.Size = Vector3.new(sz, sz * 0.8, sz)
		p.Material = Enum.Material.SmoothPlastic
		p.Color = rockColor()
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = CFrame.new(pos + Vector3.new(math.random() * 6 - 3, math.random() * 4, math.random() * 6 - 3))
		p.Parent = world
		p.AssemblyLinearVelocity = Vector3.new(math.random() * 60 - 30, math.random() * 35 + 15, math.random() * 60 - 30)
		p.AssemblyAngularVelocity = Vector3.new(math.random() * 10, math.random() * 10, math.random() * 10)
		game:GetService("Debris"):AddItem(p, 6)
	end
end

local function setRock(id, down, debris)
	local rk = rocks[id]
	if not rk then
		return
	end
	local was = rocksDown[id] ~= nil
	rocksDown[id] = if down then true else nil
	for _, p in ipairs(rk.parts) do
		p.Transparency = if down then 1 else 0
	end
	if down and not was then
		explosion(rk.pos, Color3.fromRGB(150, 120, 90))
		play(sndExplode)
		shards(rk.pos)
	end
	if debris then
		placeDebris(id, debris, rk.pos)
	elseif not down then
		placeDebris(id, nil)
	end
end

local function carWorldPos(r)
	if r.isMe then
		return track:toWorld(me.x, me.y, me.h)
	end
	return track:toWorld(r.disp.x, r.disp.y, r.disp.h)
end

local function hitMe(kind)
	if not me then
		return
	end
	local ok = CarPhysics.spinOut(me, if kind == "oil" then 1.0 else 1.5)
	if not ok then
		hud:flash("Bouclier !", Color3.fromRGB(80, 200, 255))
		return
	end
	play(sndHit)
	shake = 1
	if kind ~= "oil" then
		me.air = true
		me.vh = 110
		play(sndExplode)
		explosion(track:toWorld(me.x, me.y, me.h) + Vector3.new(0, 3, 0))
	else
		me.slickT = 1.2
	end
	hud:flash(if kind == "missile" then "Touché par un missile !" elseif kind == "mine" then "Boum ! Une mine" else "Huile !", Color3.fromRGB(255, 90, 70))
end

RaceEvent.OnClientEvent:Connect(function(msg)
	if typeof(msg) ~= "table" then
		return
	end
	local t = msg.t
	if t == "lobby" then
		clearRace()
		phase = "lobby"
		lobbyEndsAt = msg.endsAt
		nextTrack = msg.track
		hud:mode("lobby")
		hud:hint("")
	elseif t == "building" then
		clearRace()
		phase = "building"
		nextTrack = msg.track
		hud:mode("none")
		hud:flash("Construction du circuit " .. Config.TRACKS[msg.track].name .. "…", Color3.new(1, 1, 1), 60)
	elseif t == "setup" then
		onSetup(msg)
	elseif t == "go" then
		phase = "race"
	elseif t == "finish" then
		places[msg.slot] = msg.place
		local r = racers[msg.slot]
		if r and not r.isMe then
			hud:flash(("%s termine %s"):format(r.desc.name, Hud.ordinal(msg.place)), Color3.fromRGB(200, 230, 200), 1.6)
		elseif r and r.isMe then
			play(sndFinish)
			hud:big(Hud.ordinal(msg.place), Color3.fromRGB(255, 214, 60))
			hud:flash(("Arrivée ! %s"):format(Hud.fmt(msg.time)), Color3.fromRGB(255, 214, 60), 4)
		end
	elseif t == "results" then
		phase = "results"
		hud:mode("results")
		hud:hint("")
		hud.bigTxt.Text = ""
		hud:showResults(msg.list, mySlot, msg.next and Config.TRACKS[msg.next].name)
	elseif t == "hazard" then
		if msg.add and track then
			spawnHazard(msg.add)
		elseif msg.remove and hazards[msg.remove] then
			local hz = hazards[msg.remove]
			hz.part:Destroy()
			hazards[msg.remove] = nil
		end
	elseif t == "missile" then
		local a, b = racers[msg.from], racers[msg.to]
		if a and b and world then
			local p = Instance.new("Part")
			p.Size = Vector3.new(1.2, 1.2, 4)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(255, 80, 60)
			p.Parent = world
			table.insert(missiles, { part = p, from = carWorldPos(a), to = b, t = 0, dur = msg.dur })
			play(sndLaunch)
			if b.isMe then
				hud:flash("Missile en approche !", Color3.fromRGB(255, 90, 70), 1)
			end
		end
	elseif t == "hit" then
		hitMe(msg.kind)
	elseif t == "rock" then
		setRock(msg.id, msg.down, msg.debris)
	elseif t == "used" then
		local r = racers[msg.slot]
		if r and msg.item == "shield" then
			r.shieldUntil = os.clock() + 8
		end
	elseif t == "profile" then
		hud:setProfile(msg.data)
		-- la voiture choisie doit être possédée (sinon retour à Équilibre)
		local car = player:GetAttribute("Car")
		if car and table.find(msg.data.cars, car) then
			myCar = car
		end
		if not table.find(msg.data.cars, myCar) then
			myCar = 2
			RaceEvent:FireServer({ t = "car", car = myCar })
		end
		hud:selectCar(myCar)
		for _, txt in ipairs(msg.toast or {}) do
			hud:toast(txt)
		end
		if msg.toast and #msg.toast > 0 then
			play(sndItem)
		end
	elseif t == "leave" then
		local r = racers[msg.slot]
		if r then
			r.model:destroy()
			racers[msg.slot] = nil
		end
	end
end)

hud.onCarPick = function(i)
	myCar = i
	RaceEvent:FireServer({ t = "car", car = i })
end
hud:selectCar(myCar)
RaceEvent:FireServer({ t = "car", car = myCar })
hud.onBuyCar = function(i)
	RaceEvent:FireServer({ t = "buyCar", car = i })
end
hud.onShop = function(msg)
	RaceEvent:FireServer(msg)
end

-- ------------------------------------------------------------------ bonus
local function pickItem(place, count)
	local rf = if count > 1 then (place - 1) / (count - 1) else 0
	local total, w = 0, {}
	for _, it in ipairs(Config.ITEM_LIST) do
		w[it] = Config.ITEM_WEIGHTS_FRONT[it] * (1 - rf) + Config.ITEM_WEIGHTS_BACK[it] * rf
		total += w[it]
	end
	local x = math.random() * total
	for _, it in ipairs(Config.ITEM_LIST) do
		x -= w[it]
		if x <= 0 then
			return it
		end
	end
	return "nitro"
end

local pendingItem = nil
local currentPlace, currentCount = 1, 1

local function useItem()
	if not me or me.item == "" or me.itemRoll > 0 or phase ~= "race" or me.finished then
		return
	end
	local it = me.item
	me.item = ""
	if it == "nitro" then
		me.nitro = 1
		hud:flash("Nitro plein !", Color3.fromRGB(80, 200, 255), 1)
	elseif it == "boost" then
		me.boostT = math.max(me.boostT, 1.6)
		play(sndBoost)
		hud:flash("TURBO !", Color3.fromRGB(255, 150, 40), 1)
	elseif it == "shield" then
		me.shieldT = 8
		hud:flash("Bouclier activé", Color3.fromRGB(80, 200, 255), 1)
	else
		RaceEvent:FireServer({ t = "item", item = it, x = me.x, y = me.y })
	end
end
hud.onItem = useItem

local function checkBoxes(dt)
	for _, b in ipairs(boxes) do
		if b.hidden > 0 then
			b.hidden -= dt
			if b.hidden <= 0 then
				b.part.Transparency = 0.2
				b.gui.Enabled = true
			end
		end
	end
	if not me or me.finished then
		return
	end
	for _, b in ipairs(boxes) do
		if b.hidden <= 0 then
			local dx, dy = b.x - me.x, b.y - me.y
			if dx * dx + dy * dy < 26 * 26 and math.abs(b.h - me.h) < 30 then
				b.hidden = 2.5
				b.part.Transparency = 1
				b.gui.Enabled = false
				if me.item == "" and me.itemRoll <= 0 then
					me.itemRoll = 1.6
					pendingItem = pickItem(currentPlace, currentCount)
					play(sndItem)
				end
			end
		end
	end
end

local function checkHazards(dt)
	hazCd = math.max(0, hazCd - dt)
	if not me or hazCd > 0 then
		return
	end
	for id, hz in pairs(hazards) do
		local dx, dy = hz.x - me.x, hz.y - me.y
		if dx * dx + dy * dy < 30 * 30 and math.abs(hz.h - me.h) < 25 then
			hazCd = 1.2
			hitMe(hz.kind)
			if hz.kind == "mine" then
				RaceEvent:FireServer({ t = "hazardHit", id = id })
				hz.part:Destroy()
				hazards[id] = nil
			end
			return
		end
	end
end

-- ------------------------------------------------------------------ entrées
local steer = 0
-- Touches suivies par InputBegan/InputEnded : on ignore ce qui est tapé dans le chat ou une zone de texte,
-- et tout est relâché quand la fenêtre perd le focus (sinon une touche pouvait rester "enfoncée" et la
-- voiture partait toute seule au départ).
local keys = {}
local function releaseAll()
	table.clear(keys)
end
UserInputService.WindowFocusReleased:Connect(releaseAll)
UserInputService.TextBoxFocused:Connect(releaseAll)
UserInputService.InputBegan:Connect(function(io, processed)
	if io.UserInputType == Enum.UserInputType.Keyboard and not processed and not UserInputService:GetFocusedTextBox() then
		keys[io.KeyCode] = true
	end
end)
UserInputService.InputEnded:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.Keyboard then
		keys[io.KeyCode] = nil
	end
end)
local function readInput(dt)
	local th, br, st, hb, nit = 0, 0, 0, false, false
	local typing = UserInputService:GetFocusedTextBox() ~= nil
	local function down(...)
		if typing then
			return false
		end
		for _, k in ipairs({ ... }) do
			-- les deux sources doivent être d'accord : un relâchement perdu (focus passé à un autre panneau)
			-- laissait la touche « enfoncée » et la voiture partait seule
			if keys[k] and UserInputService:IsKeyDown(k) then
				return true
			end
		end
		return false
	end
	local K = Enum.KeyCode
	if down(K.W, K.Z, K.Up) then
		th = 1
	end
	if down(K.S, K.Down) then
		br = 1
	end
	if down(K.A, K.Q, K.Left) then
		st -= 1
	end
	if down(K.D, K.Right) then
		st += 1
	end
	hb = down(K.Space)
	nit = down(K.LeftShift, K.RightShift)
	-- manette (zones mortes larges : une gâchette mal calibrée ne doit pas faire avancer la voiture)
	local pad = UserInputService:GetGamepadConnected(Enum.UserInputType.Gamepad1)
	for _, io in ipairs(if pad then UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) else {}) do
		if io.KeyCode == K.Thumbstick1 and math.abs(io.Position.X) > 0.2 then
			st = io.Position.X
		elseif io.KeyCode == K.ButtonR2 and io.Position.Z > 0.25 then
			th = math.max(th, io.Position.Z)
		elseif io.KeyCode == K.ButtonL2 and io.Position.Z > 0.25 then
			br = math.max(br, io.Position.Z)
		end
	end
	if pad and (UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, K.ButtonA) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, K.ButtonR1)) then
		hb = true
	end
	if pad and UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, K.ButtonX) then
		nit = true
	end
	-- tactile : accélération automatique
	if hud.mobile then
		th = if hud.touch.brake then 0 else 1
		br = if hud.touch.brake then 1 else 0
		if hud.touch.left then
			st -= 1
		end
		if hud.touch.right then
			st += 1
		end
		hb = hb or hud.touch.drift
		nit = nit or hud.touch.nitro
	end
	steer += (math.clamp(st, -1, 1) - steer) * math.min(1, dt * 10)
	local src = nil
	if th > 0 then
		local list = {}
		for k in pairs(keys) do
			table.insert(list, k.Name)
		end
		src = "touches=" .. table.concat(list, ",") .. (if hud.mobile then " tactile" else "") .. (if pad then " manette" else "")
	end
	return { throttle = th, brake = br, steer = steer, hb = hb, nitro = nit, src = src }
end

UserInputService.InputBegan:Connect(function(io, processed)
	if processed then
		return
	end
	if io.KeyCode == Enum.KeyCode.E or io.KeyCode == Enum.KeyCode.F or io.KeyCode == Enum.KeyCode.ButtonY or io.KeyCode == Enum.KeyCode.ButtonB then
		useItem()
	end
end)

-- ------------------------------------------------------------------ événements de ma voiture
local DRIFT_TXT = { "MINI-TURBO", "SUPER TURBO !", "ULTRA TURBO !!" }
local function onCarEvent(name, data)
	if name == "turbo" then
		hud:flash(DRIFT_TXT[data], if data == 1 then Color3.fromRGB(70, 190, 255) elseif data == 2 then Color3.fromRGB(255, 130, 40) else Color3.fromRGB(200, 90, 255), 1)
		play(sndBoost)
	elseif name == "lap" then
		if data.last then
			hud:flash("DERNIER TOUR !", Color3.fromRGB(255, 90, 70), 2)
		else
			hud:flash(("Tour %d : %s"):format(data.lap, Hud.fmt(data.time)), Color3.new(1, 1, 1), 2)
		end
	elseif name == "finish" then
		if not finishedSent then
			finishedSent = true
			RaceEvent:FireServer({ t = "finish" })
		end
	elseif name == "wall" then
		shake = math.max(shake, math.min(1, data / 300))
	elseif name == "land" then
		if data.impact > 80 then
			play(sndLand)
			shake = math.max(shake, math.min(1, data.impact / 400))
		end
		if data.airT > 0.4 then
			hud:flash(("SAUT ! %.1f s"):format(data.airT), Color3.fromRGB(80, 200, 255), 1)
		end
	elseif name == "pad" then
		play(sndBoost)
	elseif name == "smash" then
		rocksDown[data] = nil -- la physique l'a marqué : setRock joue l'effet
		setRock(data, true)
		RaceEvent:FireServer({ t = "smash", id = data })
		shake = math.max(shake, 0.6)
		hud:flash("ROCHER PULVÉRISÉ !", Color3.fromRGB(255, 150, 40), 1)
	elseif name == "debris" then
		shake = math.max(shake, math.min(0.7, data / 300))
		if data > 80 then
			play(sndHit)
		end
	elseif name == "rock" then
		shake = math.max(shake, math.min(1, data / 250))
		play(sndHit)
		hud:flash("Rocher ! (turbo ou nitro pour le briser)", Color3.fromRGB(255, 200, 120), 1.2)
	elseif name == "ramp" then
		hud:flash(if data.big then "GOUFFRE ! PLEIN GAZ !" else "CREVASSE !", Color3.fromRGB(80, 200, 255), 0.9)
	elseif name == "fall" then
		shake = 1
		play(sndHit)
		hud:flash(if data.big then "Tombé dans le gouffre…" else "Tombé dans la crevasse…", Color3.fromRGB(255, 90, 70), 1.6)
	end
end

-- ------------------------------------------------------------------ boucle
local function carFrame(x, y, h, angle, pitch, roll)
	local pos = track:toWorld(x, y, h) + Vector3.new(0, 0.1, 0)
	local fwd = Vector3.new(math.cos(angle), 0, math.sin(angle))
	return CFrame.lookAt(pos, pos + fwd) * CFrame.Angles(pitch, 0, roll)
end

local function otherCars()
	local list = {}
	for _, r in pairs(racers) do
		if not r.isMe and r.net then
			local d = r.disp
			table.insert(list, { x = d.x, y = d.y, h = d.h, vx = r.net.vx, vy = r.net.vy, vf = r.net.vf, isPlayer = not r.desc.bot })
		end
	end
	return list
end

local function order()
	local list = {}
	for _, r in pairs(racers) do
		local c = if r.isMe then me else r.car
		table.insert(list, { r = r, prog = c.lap * track.N + c.idx, place = places[r.desc.slot] })
	end
	table.sort(list, function(a, b)
		if a.place and b.place then
			return a.place < b.place
		elseif a.place then
			return true
		elseif b.place then
			return false
		end
		return a.prog > b.prog
	end)
	return list
end

local camPos = nil
local camYaw = 0
local sendAcc = 0

local function updateCamera(dt, targetCf, speed, driftDir)
	local yaw = math.atan2(targetCf.LookVector.Z, targetCf.LookVector.X)
	camYaw = Track.lerpAngle(camYaw, yaw - driftDir * 0.15, math.min(1, dt * 4.5))
	local fwd = Vector3.new(math.cos(camYaw), 0, math.sin(camYaw))
	local carPos = targetCf.Position
	local dist = 19 + math.min(speed, 260) * 0.025
	local desired = carPos - fwd * dist + Vector3.new(0, 7.5, 0)
	if not camPos or (camPos - desired).Magnitude > 200 then
		camPos = desired
	end
	camPos = camPos:Lerp(desired, 1 - math.exp(-dt * 9))
	local look = carPos + fwd * 8 + Vector3.new(0, 2.5, 0)
	local cf = CFrame.lookAt(camPos, look)
	if shake > 0 then
		cf *= CFrame.Angles((math.random() - 0.5) * shake * 0.03, (math.random() - 0.5) * shake * 0.03, 0)
		shake = math.max(0, shake - dt * 2.5)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = cf
	local fov = 70 + math.clamp(speed / 220, 0, 1) * 14 + (if me and (me.boostT > 0 or me.nitroOn) then 6 else 0)
	camera.FieldOfView += (fov - camera.FieldOfView) * math.min(1, dt * 4)
end

local function lobbyCamera(dt)
	local t = getTrack(nextTrack or Config.ROTATION[1])
	local a = os.clock() * 0.05
	local c = t:toWorld(t.px[0], t.py[0], t.hgt[0])
	local pos = c + Vector3.new(math.cos(a) * 150, 70, math.sin(a) * 150)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(pos, c + Vector3.new(0, 10, 0))
	camera.FieldOfView = 70
end

local lastCount = nil
RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.1)
	hud:tickFlash(dt)

	if phase == "lobby" or phase == "wait" or phase == "building" then
		if phase == "lobby" then
			local left = math.max(0, math.ceil(lobbyEndsAt - now()))
			local tn = nextTrack and Config.TRACKS[nextTrack].name or "?"
			hud:setLobby(("Prochaine course : %s · départ dans %d s"):format(tn, left))
		end
		if nextTrack then
			lobbyCamera(dt)
		end
		if sndEngine then
			sndEngine.Playing = false
		end
		return
	end
	if not track then
		return
	end
	local rt = now() - startAt
	-- compte à rebours
	if rt < 0 then
		local n = math.ceil(-rt)
		if n <= 3 and n ~= lastCount then
			lastCount = n
			hud:big(tostring(n))
			play(sndCount)
		end
	elseif lastCount and lastCount > 0 then
		lastCount = 0
		hud:big("PARTEZ !", Color3.fromRGB(110, 230, 90))
		task.delay(0.9, function()
			if hud.bigTxt.Text == "PARTEZ !" then
				hud.bigTxt.Text = ""
			end
		end)
	end

	-- ma voiture
	if me then
		local inp = readInput(dt)
		if me.finished then
			-- pilote automatique après l'arrivée
			inp = AI.input(me, dt, track, { cars = otherCars(), state = "done" })
			inp.src = "pilote automatique (arrivée)"
		end
		-- diagnostic « la voiture roule toute seule » : on note une fois par course d'où vient l'accélération
		if rt >= 0 and rt < 30 and not diagDone and math.abs(me.vf) > 80 then
			diagDone = true
			print(("[TurboCircuit] diagnostic départ : %.0f km/h à %.1f s, source=%s, finie=%s, laps=%s, lap=%d"):format(
				math.abs(me.vf) * Config.KMH, rt, tostring(inp.src or "aucune touche"), tostring(me.finished), tostring(laps), me.lap))
		end
		if me.itemRoll > 0 then
			me.itemRoll -= dt
			if me.itemRoll <= 0 then
				me.item = pendingItem or "nitro"
			end
		end
		if rt >= 0 and phase ~= "results" then
			local others = otherCars()
			local ctx = { time = rt, laps = laps, others = others, emit = onCarEvent, rocksDown = rocksDown, debris = debrisList }
			local left = dt
			while left > 1e-4 do
				local h = math.min(left, 1 / 60)
				CarPhysics.step(me, inp, h, track, ctx)
				for _, o in ipairs(others) do
					local imp = CarPhysics.collide(me, o, true)
					if imp > 60 then
						shake = math.max(shake, math.min(0.8, imp / 300))
					end
				end
				left -= h
			end
			checkBoxes(dt)
			checkHazards(dt)
			-- replacement manuel (R) et mauvais sens
			if keys[Enum.KeyCode.R] and UserInputService:IsKeyDown(Enum.KeyCode.R) then
				respawnHeld += dt
				if respawnHeld > 0.4 then
					CarPhysics.respawn(me, track)
					respawnHeld = -10
				end
			else
				respawnHeld = 0
			end
			if me.wrongT > 1.5 then
				hud:flash("MAUVAIS SENS  (R pour se replacer)", Color3.fromRGB(255, 90, 70), 0.3)
			end
			if me.offTrack and math.abs(me.lat) > track.half * 4 then
				CarPhysics.respawn(me, track)
			end
		else
			me.rpm += ((if inp.throttle > 0 then 6500 else 900) - me.rpm) * math.min(1, dt * 5)
		end
		sendAcc += dt
		if sendAcc >= 0.05 then
			sendAcc = 0
			local b = buffer.create(CarPhysics.REC)
			CarPhysics.write(b, 0, me, mySlot)
			PlayerState:FireServer(b)
		end
		if sndEngine then
			sndEngine.Playing = true
			sndEngine.PlaybackSpeed = 0.6 + me.rpm / 7000 * 1.1
		end
		if sndDrift then
			sndDrift.Playing = me.drifting and not me.air
		end
	end

	-- autres voitures : extrapolation courte puis lissage
	local tnow = os.clock()
	for _, r in pairs(racers) do
		if not r.isMe and r.net then
			local n = r.net
			local age = math.min(tnow - (r.netT or tnow), 0.25)
			local tx, ty = n.x + n.vx * age, n.y + n.vy * age
			local d = r.disp
			local k = 1 - math.exp(-dt * 14)
			if (tx - d.x) ^ 2 + (ty - d.y) ^ 2 > 250 * 250 then
				d.x, d.y, d.h, d.angle = tx, ty, n.h, n.angle
			else
				d.x += (tx - d.x) * k
				d.y += (ty - d.y) * k
				d.h += (n.h - d.h) * k
				d.angle = Track.lerpAngle(d.angle, n.angle, k)
			end
		end
	end

	-- rendu des voitures
	local camTarget, camSpeed, camDrift = nil, 0, 0
	local ord = order()
	local leader = ord[1] and ord[1].r
	for _, r in pairs(racers) do
		local x, y, h, a, vf, vl, st, air, vh, fx
		if r.isMe then
			x, y, h, a, vf, vl, st, air, vh = me.x, me.y, me.h, me.angle, me.vf, me.vl, me.steer, me.air, me.vh
			fx = { shield = me.shieldT > 0, nitro = me.nitroOn, boost = me.boostT > 0 }
		else
			local d = r.disp
			local n = r.net or {}
			x, y, h, a = d.x, d.y, d.h, d.angle
			vf, vl, st, air, vh = n.vf or 0, n.vl or 0, n.steer or 0, n.air, 0
			fx = { shield = n.shielded, nitro = n.nitroOn, boost = n.boosting }
		end
		local pitch
		if air then
			pitch = math.atan2(vh or 0, math.max(150, math.abs(vf))) * 0.6
		else
			local idx = if r.isMe then me.idx else (r.car.idx or 0)
			pitch = math.atan(track:dh_at(idx * SP)) * (if math.cos(a - track.ang[idx % track.N]) >= 0 then 1 else -1)
		end
		local roll = math.clamp(-vl / 900, -0.1, 0.1)
		local cf = carFrame(x, y, h, a, pitch, roll)
		r.model:update(cf, st, vf * S, dt, fx)
		if r.isMe or (not me and r == leader) then
			camTarget = cf
			camSpeed = math.abs(vf) * S
			camDrift = if r.isMe and me.driftOn then me.driftDir else 0
		end
	end
	if camTarget then
		updateCamera(dt, camTarget, camSpeed, camDrift)
	end

	-- boîtes qui tournent, missiles
	local spin = CFrame.Angles(0, os.clock() * 1.5, 0.4)
	for _, b in ipairs(boxes) do
		if b.hidden <= 0 then
			b.part.CFrame = CFrame.new(b.base + Vector3.new(0, math.sin(os.clock() * 2 + b.lat) * 0.6, 0)) * spin
		end
	end
	for i = #missiles, 1, -1 do
		local m = missiles[i]
		m.t += dt
		local u = math.min(1, m.t / m.dur)
		local to = carWorldPos(m.to) + Vector3.new(0, 2, 0)
		local p = m.from:Lerp(to, u) + Vector3.new(0, math.sin(u * math.pi) * 14, 0)
		m.part.CFrame = CFrame.lookAt(p, to)
		if u >= 1 then
			explosion(to)
			play(sndExplode)
			m.part:Destroy()
			table.remove(missiles, i)
		end
	end

	-- interface
	local count = 0
	local list = {}
	local myPlace = 1
	local mapCars = {}
	for i, e in ipairs(ord) do
		count += 1
		local r = e.r
		table.insert(list, { name = r.desc.name, me = r.isMe, finished = places[r.desc.slot] ~= nil })
		if r.isMe then
			myPlace = i
		end
		local c = if r.isMe then me else r.disp
		table.insert(mapCars, { x = c.x, y = c.y, color = Config.color(r.desc.color), me = r.isMe })
	end
	currentPlace, currentCount = myPlace, count
	hud:mapCars(mapCars)
	local focus = me or (leader and leader.car)
	if focus then
		hud:update({
			speed = math.abs(if me then me.vf else (leader.net and leader.net.vf or 0)) * Config.KMH,
			gear = if me then (if me.vf < -5 then "R" else tostring(me.gear + 1)) else "",
			nitro = if me then me.nitro else 0,
			nitroOn = me ~= nil and me.nitroOn,
			lap = if me then me.lap else (leader.car.lap or 0),
			laps = laps,
			place = myPlace,
			count = count,
			time = if me and me.finished then me.finishTime else math.max(0, rt),
			item = if me then me.item else "",
			rolling = me ~= nil and me.itemRoll > 0,
			driftLvl = if me and me.driftOn then me.driftLvl else 0,
			drifting = me ~= nil and me.driftOn,
			order = list,
		}, dt)
	end
end)

RaceEvent:FireServer({ t = "hello" })
RaceEvent:FireServer({ t = "profile" })
