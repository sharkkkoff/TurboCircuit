-- Serveur de course : salle d'attente, rotation des circuits, grille de départ, bots (physique + IA
-- portées de Godot), bonus (huile, mine, missile), arrivée et classement.
-- Chaque joueur simule sa propre voiture (réactivité) et envoie son état 20 fois par seconde ;
-- le serveur simule les bots et renvoie l'état de toutes les voitures à tout le monde.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TC = ReplicatedStorage:WaitForChild("TurboCircuit")
local Config = require(TC.Config)
local Track = require(TC.Track)
local CarPhysics = require(TC.CarPhysics)
local AI = require(TC.AI)
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))
local Progression = require(script.Parent:WaitForChild("Progression"))

local Remotes = TC:WaitForChild("Remotes")
local RaceEvent = Remotes:WaitForChild("RaceEvent")
local CarSync = Remotes:WaitForChild("CarSync")
local PlayerState = Remotes:WaitForChild("PlayerState")

Players.CharacterAutoLoads = false

local SP = Config.SPACING
local REC = CarPhysics.REC

local state = "lobby" -- lobby, building, grid, race, results
local rotation = 1
local trackIndex = Config.ROTATION[1]
local track = nil
local racers = {} -- slot -> racer
local bySlotPlayer = {} -- Player -> racer
local setupMsg = nil
local lobbyEndsAt = 0
local startAt = 0
local finishCount = 0
local firstPlayerFinish = nil
local firstFinish = nil
local hazards = {}
local hazardId = 0
local rocksDown = {} -- id du rocher -> true tant qu'il est brisé
local debrisByRock = {} -- id du rocher -> débris posés sur la route
local debrisList = {} -- tous les débris (pour la physique)

local function rebuildDebris()
	debrisList = {}
	for _, list in pairs(debrisByRock) do
		for _, db in ipairs(list) do
			table.insert(debrisList, db)
		end
	end
end
local ROCK_RESPAWN = 15
local rng = Random.new()

local function now()
	return workspace:GetServerTimeNow()
end

local function raceTime()
	return now() - startAt
end

local function broadcast(msg)
	RaceEvent:FireAllClients(msg)
end

local function stateMsgFor()
	if state == "lobby" then
		return { t = "lobby", track = Config.ROTATION[rotation], endsAt = lobbyEndsAt }
	elseif state == "building" then
		return { t = "building", track = trackIndex }
	elseif setupMsg then
		return setupMsg
	end
	return nil
end

-- ------------------------------------------------------------------ voitures
local function carList()
	local list = {}
	for _, r in pairs(racers) do
		if not r.left then
			table.insert(list, r.car)
		end
	end
	return list
end

local function progressOf(r)
	return CarPhysics.progress(r.car, track)
end

-- classement : arrivés d'abord (ordre d'arrivée), puis progression
local function rankOrder()
	local list = {}
	for _, r in pairs(racers) do
		if not r.left then
			table.insert(list, r)
		end
	end
	table.sort(list, function(a, b)
		if a.place and b.place then
			return a.place < b.place
		elseif a.place then
			return true
		elseif b.place then
			return false
		end
		return progressOf(a) > progressOf(b)
	end)
	return list
end

local function placeOf(r)
	for i, o in ipairs(rankOrder()) do
		if o == r then
			return i
		end
	end
	return 1
end

local function markFinished(r)
	if r.place then
		return
	end
	finishCount += 1
	r.place = finishCount
	r.finishTime = raceTime()
	r.car.finished = true
	if not r.bot and not firstPlayerFinish then
		firstPlayerFinish = now()
	end
	firstFinish = firstFinish or now()
	broadcast({ t = "finish", slot = r.slot, place = r.place, time = r.finishTime })
end

-- ------------------------------------------------------------------ bonus
local function pickItem(r)
	local n = 0
	for _ in pairs(racers) do
		n += 1
	end
	local rf = if n > 1 then (placeOf(r) - 1) / (n - 1) else 0
	local total = 0
	local w = {}
	for _, it in ipairs(Config.ITEM_LIST) do
		w[it] = Config.ITEM_WEIGHTS_FRONT[it] * (1 - rf) + Config.ITEM_WEIGHTS_BACK[it] * rf
		total += w[it]
	end
	local x = rng:NextNumber() * total
	for _, it in ipairs(Config.ITEM_LIST) do
		x -= w[it]
		if x <= 0 then
			return it
		end
	end
	return "nitro"
end

local function spawnHazard(kind, x, y, h)
	hazardId += 1
	local hz = { id = hazardId, kind = kind, x = x, y = y, h = h, untilT = now() + (if kind == "oil" then 25 else 45) }
	hazards[hazardId] = hz
	broadcast({ t = "hazard", add = { id = hz.id, kind = kind, x = x, y = y, h = h } })
end

local function removeHazard(id)
	if hazards[id] then
		hazards[id] = nil
		broadcast({ t = "hazard", remove = id })
	end
end

local function hitRacer(r, kind)
	if not r or r.left then
		return
	end
	if r.bot then
		local c = r.car
		local t = if kind == "oil" then 1.0 else 1.5
		if CarPhysics.spinOut(c, t) and kind ~= "oil" then
			c.air = true
			c.vh = 110
		end
	else
		RaceEvent:FireClient(r.player, { t = "hit", kind = kind })
	end
end

-- voiture juste devant (cible du missile)
local function missileTarget(r)
	local order = rankOrder()
	for i, o in ipairs(order) do
		if o == r then
			return order[i - 1]
		end
	end
	return nil
end

local function fireMissile(r)
	local target = missileTarget(r)
	if not target then
		return
	end
	local a, b = r.car, target.car
	local dist = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
	local dur = math.clamp(dist / 1500, 0.45, 2.5)
	broadcast({ t = "missile", from = r.slot, to = target.slot, dur = dur })
	task.delay(dur, function()
		if state == "race" then
			hitRacer(target, "missile")
		end
	end)
end

-- utilisation d'un bonus (bot ou joueur) ; pos = position déclarée par le joueur
local function useItem(r, item, pos)
	local c = r.car
	if item == "nitro" then
		c.nitro = 1
	elseif item == "boost" then
		c.boostT = math.max(c.boostT or 0, 1.6)
	elseif item == "shield" then
		c.shieldT = 8
	elseif item == "oil" or item == "mine" then
		local x, y, h, a = c.x, c.y, c.h, c.angle
		if pos then
			x, y, h, a = pos.x, pos.y, pos.h, pos.a
		end
		spawnHazard(item, x - math.cos(a) * 45, y - math.sin(a) * 45, h)
	elseif item == "missile" then
		fireMissile(r)
	end
	if r.bot then
		broadcast({ t = "used", slot = r.slot, item = item })
	end
end

-- ------------------------------------------------------------------ rochers
local function smashRock(id)
	if rocksDown[id] == "sent" then
		return
	end
	rocksDown[id] = "sent"
	-- 4 gros débris projetés vers l'avant, sur la route : ils peuvent la bloquer
	local rk = track.features.rocks[id]
	local list = {}
	if rk then
		for k = 1, 4 do
			local di = rk.i + math.floor(rng:NextNumber(2, 11))
			local lat = math.clamp(rk.lat + rng:NextNumber(-70, 70), -track.half * 0.92, track.half * 0.92)
			local x, y, h = track:pointAt(di % track.N, lat)
			table.insert(list, { x = x, y = y, h = h, r = rng:NextNumber(6, 10), k = k })
		end
	end
	debrisByRock[id] = list
	rebuildDebris()
	broadcast({ t = "rock", id = id, down = true, debris = list })
	local race = setupMsg
	task.delay(ROCK_RESPAWN, function()
		if setupMsg == race and rocksDown[id] then
			rocksDown[id] = nil
			debrisByRock[id] = nil
			rebuildDebris()
			broadcast({ t = "rock", id = id, down = false })
		end
	end)
end

-- ------------------------------------------------------------------ bots
local function botPickups(r)
	local c = r.car
	if c.item ~= "" or c.itemRoll > 0 then
		return
	end
	for ri, row in ipairs(track.features.items) do
		local ds = (c.s - row.i * SP + track.L / 2) % track.L - track.L / 2
		if math.abs(ds) < 22 and r.rowLap[ri] ~= c.lap then
			for _, lat in ipairs(row.lats) do
				if math.abs(c.lat - lat) < 26 then
					r.rowLap[ri] = c.lap
					c.itemRoll = 1.6
					r.pending = pickItem(r)
					return
				end
			end
		end
	end
end

local function botHazards(r)
	local c = r.car
	for id, hz in pairs(hazards) do
		local dx, dy = hz.x - c.x, hz.y - c.y
		if dx * dx + dy * dy < 30 * 30 and math.abs(hz.h - c.h) < 25 and (r.hazCd or 0) <= 0 then
			r.hazCd = 1.2
			hitRacer(r, hz.kind)
			if hz.kind == "oil" then
				c.slickT = 1.2
			else
				removeHazard(id)
			end
		end
	end
end

local function stepBots(dt)
	local cars = carList()
	local ref = -math.huge
	for _, r in pairs(racers) do
		if not r.bot and not r.left then
			ref = math.max(ref, progressOf(r))
		end
	end
	if ref == -math.huge then
		ref = nil
	end
	local ctx = {
		cars = cars,
		hazards = {},
		refProgress = ref,
		state = state,
		useItem = function(c)
			local it = c.item
			c.item = ""
			useItem(c.racer, it)
		end,
		missileTarget = function(c)
			return missileTarget(c.racer)
		end,
	}
	for _, hz in pairs(hazards) do
		table.insert(ctx.hazards, hz)
	end
	for _, rk in ipairs(track.features.rocks) do
		if not rocksDown[rk.id] then
			table.insert(ctx.hazards, rk)
		end
	end
	for _, db in ipairs(debrisList) do
		table.insert(ctx.hazards, db)
	end
	local pctx = {
		time = raceTime(),
		laps = Config.LAPS,
		others = cars,
		rocksDown = rocksDown,
		debris = debrisList,
		emit = function(name, data)
			if name == "smash" then
				smashRock(data)
			end
		end,
	}
	for _, r in pairs(racers) do
		if r.bot then
			local c = r.car
			if state == "race" then
				r.hazCd = math.max(0, (r.hazCd or 0) - dt)
				if c.itemRoll > 0 then
					c.itemRoll -= dt
					if c.itemRoll <= 0 then
						c.item = r.pending or "nitro"
						c.itemT = 0
					end
				end
				local inp = AI.input(c, dt, track, ctx)
				CarPhysics.step(c, inp, dt, track, pctx)
				botPickups(r)
				botHazards(r)
				if c.finished and not r.place then
					markFinished(r)
				end
			end
		end
	end
	-- chocs : bots entre eux (deux côtés), bots poussés par les joueurs (un côté)
	for _, a in pairs(racers) do
		if a.bot and not a.left then
			for _, b in pairs(racers) do
				if b ~= a and not b.left then
					if b.bot then
						if a.slot < b.slot then
							CarPhysics.collide(a.car, b.car, false)
						end
					elseif b.hasState then
						CarPhysics.collide(a.car, b.car, true)
					end
				end
			end
		end
	end
end

-- ------------------------------------------------------------------ réseau
local syncAcc = 0
local function sendSync()
	local list = {}
	for _, r in pairs(racers) do
		if not r.left and (r.bot or r.raw) then
			table.insert(list, r)
		end
	end
	local b = buffer.create(#list * REC)
	for k, r in ipairs(list) do
		local off = (k - 1) * REC
		if r.bot then
			CarPhysics.write(b, off, r.car, r.slot)
		else
			buffer.copy(b, off, r.raw, 0, REC)
		end
	end
	CarSync:FireAllClients(b)
end

PlayerState.OnServerEvent:Connect(function(player, b)
	local r = bySlotPlayer[player]
	if not r or typeof(b) ~= "buffer" or buffer.len(b) ~= REC then
		return
	end
	local slot = buffer.readu8(b, 0)
	if slot ~= r.slot then
		return
	end
	local c = r.car
	local _, st = CarPhysics.read(b, 0, {})
	-- garde-fou simple : vitesse plausible
	if math.abs(st.vf) > 2000 or st.x ~= st.x then
		return
	end
	c.x, c.y, c.h, c.angle = st.x, st.y, st.h, st.angle
	c.vx, c.vy, c.vf = st.vx, st.vy, st.vf
	c.idx = math.clamp(st.idx, 0, track.N - 1)
	c.lap = st.lap
	c.s = c.idx * SP
	r.raw = b
	r.hasState = true
end)

RaceEvent.OnServerEvent:Connect(function(player, msg)
	if typeof(msg) ~= "table" then
		return
	end
	if msg.t == "hello" then
		local m = stateMsgFor()
		if m then
			RaceEvent:FireClient(player, m)
		end
		for _, hz in pairs(hazards) do
			RaceEvent:FireClient(player, { t = "hazard", add = { id = hz.id, kind = hz.kind, x = hz.x, y = hz.y, h = hz.h } })
		end
		for id in pairs(rocksDown) do
			RaceEvent:FireClient(player, { t = "rock", id = id, down = true, debris = debrisByRock[id] })
		end
	elseif msg.t == "car" then
		local i = tonumber(msg.car)
		if i and Config.CARS[i] and Progression.owns(player, i) then
			player:SetAttribute("Car", math.floor(i))
		end
	elseif msg.t == "buyCar" or msg.t == "buyCrate" or msg.t == "openCrate" or msg.t == "paint" or msg.t == "profile" then
		Progression.handle(player, msg)
	elseif msg.t == "finish" then
		local r = bySlotPlayer[player]
		if r and state == "race" and r.car.lap >= Config.LAPS - 1 then
			markFinished(r)
		end
	elseif msg.t == "item" then
		local r = bySlotPlayer[player]
		local it = msg.item
		if r and state == "race" and (it == "oil" or it == "mine" or it == "missile") then
			local c = r.car
			local pos = nil
			if typeof(msg.x) == "number" and typeof(msg.y) == "number" then
				local dx, dy = msg.x - c.x, msg.y - c.y
				if dx * dx + dy * dy < 300 * 300 then
					pos = { x = msg.x, y = msg.y, h = c.h, a = c.angle }
				end
			end
			useItem(r, it, pos)
		end
	elseif msg.t == "smash" then
		local r = bySlotPlayer[player]
		local rk = track and track.features.rocks[tonumber(msg.id) or 0]
		if r and rk and state == "race" and rk.id == msg.id then
			local dx, dy = r.car.x - rk.x, r.car.y - rk.y
			if dx * dx + dy * dy < 250 * 250 then
				smashRock(rk.id)
			end
		end
	elseif msg.t == "hazardHit" then
		local hz = hazards[msg.id]
		if hz and hz.kind == "mine" then
			removeHazard(msg.id)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	local r = bySlotPlayer[player]
	if r then
		r.left = true
		bySlotPlayer[player] = nil
		broadcast({ t = "leave", slot = r.slot })
	end
end)

-- ------------------------------------------------------------------ déroulement
local function activePlayers()
	local n = 0
	for _, r in pairs(racers) do
		if not r.bot and not r.left then
			n += 1
		end
	end
	return n
end

local function setupRace()
	track = Track.new(trackIndex)
	racers = {}
	bySlotPlayer = {}
	hazards = {}
	rocksDown = {}
	debrisByRock = {}
	debrisList = {}
	finishCount = 0
	firstPlayerFinish = nil
	firstFinish = nil
	local players = Players:GetPlayers()
	for i = #players, 2, -1 do
		local j = rng:NextInteger(1, i)
		players[i], players[j] = players[j], players[i]
	end
	local total = math.max(Config.MAX_RACERS, #players)
	-- les joueurs partent derrière les bots (comme dans la version Godot)
	local nb = total - #players
	local slots = {}
	for s = 0, total - 1 do
		table.insert(slots, s)
	end
	local list = {}
	for k = 1, nb do
		local car = rng:NextInteger(1, #Config.CARS)
		local r = { slot = slots[k], bot = true, name = Config.BOT_NAMES[(k - 1) % #Config.BOT_NAMES + 1], carIndex = car, color = Config.BOT_COLORS[(k - 1) % #Config.BOT_COLORS + 1], rowLap = {} }
		r.car = CarPhysics.new(car, r.slot, track, { name = r.name, skill = Config.BOT_SKILL * rng:NextNumber(0.96, 1.03), rng = rng })
		table.insert(list, r)
	end
	for k, p in ipairs(players) do
		local car = p:GetAttribute("Car") or 2
		if not Config.CARS[car] or not Progression.owns(p, car) then
			car = 2
		end
		local r = { slot = slots[nb + k], bot = false, player = p, name = p.DisplayName, carIndex = car, color = Progression.paintColor(p, car), userId = p.UserId }
		r.car = CarPhysics.new(car, r.slot, track, { name = r.name, isPlayer = true })
		bySlotPlayer[p] = r
		table.insert(list, r)
	end
	local desc = {}
	for _, r in ipairs(list) do
		racers[r.slot] = r
		r.car.racer = r
		table.insert(desc, { slot = r.slot, name = r.name, car = r.carIndex, color = r.color, bot = r.bot, userId = r.userId })
	end
	startAt = now() + 2.5 + Config.COUNTDOWN
	setupMsg = { t = "setup", track = trackIndex, laps = Config.LAPS, racers = desc, startAt = startAt }
	broadcast(setupMsg)
end

local function results()
	local list = {}
	local order = rankOrder()
	for i, r in ipairs(order) do
		local gain = nil
		if not r.bot and r.player and r.player.Parent then
			gain = Progression.raceResult(r.player, i, #order, r.place ~= nil)
		end
		table.insert(list, {
			gain = gain,
			slot = r.slot,
			name = r.name,
			bot = r.bot,
			place = i,
			time = r.finishTime,
			best = if r.car.bestLap > 0 then r.car.bestLap else nil,
		})
	end
	return list
end

RunService.Heartbeat:Connect(function(dt)
	if state ~= "grid" and state ~= "race" then
		return
	end
	if state == "race" then
		local left = math.min(dt, 0.1)
		while left > 0 do
			local h = math.min(left, 1 / 60)
			stepBots(h)
			left -= h
		end
		for id, hz in pairs(hazards) do
			if now() > hz.untilT then
				removeHazard(id)
			end
		end
	end
	syncAcc += dt
	if syncAcc >= 0.05 then
		syncAcc = 0
		sendSync()
	end
end)

-- ------------------------------------------------------------------ boucle principale
Progression.start()
MapBuilder.setupLook()
MapBuilder.applyLighting(Config.TRACK_LIGHT[trackIndex])

while true do
	-- salle d'attente
	state = "lobby"
	setupMsg = nil
	while #Players:GetPlayers() == 0 do
		task.wait(1)
	end
	lobbyEndsAt = now() + Config.LOBBY_TIME
	broadcast(stateMsgFor())
	task.wait(Config.LOBBY_TIME)
	if #Players:GetPlayers() == 0 then
		continue
	end

	-- circuit suivant (construit s'il manque dans la place)
	trackIndex = Config.ROTATION[rotation]
	rotation = rotation % #Config.ROTATION + 1
	if not MapBuilder.isBuilt(trackIndex) then
		state = "building"
		broadcast(stateMsgFor())
		MapBuilder.build(trackIndex)
	end
	MapBuilder.applyLighting(Config.TRACK_LIGHT[trackIndex])

	-- grille et compte à rebours
	state = "grid"
	setupRace()
	task.wait(math.max(0, startAt - now()))
	state = "race"
	broadcast({ t = "go", startAt = startAt })

	-- course
	local limit = now() + 15 * 60
	while true do
		task.wait(0.25)
		if activePlayers() == 0 then
			break
		end
		local allDone = true
		for _, r in pairs(racers) do
			if not r.bot and not r.left and not r.place then
				allDone = false
			end
		end
		if allDone or now() > limit then
			break
		end
		if firstPlayerFinish and now() - firstPlayerFinish > Config.FINISH_WAIT then
			break
		end
		if firstFinish and now() - firstFinish > Config.FINISH_WAIT_ANY then
			break
		end
	end

	-- résultats
	state = "results"
	broadcast({ t = "results", list = results(), next = Config.ROTATION[rotation] })
	task.wait(Config.RESULTS_TIME)
	racers = {}
	bySlotPlayer = {}
	hazards = {}
end
