-- Progression sauvegardée (DataStoreService) : XP et niveaux, pièces, voitures achetées, peintures, caisses,
-- passe de course gratuit (une récompense par niveau). Monnaie du jeu uniquement, pas d'argent réel.
-- Si les DataStores sont indisponibles (Studio sans « Accès aux services API »), tout marche en mémoire.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TC = ReplicatedStorage:WaitForChild("TurboCircuit")
local Config = require(TC.Config)
local RaceEvent = TC:WaitForChild("Remotes"):WaitForChild("RaceEvent")

local Progression = {}

local store = nil
do
	local ok, s = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE)
	end)
	if ok then
		store = s
	else
		warn("[TurboCircuit] DataStore indisponible, progression non sauvegardée :", s)
	end
end

local profiles = {} -- Player -> profil
local loaded = {} -- Player -> true quand le chargement est terminé (sauvegarde autorisée)
local dirty = {}
local rng = Random.new()

local function defaultProfile()
	local cars = {}
	for i, price in ipairs(Config.CAR_PRICE) do
		if price == 0 then
			cars[tostring(i)] = true
		end
	end
	return { v = 1, xp = 0, level = 1, coins = 0, crates = 0, cars = cars, paints = { origine = true }, paint = "origine", races = 0, wins = 0 }
end

-- complète un profil chargé avec les champs ajoutés depuis
local function fix(p)
	local d = defaultProfile()
	for k, v in pairs(d) do
		if p[k] == nil then
			p[k] = v
		end
	end
	for k in pairs(d.cars) do
		p.cars[k] = true
	end
	p.paints.origine = true
	return p
end

local function retry(fn)
	for attempt = 1, 3 do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		warn("[TurboCircuit] DataStore, essai " .. attempt .. " :", res)
		task.wait(attempt * 2)
	end
	return false
end

-- ------------------------------------------------------------------ envoi au client
function Progression.publicData(player)
	local p = profiles[player]
	if not p then
		return nil
	end
	local cars = {}
	for k in pairs(p.cars) do
		table.insert(cars, tonumber(k))
	end
	local paints = {}
	for k in pairs(p.paints) do
		table.insert(paints, k)
	end
	return { xp = p.xp, level = p.level, need = Config.xpForLevel(p.level), coins = p.coins, crates = p.crates, cars = cars, paints = paints, paint = p.paint, races = p.races, wins = p.wins, saved = store ~= nil }
end

local function push(player, extra)
	local d = Progression.publicData(player)
	if d then
		RaceEvent:FireClient(player, { t = "profile", data = d, toast = extra })
	end
end

-- ------------------------------------------------------------------ chargement / sauvegarde
local function load(player)
	local p = nil
	if store then
		local ok, data = retry(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
		if ok then
			p = if type(data) == "table" then fix(data) else defaultProfile()
			loaded[player] = true
		else
			-- lecture impossible : on joue avec un profil vierge mais on ne l'écrit pas (pour ne rien écraser)
			p = defaultProfile()
			warn("[TurboCircuit] profil de " .. player.Name .. " non chargé : sauvegarde désactivée pour cette session")
		end
	else
		p = defaultProfile()
	end
	if not player.Parent then
		return
	end
	profiles[player] = p
	player:SetAttribute("Paint", p.paint)
	player:SetAttribute("Level", p.level)
	push(player)
end

function Progression.save(player)
	local p = profiles[player]
	if not (store and p and loaded[player] and dirty[player]) then
		return
	end
	dirty[player] = nil
	local ok = retry(function()
		store:UpdateAsync("u_" .. player.UserId, function()
			return p
		end)
	end)
	if not ok then
		dirty[player] = true
	end
end

-- ------------------------------------------------------------------ gains
local giveReward

local function addXp(player, amount, toasts)
	local p = profiles[player]
	p.xp += amount
	while p.xp >= Config.xpForLevel(p.level) do
		p.xp -= Config.xpForLevel(p.level)
		p.level += 1
		table.insert(toasts, ("NIVEAU %d !"):format(p.level))
		local rw = Config.PASS[p.level]
		if rw then
			giveReward(player, rw, toasts, "Passe")
		end
	end
	player:SetAttribute("Level", p.level)
end

function giveReward(player, rw, toasts, from)
	local p = profiles[player]
	local prefix = if from then from .. " : " else ""
	if rw.kind == "coins" then
		p.coins += rw.amount
		table.insert(toasts, prefix .. "+" .. Config.rewardText(rw))
	elseif rw.kind == "xp" then
		table.insert(toasts, prefix .. "+" .. Config.rewardText(rw))
		addXp(player, rw.amount, toasts)
	elseif rw.kind == "crate" then
		p.crates += rw.count or 1
		table.insert(toasts, prefix .. "+" .. Config.rewardText(rw))
	elseif rw.kind == "paint" then
		if p.paints[rw.id] then
			p.coins += 200
			table.insert(toasts, prefix .. "peinture déjà possédée : +200 pièces")
		else
			p.paints[rw.id] = true
			table.insert(toasts, prefix .. Config.rewardText(rw))
		end
	elseif rw.kind == "car" then
		local k = tostring(rw.car)
		if p.cars[k] then
			local refund = math.max(300, math.floor(Config.CAR_PRICE[rw.car] / 2))
			p.coins += refund
			table.insert(toasts, prefix .. ("%s déjà possédée : +%d pièces"):format(Config.CARS[rw.car].name, refund))
		else
			p.cars[k] = true
			table.insert(toasts, prefix .. Config.rewardText(rw) .. " débloquée !")
		end
	end
	dirty[player] = true
end

-- fin de course : place (1 = premier), nombre de concurrents, a franchi la ligne ?
function Progression.raceResult(player, place, count, finished)
	local p = profiles[player]
	if not p then
		return nil
	end
	local coins = Config.RACE_COINS[math.clamp(place, 1, #Config.RACE_COINS)]
	local xp = Config.RACE_XP_BASE + Config.RACE_XP_PER_BEATEN * math.max(0, count - place) + (if finished then Config.FINISH_XP else 0)
	if not finished then
		coins = math.floor(coins / 2)
	end
	p.coins += coins
	p.races += 1
	if place == 1 and finished then
		p.wins += 1
	end
	local toasts = {}
	addXp(player, xp, toasts)
	dirty[player] = true
	push(player, toasts)
	task.spawn(Progression.save, player)
	return { xp = xp, coins = coins }
end

function Progression.owns(player, carIndex)
	local p = profiles[player]
	if not p then
		return Config.CAR_PRICE[carIndex] == 0
	end
	return p.cars[tostring(carIndex)] == true
end

function Progression.paintColor(player, carIndex)
	local p = Config.paintById(player:GetAttribute("Paint") or "origine")
	return if p and p.color then p.color else Config.CARS[carIndex].color
end

-- ------------------------------------------------------------------ boutique (appelé par RaceServer)
function Progression.handle(player, msg)
	local p = profiles[player]
	if not p then
		return
	end
	if msg.t == "buyCar" then
		local i = tonumber(msg.car)
		local price = i and Config.CAR_PRICE[i]
		if not price or p.cars[tostring(i)] then
			return
		end
		if p.coins < price then
			push(player, { "Pas assez de pièces" })
			return
		end
		p.coins -= price
		p.cars[tostring(i)] = true
		dirty[player] = true
		player:SetAttribute("Car", i)
		push(player, { Config.CARS[i].name .. " achetée !" })
	elseif msg.t == "buyCrate" then
		if p.coins < Config.CRATE_PRICE then
			push(player, { "Pas assez de pièces" })
			return
		end
		p.coins -= Config.CRATE_PRICE
		p.crates += 1
		dirty[player] = true
		push(player, { "+1 caisse" })
	elseif msg.t == "openCrate" then
		if p.crates <= 0 then
			return
		end
		p.crates -= 1
		local total = 0
		for _, l in ipairs(Config.CRATE_LOOT) do
			total += l.w
		end
		local x = rng:NextNumber() * total
		local pick = Config.CRATE_LOOT[1]
		for _, l in ipairs(Config.CRATE_LOOT) do
			x -= l.w
			if x <= 0 then
				pick = l
				break
			end
		end
		local rw
		if pick.kind == "coins" then
			rw = { kind = "coins", amount = rng:NextInteger(pick.min, pick.max) }
		elseif pick.kind == "xp" then
			rw = { kind = "xp", amount = pick.amount }
		else
			local missing = {}
			for _, pt in ipairs(Config.PAINTS) do
				if not p.paints[pt.id] then
					table.insert(missing, pt.id)
				end
			end
			rw = if #missing > 0 then { kind = "paint", id = missing[rng:NextInteger(1, #missing)] } else { kind = "coins", amount = 400 }
		end
		local toasts = {}
		giveReward(player, rw, toasts, "Caisse")
		push(player, toasts)
	elseif msg.t == "paint" then
		local id = tostring(msg.id)
		if p.paints[id] then
			p.paint = id
			player:SetAttribute("Paint", id)
			dirty[player] = true
			push(player)
		end
	elseif msg.t == "profile" then
		push(player)
	end
end

-- ------------------------------------------------------------------ cycle de vie
function Progression.start()
	Players.PlayerAdded:Connect(load)
	for _, pl in ipairs(Players:GetPlayers()) do
		task.spawn(load, pl)
	end
	Players.PlayerRemoving:Connect(function(pl)
		Progression.save(pl)
		profiles[pl] = nil
		loaded[pl] = nil
		dirty[pl] = nil
	end)
	game:BindToClose(function()
		local n = 0
		for pl in pairs(profiles) do
			n += 1
			task.spawn(function()
				Progression.save(pl)
				n -= 1
			end)
		end
		local t = os.clock()
		while n > 0 and os.clock() - t < 25 do
			task.wait(0.2)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(120)
			for pl in pairs(profiles) do
				task.spawn(Progression.save, pl)
			end
		end
	end)
end

return Progression
