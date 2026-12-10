-- Physique arcade des voitures (portage de race.gd : _update_car, respawn, collisions).
-- Partagé : le client simule sa propre voiture, le serveur simule les bots. Unités de simulation.
local Config = require(script.Parent.Config)
local Track = require(script.Parent.Track)

local SPACING = Config.SPACING
local GRAV = Config.GRAV
local GEARS = Config.GEARS

local CarPhysics = {}

local DRIFT_BOOST = { 0.8, 1.3, 1.9 }

function CarPhysics.new(carIndex, slot, track, opts)
	opts = opts or {}
	local c = {
		car = carIndex,
		stats = Config.carStats(carIndex),
		name = opts.name or "?",
		isPlayer = opts.isPlayer == true,
		skill = opts.skill or 1,
		rb = 1,
		x = 0, y = 0, h = 0,
		vx = 0, vy = 0, vh = 0,
		angle = 0, vf = 0, vl = 0,
		idx = 0, s = 0, lat = 0,
		lap = -1, maxLap = -1, lapStart = 0, bestLap = 0, lapTimes = {},
		finished = false, finishTime = 0,
		air = false, airT = 0,
		boostT = 0, shieldT = 0, spinT = 0, spinDir = 1, hitImmune = 0, slickT = 0, padCd = 0,
		nitro = 0.4, nitroOn = false, draft = 0,
		driftOn = false, driftDir = 0, driftT = 0, driftLvl = 0, drifting = false,
		offTrack = false, inBranch = false, bbi = nil, bidx = 0,
		wrongT = 0, gear = 0, rpm = 900, throttle = 0, steer = 0,
		item = "", itemRoll = 0,
		-- IA
		laneOff = (opts.rng and opts.rng:NextNumber(-0.3, 0.3)) or 0,
		laneT = (opts.rng and opts.rng:NextNumber(0, 10)) or 0,
		avoid = 0, avoidT = 0, stuckT = 0, reverseT = 0, aiNitro = 0, itemT = 0,
	}
	CarPhysics.placeOnGrid(c, track, slot)
	return c
end

function CarPhysics.placeOnGrid(c, track, slot)
	local row = slot // 2
	local side = if slot % 2 == 1 then 1 else -1
	local i = (track.N - (6 + row * 7)) % track.N
	local off = side * track.half * 0.42
	local x, y, h = track:pointAt(i, off)
	c.x, c.y, c.h = x, y, h
	c.angle = track.ang[i]
	c.lat = off
	c.idx = i
	c.s = i * SPACING
	c.vx, c.vy, c.vf, c.vl, c.vh = 0, 0, 0, 0, 0
	c.lap, c.maxLap = -1, -1
	c.finished = false
end

function CarPhysics.progress(c, track)
	return c.lap * track.N + c.idx
end

function CarPhysics.respawn(c, track)
	local i = c.idx
	c.x, c.y = track.px[i], track.py[i]
	c.angle = track.ang[i]
	c.vx, c.vy, c.vf, c.vl, c.vh = 0, 0, 0, 0, 0
	c.wrongT = 0
	c.air = false
	c.h = track.hgt[i]
	c.spinT = 0
	c.lat = 0
	c.driftOn = false
	c.driftLvl = 0
	c.hitImmune = 1.5
end

function CarPhysics.spinOut(c, t)
	if c.shieldT > 0 or c.hitImmune > 0 then
		c.shieldT = 0
		return false
	end
	c.spinT = math.max(c.spinT, t)
	c.spinDir = if math.random() < 0.5 then -1 else 1
	c.driftOn = false
	c.driftLvl = 0
	c.hitImmune = t + 0.8
	return true
end

local function endDrift(c, reward, emit)
	if reward and c.driftLvl > 0 then
		c.boostT = math.max(c.boostT, DRIFT_BOOST[c.driftLvl] * c.stats.boost)
		if emit then
			emit("turbo", c.driftLvl)
		end
	end
	c.driftOn = false
	c.driftT = 0
	c.driftLvl = 0
end

local function crossLine(c, dir, ctx)
	if c.finished then
		return
	end
	c.lap += dir
	if dir > 0 and c.lap >= 1 and c.lap > c.maxLap then
		local lt = ctx.time - c.lapStart
		table.insert(c.lapTimes, lt)
		if c.bestLap <= 0 or lt < c.bestLap then
			c.bestLap = lt
		end
		c.lapStart = ctx.time
		if c.lap >= ctx.laps then
			c.finished = true
			c.finishTime = ctx.time
			if ctx.emit then
				ctx.emit("finish", ctx.time)
			end
		elseif ctx.emit then
			ctx.emit("lap", { lap = c.lap, time = lt, last = c.lap == ctx.laps - 1 })
		end
	elseif dir > 0 and c.lap == 0 then
		c.lapStart = ctx.time
	end
	c.maxLap = math.max(c.maxLap, c.lap)
end

-- inp = {throttle, brake, steer, hb (dérapage), nitro}
-- ctx = {time, laps, others = {voitures}, emit = function(nom, données)}
function CarPhysics.step(c, inp, dt, track, ctx)
	local st = c.stats
	local emit = ctx.emit
	c.boostT = math.max(0, c.boostT - dt)
	c.shieldT = math.max(0, c.shieldT - dt)
	c.spinT = math.max(0, c.spinT - dt)
	c.hitImmune = math.max(0, c.hitImmune - dt)
	c.slickT = math.max(0, c.slickT - dt)
	c.padCd = math.max(0, c.padCd - dt)

	local throttle = inp.throttle or 0
	local brk = inp.brake or 0
	local steerIn = inp.steer or 0
	local hb = inp.hb == true
	local nit = inp.nitro == true
	if c.finished and not c.isPlayer then
		throttle = math.min(throttle, 0.6)
	end
	if c.spinT > 0 then
		throttle, nit, steerIn, hb = 0, false, 0, false
	end
	c.steer = steerIn
	local fx, fy = math.cos(c.angle), math.sin(c.angle)
	local baseMx = st.max * (if c.isPlayer then 1 else c.skill * c.rb)
	local mx = baseMx
	local accel = st.accel * (if c.isPlayer then 1 else (0.85 + c.skill * 0.15))

	-- aspiration derrière une autre voiture
	local drafting = false
	if c.vf > 250 and ctx.others then
		for _, o in ipairs(ctx.others) do
			if o ~= c then
				local dx, dy = o.x - c.x, o.y - c.y
				local f = dx * fx + dy * fy
				local l = -dx * fy + dy * fx
				if f > 45 and f < 300 and math.abs(l) < 28 then
					drafting = true
				end
			end
		end
	end
	c.draft = if drafting then math.min(1, c.draft + dt * 2) else math.max(0, c.draft - dt * 1.5)
	mx *= 1 + 0.08 * c.draft
	accel *= 1 + 0.35 * c.draft
	if c.boostT > 0 then
		mx *= 1.28
		accel *= 2.2
	end
	c.nitroOn = nit and c.nitro > 0.01 and throttle > 0 and not c.air
	if c.nitroOn then
		mx *= 1.32 + st.n_pow
		accel *= 1.7
		c.nitro = math.max(0, c.nitro - dt * 0.3 * st.n_drain)
	end
	mx = math.min(mx, baseMx * 1.4)
	if c.offTrack then
		mx *= math.min(0.9, 0.55 * st.offroad)
	end

	local vf = c.vx * fx + c.vy * fy
	local vl = -c.vx * fy + c.vy * fx
	accel *= ({ 1.35, 1.2, 1.08, 0.98, 0.9, 0.84 })[c.gear + 1]
	c.throttle = throttle
	if not c.air then
		if throttle > 0 and vf < mx then
			vf += accel * throttle * dt * (1 - math.max(0, vf) / mx * 0.55)
		end
		if brk > 0 then
			if vf > 5 then
				vf -= 720 * brk * dt
			elseif vf > -mx * 0.35 then
				vf -= accel * 0.55 * dt
			end
		end
		if vf > mx then
			vf -= (vf - mx) * 1.8 * dt
		end
		vf -= vf * (0.35 + (if c.offTrack then 1.6 / st.offroad else 0)) * dt
		if throttle <= 0 and brk <= 0 then
			vf -= math.sign(vf) * math.min(math.abs(vf), 60 * dt)
		end
		vf -= 160 * track:dh_at(c.s) * dt * math.sign(math.cos(c.angle - track.ang[c.idx]))
		vf = math.min(vf, mx * 1.03)
	else
		vf -= vf * 0.05 * dt
	end

	local sp = math.abs(vf)
	local speedFac = math.min(1, sp / 140) * (1 - 0.38 * math.min(1, sp / st.max))
	local hdTurn = st.handling * speedFac
	if c.driftOn then
		if not hb or c.air or c.offTrack or sp < 150 or c.spinT > 0 or vf < 0 then
			if not c.air and c.spinT <= 0 and vf > 0 then
				-- sortie de dérapage : la voiture se réaligne sans perdre sa vitesse
				local vOut = math.sqrt(vf * vf + vl * vl)
				c.angle += math.atan2(vl, vf) * 0.6
				vf = vOut
				vl = 0
			end
			endDrift(c, not (c.offTrack or c.spinT > 0 or sp < 150 or vf < 0), emit)
		end
	elseif hb and not c.air and not c.offTrack and sp > 175 and math.abs(steerIn) > 0.3 and c.spinT <= 0 then
		c.driftOn = true
		c.driftDir = math.sign(steerIn)
		c.driftT = 0
		c.driftLvl = 0
		if emit then
			emit("driftStart", c.driftDir)
		end
	end
	local turn = steerIn * hdTurn * (if vf >= 0 then 1 else -1)
	if c.driftOn then
		-- modèle arcade : on pilote la trajectoire, le nez garde un angle de glisse
		local sRel = math.clamp(steerIn * c.driftDir, -1, 1)
		local v = math.sqrt(vf * vf + vl * vl)
		v -= v * 0.045 * dt
		local m = c.angle + math.atan2(vl, vf)
		m += c.driftDir * hdTurn * (0.8 + (if sRel > 0 then 0.35 * sRel else 0.7 * sRel)) * dt
		local slip = c.driftDir * (0.38 + 0.08 * sRel)
		c.angle = Track.lerpAngle(c.angle, m + slip, math.min(1, dt * 7))
		vf = v * math.cos(m - c.angle)
		vl = v * math.sin(m - c.angle)
		turn = 0
		c.driftT += dt * (1 + 0.4 * math.max(0, sRel)) * st.drift
		local lvl = if c.driftT > 1.9 then 3 elseif c.driftT > 1.1 then 2 elseif c.driftT > 0.5 then 1 else 0
		if lvl > c.driftLvl then
			c.driftLvl = lvl
			if emit then
				emit("driftLevel", lvl)
			end
		end
	elseif hb and not c.air then
		turn *= 1.45
		vf -= vf * 0.9 * dt
	end
	if c.air then
		turn *= 0.55
	end
	c.angle += turn * dt
	if c.spinT > 0 then
		c.angle += c.spinDir * 7.5 * dt * math.min(1, c.spinT)
		vf *= math.exp(-1.2 * dt)
	end
	local grip
	if c.air then
		grip = 0.2
	elseif c.driftOn then
		grip = 0
	elseif hb then
		grip = 1.4
	elseif c.offTrack then
		grip = 3.5
	else
		grip = 7.5 * st.grip
	end
	if c.spinT > 0 then
		grip = 0.7
	end
	if c.slickT > 0 and not c.air then
		grip *= 0.3
	end
	vl *= math.exp(-grip * dt)
	c.drifting = c.driftOn or (math.abs(vl) > 85 and sp > 120 and not c.air)
	if c.driftOn then
		c.nitro = math.min(1, c.nitro + dt * 0.08)
	elseif not c.isPlayer and c.drifting and not c.offTrack then
		c.nitro = math.min(1, c.nitro + dt * 0.1)
	end
	c.nitro = math.min(1, c.nitro + dt * (if c.isPlayer then 0.01 else 0.02) * st.regen)

	local nfx, nfy = math.cos(c.angle), math.sin(c.angle)
	c.vx = nfx * vf - nfy * vl
	c.vy = nfy * vf + nfx * vl
	c.vf, c.vl = vf, vl
	c.x += c.vx * dt
	c.y += c.vy * dt

	-- boîte automatique et régime (pour le son et le HUD)
	if vf < -5 then
		c.gear = 0
		c.rpm = 1000 + math.min(1, -vf / (st.max * 0.35)) * 5200
	else
		local g = c.gear
		local top = st.max * GEARS[g + 1]
		if (vf > top * 0.97 and throttle > 0) or vf > top * 1.03 then
			if g < 5 then
				g += 1
				if emit then
					emit("shift", g)
				end
			end
		elseif g > 0 and vf < st.max * GEARS[g] * 0.8 then
			g -= 1
		end
		c.gear = g
		local rr = math.max(0, vf) / (st.max * GEARS[c.gear + 1])
		local target = 900 + 6700 * math.min(1.05, rr) + (if c.drifting and throttle > 0 then 600 else 0)
		c.rpm += (target - c.rpm) * math.min(1, dt * 14)
	end

	-- position sur le circuit
	local oldIdx = c.idx
	local ni, nd = track:localNearest(c.x, c.y, c.idx, 20, 35)
	if nd > track.half * 2.5 then
		ni, nd = track:globalNearest(c.x, c.y)
	end
	c.idx = ni
	local N = track.N
	if oldIdx > N * 0.75 and c.idx < N * 0.25 then
		crossLine(c, 1, ctx)
	elseif oldIdx < N * 0.25 and c.idx > N * 0.75 then
		crossLine(c, -1, ctx)
	end
	-- embranchements
	local bi, bk, bd = track:branchNear(c.x, c.y)
	local blim = if bi then track:blim(bi) else 0
	local bhw = if bi then track:bhalf(bi) else 0
	c.inBranch = bi ~= nil and bd < blim + 4 and nd > track.half - 10
	c.bbi, c.bidx = bi, bk
	c.offTrack = nd > track.half + 4 and not (bi ~= nil and bd < bhw + 4)
	local pxi, pyi = track.px[c.idx], track.py[c.idx]
	local ta = track.ang[c.idx]
	local along = math.clamp((c.x - pxi) * math.cos(ta) + (c.y - pyi) * math.sin(ta), -SPACING, SPACING)
	c.lat = (c.x - pxi) * -math.sin(ta) + (c.y - pyi) * math.cos(ta)
	c.s = c.idx * SPACING + along

	-- hauteur et sauts sur les bosses
	local gh = if c.inBranch then track:bh_at(bi, bk) else track:h_at(c.s)
	local vAlong = c.vx * math.cos(ta) + c.vy * math.sin(ta)
	-- crevasse : tremplin juste avant, puis pas de sol (on tombe si on n'a pas sauté assez loin)
	local gap = if c.inBranch then nil else track:gapAt(c.s)
	if gap then
		gh -= 400
		if c.h < gh + 400 - 45 then
			c.idx = (gap.i1 + 4) % track.N
			CarPhysics.respawn(c, track)
			c.vf = 0
			if emit then
				emit("fall", gap)
			end
			return
		end
		if not c.air then
			c.air = true
			c.airT = 0
			c.vh = 0
		end
	elseif not c.air and not c.inBranch and vAlong > 0 then
		for _, gp in ipairs(track.features.gaps) do
			local ds = gp.s0 - c.s
			if ds > 0 and ds < 14 then
				-- décollage : plus on va vite, plus on va loin
				c.air = true
				c.airT = 0
				c.vh = track:dh_at(c.s) * vAlong + math.clamp(vAlong * 0.3, 70, 135)
				c.h = gh
				if emit then
					emit("ramp", gp)
				end
			end
		end
	end
	if c.air then
		c.vh -= GRAV * 1.35 * dt
		c.h += c.vh * dt
		c.airT += dt
		local tgt = if math.cos(c.angle - ta) >= 0 then ta else ta + math.pi
		c.angle += Track.angDiff(tgt, c.angle) * math.min(1, dt * 1.6)
		if c.h <= gh then
			local impact = track:dh_at(c.s) * vAlong - c.vh
			c.air = false
			c.h = gh
			c.vh = track:dh_at(c.s) * vAlong
			if emit then
				emit("land", { impact = impact, airT = c.airT })
			end
			c.airT = 0
		end
	else
		local acc = track:ddh_at(c.s) * vAlong * vAlong
		if acc < -GRAV and math.abs(vAlong) > 200 and not c.inBranch then
			c.air = true
			c.airT = 0
			c.vh = math.min(track:dh_at(c.s) * vAlong, 140)
			c.h = gh
		else
			c.h = gh
			c.vh = track:dh_at(c.s) * vAlong
		end
	end

	-- murs (bords du circuit ou parois d'un embranchement)
	local lim = track.half + Config.WALL - 12
	local wpx, wpy, wd, wl = pxi, pyi, nd, lim
	if bi and bd <= blim then
		wd = 0 -- dans le couloir d'un embranchement : pas de mur du circuit
	elseif bi and nd > lim and (bd - blim) < (nd - lim) then
		local b = track.branches[bi]
		wpx, wpy, wd, wl = b.px[bk], b.py[bk], bd, blim
	end
	if wd > wl then
		local nx, ny = (c.x - wpx) / wd, (c.y - wpy) / wd
		c.x = wpx + nx * wl
		c.y = wpy + ny * wl
		local vn = c.vx * nx + c.vy * ny
		if vn > 0 then
			c.vx -= vn * nx * 1.4
			c.vy -= vn * ny * 1.4
			c.vx *= 0.82
			c.vy *= 0.82
			if vn > 60 and c.driftOn then
				c.driftOn = false
				c.driftLvl = 0
				c.driftT = 0
			end
			if emit then
				emit("wall", vn)
			end
		end
	end
	local tdir = if c.inBranch then track.branches[bi].ang[bk] else ta
	local along2 = c.vx * math.cos(tdir) + c.vy * math.sin(tdir)
	c.wrongT = if along2 < -60 then c.wrongT + dt else 0

	-- gros rochers : brisés si on fonce (turbo, nitro, bouclier), sinon on rebondit dessus
	local down = ctx.rocksDown
	if down then
		for _, rk in ipairs(track.features.rocks) do
			if not down[rk.id] then
				local dx, dy = c.x - rk.x, c.y - rk.y
				local d2 = dx * dx + dy * dy
				local R = rk.r + 14
				if d2 < R * R and math.abs(c.h - rk.h) < 35 then
					if c.boostT > 0 or c.nitroOn or c.shieldT > 0 then
						down[rk.id] = true
						c.vf *= 0.9
						if emit then
							emit("smash", rk.id)
						end
					else
						local d = math.max(0.01, math.sqrt(d2))
						local nx, ny = dx / d, dy / d
						c.x = rk.x + nx * R
						c.y = rk.y + ny * R
						local vn = c.vx * nx + c.vy * ny
						if vn < 0 then
							c.vx -= vn * nx * 1.5
							c.vy -= vn * ny * 1.5
							c.vx *= 0.45
							c.vy *= 0.45
							c.driftOn = false
							c.driftLvl = 0
							if emit then
								emit("rock", -vn)
							end
						end
					end
				end
			end
		end
	end

	-- débris de rochers sur la route : on rebondit dessus (moins fort si on fonce)
	if ctx.debris and not c.air then
		local fast = c.boostT > 0 or c.nitroOn or c.shieldT > 0
		for _, db in ipairs(ctx.debris) do
			local dx, dy = c.x - db.x, c.y - db.y
			local d2 = dx * dx + dy * dy
			local R = db.r + 12
			if d2 < R * R and math.abs(c.h - db.h) < 30 then
				local d = math.max(0.01, math.sqrt(d2))
				local nx, ny = dx / d, dy / d
				c.x = db.x + nx * R
				c.y = db.y + ny * R
				local vn = c.vx * nx + c.vy * ny
				if vn < 0 then
					local keep = if fast then 0.85 else 0.6
					c.vx -= vn * nx * 1.3
					c.vy -= vn * ny * 1.3
					c.vx *= keep
					c.vy *= keep
					if emit then
						emit("debris", -vn)
					end
				end
			end
		end
	end

	-- pavés de boost
	if c.padCd <= 0 and not c.air then
		for _, b in ipairs(track.features.boosts) do
			local ds = c.s - b.i * SPACING
			if ds > -25 and ds < 25 and math.abs(c.lat - b.lat) < 42 then
				c.boostT = math.max(c.boostT, 1.2 * st.boost)
				c.padCd = 0.6
				if emit then
					emit("pad", nil)
				end
			end
		end
	end
end

-- Choc entre deux voitures. oneSided = seule `a` est déplacée (voiture distante vue par un client)
function CarPhysics.collide(a, b, oneSided)
	local R = 22
	if math.abs(a.h - b.h) > 20 then
		return 0
	end
	local dx, dy = b.x - a.x, b.y - a.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d >= R * 2 or d < 0.01 then
		return 0
	end
	local ma, mb = a.stats and a.stats.mass or 1, b.stats and b.stats.mass or 1
	local wa = if oneSided then 1 else mb / (ma + mb)
	local wb = ma / (ma + mb)
	local nx, ny = dx / d, dy / d
	local ov = R * 2 - d
	a.x -= nx * ov * wa
	a.y -= ny * ov * wa
	if not oneSided then
		b.x += nx * ov * wb
		b.y += ny * ov * wb
	end
	local rv = ((b.vx or 0) - a.vx) * nx + ((b.vy or 0) - a.vy) * ny
	if rv < 0 then
		local imp = -rv * 0.8
		a.vx -= nx * imp * wa
		a.vy -= ny * imp * wa
		if not oneSided then
			b.vx += nx * imp * wb
			b.vy += ny * imp * wb
		end
		return imp
	end
	return 0
end

-- État compact envoyé sur le réseau : 48 octets par voiture dans un buffer
CarPhysics.REC = 48

function CarPhysics.write(b, off, c, slot)
	local flags = 0
	if c.driftOn then
		flags += 1
	end
	if c.nitroOn then
		flags += 2
	end
	if c.boostT > 0 then
		flags += 4
	end
	if c.shieldT > 0 then
		flags += 8
	end
	if c.finished then
		flags += 16
	end
	if c.spinT > 0 then
		flags += 32
	end
	if c.air then
		flags += 64
	end
	buffer.writeu8(b, off, slot)
	buffer.writeu8(b, off + 1, flags)
	buffer.writei8(b, off + 2, math.clamp(c.lap, -1, 120))
	buffer.writeu8(b, off + 3, c.driftLvl or 0)
	buffer.writeu16(b, off + 4, c.idx)
	buffer.writef32(b, off + 8, c.x)
	buffer.writef32(b, off + 12, c.y)
	buffer.writef32(b, off + 16, c.h)
	buffer.writef32(b, off + 20, c.angle)
	buffer.writef32(b, off + 24, c.vf)
	buffer.writef32(b, off + 28, c.vl)
	buffer.writef32(b, off + 32, c.steer or 0)
	buffer.writef32(b, off + 36, c.rpm or 0)
	buffer.writef32(b, off + 40, c.vx)
	buffer.writef32(b, off + 44, c.vy)
end

-- Lit un enregistrement ; renvoie le numéro de place (slot) et la table remplie
function CarPhysics.read(b, off, into)
	into = into or {}
	local slot = buffer.readu8(b, off)
	local f = buffer.readu8(b, off + 1)
	into.lap = buffer.readi8(b, off + 2)
	into.driftLvl = buffer.readu8(b, off + 3)
	into.idx = buffer.readu16(b, off + 4)
	into.x = buffer.readf32(b, off + 8)
	into.y = buffer.readf32(b, off + 12)
	into.h = buffer.readf32(b, off + 16)
	into.angle = buffer.readf32(b, off + 20)
	into.vf = buffer.readf32(b, off + 24)
	into.vl = buffer.readf32(b, off + 28)
	into.steer = buffer.readf32(b, off + 32)
	into.rpm = buffer.readf32(b, off + 36)
	into.vx = buffer.readf32(b, off + 40)
	into.vy = buffer.readf32(b, off + 44)
	into.driftOn = bit32.btest(f, 1)
	into.nitroOn = bit32.btest(f, 2)
	into.boosting = bit32.btest(f, 4)
	into.shielded = bit32.btest(f, 8)
	into.finished = bit32.btest(f, 16)
	into.spinning = bit32.btest(f, 32)
	into.air = bit32.btest(f, 64)
	return slot, into
end

return CarPhysics
