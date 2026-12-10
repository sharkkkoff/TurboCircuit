-- Pilotage des bots (portage de race.gd : _ai_input) : trajectoire avec point de corde, vitesse de virage
-- calculée, évitement, dérapages avec mini-turbo, nitro sur les lignes droites et utilisation des bonus.
local Config = require(script.Parent.Config)
local Track = require(script.Parent.Track)
local CarPhysics = require(script.Parent.CarPhysics)

local SPACING = Config.SPACING
local angDiff = Track.angDiff

local AI = {}

local function bendLen(track, i, sgn)
	local tot = 0
	local N = track.N
	for k = 5, 115, 5 do
		local d = angDiff(track.ang[(i + k) % N], track.ang[(i + k - 5) % N])
		if d * sgn < -0.01 and k > 20 then
			break
		end
		tot += d * sgn
	end
	return tot
end

-- ctx = {cars = {toutes les voitures}, hazards = {{x, y}}, refProgress = progression du meilleur joueur,
--        state = "race", rank = function(c) -> place, useItem = function(c), missileTarget = function(c)}
function AI.input(c, dt, track, ctx)
	local N = track.N
	local sp = math.abs(c.vf)
	c.laneT += dt * 0.3
	local fx, fy = math.cos(c.angle), math.sin(c.angle)
	c.avoidT -= dt
	for _, o in ipairs(ctx.cars) do
		if o ~= c then
			local dx, dy = o.x - c.x, o.y - c.y
			local f = dx * fx + dy * fy
			local l = -dx * fy + dy * fx
			if f > 0 and f < 150 and math.abs(l) < 36 and (o.vf or 0) < c.vf + 40 then
				c.avoid = if l > 0 then -0.55 else 0.55
				c.avoidT = 0.9
			elseif o.isPlayer and f > -45 and f < 70 and math.abs(l) < 50 then
				-- un joueur est à côté : on s'écarte au lieu de le pousser
				c.avoid = if l > 0 then -0.45 else 0.45
				c.avoidT = 0.5
			end
		end
	end
	for _, o in ipairs(ctx.hazards or {}) do
		local dx, dy = o.x - c.x, o.y - c.y
		local f = dx * fx + dy * fy
		local l = -dx * fy + dy * fx
		if f > 0 and f < 260 and math.abs(l) < 60 then
			c.avoid = if l > 0 then -0.6 else 0.6
			c.avoidT = 0.8
		end
	end
	local bendAhead = 0
	for k = 10, 60, 10 do
		bendAhead += angDiff(track.ang[(c.idx + k) % N], track.ang[(c.idx + k - 10) % N])
	end
	local apex = math.clamp(bendAhead * 1.3, -0.6, 0.6) * math.min(1, c.skill)
	local lane = math.clamp(c.laneOff * 0.5 + math.sin(c.laneT) * 0.12 + apex + (if c.avoidT > 0 then c.avoid else 0), -0.75, 0.75)
	local look = math.floor(7 + sp / 45)
	local ti = (c.idx + look) % N
	local ta = track.ang[ti]
	local tx = track.px[ti] - math.sin(ta) * lane * track.half
	local ty = track.py[ti] + math.cos(ta) * lane * track.half
	-- en dérapage, on vise avec la direction du mouvement (le nez est volontairement en travers)
	local head = if c.driftOn then math.atan2(c.vy, c.vx) else c.angle
	local err = angDiff(math.atan2(ty - c.y, tx - c.x), head)
	local far = math.floor(14 + sp / 16)
	local maxBend = 0
	for k = 4, far, 4 do
		maxBend = math.max(maxBend, math.abs(angDiff(track.ang[(c.idx + k) % N], track.ang[c.idx])) * (1 - k / (far * 2.2)))
	end
	-- élastique léger : le bot accélère un peu s'il est derrière le meilleur joueur
	local gap = ((ctx.refProgress or CarPhysics.progress(c, track)) - CarPhysics.progress(c, track)) / N
	c.rb = math.clamp(1 + gap * 0.25, 0.97, 1.07)
	local mx = c.stats.max * c.skill * c.rb
	-- vitesse max dans chaque virage à venir, puis vitesse permise compte tenu du freinage
	local hd = c.stats.handling * (if c.driftOn then 1.15 else 1)
	local margin = math.clamp(0.62 + c.skill * 0.3, 0.7, 0.98)
	local decel = 560
	local target = mx * 1.4
	for k = 2, 71, 3 do
		local a0 = track.ang[(c.idx + k) % N]
		local a1 = track.ang[(c.idx + k + 6) % N]
		local kappa = math.abs(angDiff(a1, a0)) / (6 * SPACING)
		local vc = margin * hd / (kappa + 0.38 * hd / c.stats.max)
		local vok = math.sqrt(vc * vc + 2 * decel * k * SPACING)
		target = math.min(target, vok)
	end
	target = math.min(target, mx * 1.25)
	local inp = { throttle = 0, brake = 0, steer = math.clamp(err * 3.2, -1, 1), hb = false, nitro = false }
	if c.vf < target then
		inp.throttle = 1
	elseif c.vf > target + 35 then
		inp.brake = 1
	end
	local bendN = 0
	for k = 10, 40, 10 do
		bendN += angDiff(track.ang[(c.idx + k) % N], track.ang[(c.idx + k - 10) % N])
	end
	if c.driftOn then
		inp.hb = math.abs(bendN) > 0.1 and math.sign(bendN) == c.driftDir and c.driftT < 2.6 and math.abs(err) < 0.5
	elseif c.skill >= 0.95 and sp > 220 and bendLen(track, c.idx, math.sign(bendN)) > 0.75 and math.abs(bendN) > 0.38
		and math.abs(bendN) < 1.3 and not c.offTrack and c.avoidT <= 0 and math.random() < (c.skill - 0.85) * 2 then
		inp.hb = c.steer * math.sign(bendN) > 0.45 and inp.steer * math.sign(bendN) > 0.45
	end
	if maxBend < 0.18 and c.nitro > 0.35 and c.aiNitro <= 0 and math.random() < dt * c.skill * 3 then
		c.aiNitro = 0.8 + c.skill
	end
	if c.aiNitro > 0 then
		c.aiNitro -= dt
		inp.nitro = maxBend < 0.3
	end
	-- bonus
	if c.item ~= "" and c.itemRoll <= 0 and ctx.state == "race" then
		c.itemT += dt
		local use = false
		local it = c.item
		if it == "nitro" then
			use = c.itemT > 0.6
		elseif it == "boost" then
			use = maxBend < 0.12
		elseif it == "shield" then
			use = math.random() < dt * 0.3
		elseif it == "oil" or it == "mine" then
			if c.itemT > 2 and math.random() < dt * 0.4 then
				for _, o in ipairs(ctx.cars) do
					if o ~= c then
						local dx, dy = o.x - c.x, o.y - c.y
						local f = dx * fx + dy * fy
						if f < -130 and f > -430 then
							use = true
						end
					end
				end
			end
		elseif it == "missile" then
			use = ctx.missileTarget and ctx.missileTarget(c) ~= nil and math.random() < dt * 0.6
		end
		if c.itemT > 15 then
			use = true
		end
		if use and ctx.useItem then
			ctx.useItem(c)
			c.itemT = 0
		end
	end
	-- bloqué contre un mur : marche arrière
	if ctx.state == "race" and sp < 25 then
		c.stuckT += dt
	else
		c.stuckT = 0
	end
	if c.stuckT > 1.2 and c.spinT <= 0 then
		c.reverseT = 0.9
		c.stuckT = 0
	end
	if c.reverseT > 0 then
		c.reverseT -= dt
		inp.throttle = 0
		inp.brake = 1
		inp.steer = -inp.steer
	end
	if c.wrongT > 2.5 then
		CarPhysics.respawn(c, track)
	end
	return inp
end

return AI
