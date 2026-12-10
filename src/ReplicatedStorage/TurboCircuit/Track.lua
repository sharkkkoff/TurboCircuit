-- Ligne centrale du circuit, relief et recherches de proximité (portage de track.gd).
-- Tout est en unités de simulation (1 u = 10 cm) ; Track:toWorld convertit en studs.
-- Les index de points vont de 0 à N-1 comme dans la version Godot.
local Config = require(script.Parent.Config)

local SPACING = Config.SPACING
local CELL = 250
local TAU = math.pi * 2

local Track = {}
Track.__index = Track

local function key(gx, gy)
	return (gx + 20000) * 65536 + (gy + 20000)
end

local function catmull(p0, p1, p2, p3, t)
	local t2 = t * t
	local t3 = t2 * t
	local x = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
	local y = 0.5 * ((2 * p1[2]) + (-p0[2] + p2[2]) * t + (2 * p0[2] - 5 * p1[2] + 4 * p2[2] - p3[2]) * t2 + (-p0[2] + 3 * p1[2] - 3 * p2[2] + p3[2]) * t3)
	return { x, y }
end

function Track.angDiff(a, b)
	local d = a - b
	while d > math.pi do
		d -= TAU
	end
	while d < -math.pi do
		d += TAU
	end
	return d
end

local function lerpAngle(a, b, t)
	return a + Track.angDiff(b, a) * t
end
Track.lerpAngle = lerpAngle

function Track.new(index)
	local def = Config.TRACKS[index]
	local self = setmetatable({}, Track)
	self.index = index
	self.def = def
	self.style = Config.TRACK_STYLE[index] or "prairie"
	self.origin = Config.TRACK_ORIGIN[index] or Vector3.zero
	self.half = def.width * 0.5
	self.elev = def.elev
	self.canyon = def.canyon == true

	-- Catmull-Rom (60 échantillons par segment) puis rééchantillonnage tous les SPACING
	local ctrl = def.pts
	local n = #ctrl
	local dense = {}
	for i = 1, n do
		local p0 = ctrl[(i - 2) % n + 1]
		local p1 = ctrl[i]
		local p2 = ctrl[i % n + 1]
		local p3 = ctrl[(i + 1) % n + 1]
		for j = 0, 59 do
			dense[#dense + 1] = catmull(p0, p1, p2, p3, j / 60)
		end
	end
	local px, py = { [0] = dense[1][1] }, { [0] = dense[1][2] }
	local cnt = 1
	local acc = 0
	local D = #dense
	for i = 1, D do
		local a = dense[i]
		local b = dense[i % D + 1]
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local seg = math.sqrt(dx * dx + dy * dy)
		if seg >= 0.0001 then
			local t0 = 0
			while acc + seg * (1 - t0) >= SPACING do
				t0 += (SPACING - acc) / seg
				px[cnt] = a[1] + dx * t0
				py[cnt] = a[2] + dy * t0
				cnt += 1
				acc = 0
			end
			acc += seg * (1 - t0)
		end
	end
	local lx, ly = px[cnt - 1] - px[0], py[cnt - 1] - py[0]
	if math.sqrt(lx * lx + ly * ly) < SPACING * 0.5 then
		px[cnt - 1] = nil
		py[cnt - 1] = nil
		cnt -= 1
	end
	self.px, self.py = px, py
	self.N = cnt
	self.L = cnt * SPACING
	local N = cnt

	self.dv_s0, self.dv_s1, self.dv_d = -1, -1, 0
	if def.dive then
		local dv = def.dive
		self.dv_s0 = self:nearestIdx(dv[1], dv[2]) * SPACING
		self.dv_s1 = self:nearestIdx(dv[3], dv[4]) * SPACING
		self.dv_d = dv[5]
	end

	self.ang, self.hgt, self.grid = {}, {}, {}
	local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
	for i = 0, N - 1 do
		local q = (i + 1) % N
		local o = (i - 1) % N
		self.ang[i] = math.atan2(py[q] - py[o], px[q] - px[o])
		self.hgt[i] = self:h_at(i * SPACING)
		minx = math.min(minx, px[i])
		miny = math.min(miny, py[i])
		maxx = math.max(maxx, px[i])
		maxy = math.max(maxy, py[i])
		local k = key(math.floor(px[i] / CELL), math.floor(py[i] / CELL))
		local arr = self.grid[k]
		if not arr then
			arr = {}
			self.grid[k] = arr
		end
		arr[#arr + 1] = i
	end
	self.minx, self.miny, self.maxx, self.maxy = minx, miny, maxx, maxy

	-- embranchements : polylignes séparées de A à B (grotte-raccourci, route des vignes, corniche)
	self.branches = {}
	if def.cave then
		table.insert(self.branches, self:_buildBranch(def.cave, "cave"))
	end
	if def.vine then
		table.insert(self.branches, self:_buildBranch(def.vine, "vine"))
	end
	if def.ledge then
		table.insert(self.branches, self:_buildBranch(def.ledge, "ledge"))
	end
	self.cave_i0, self.cave_i1 = -1, -1
	if def.bigcave then
		local bc = def.bigcave
		self.cave_i0 = self:nearestIdx(bc[1], bc[2])
		self.cave_i1 = self:nearestIdx(bc[3], bc[4])
	end
	self.features = self:_buildFeatures()
	return self
end

function Track:nearestIdx(x, y)
	local best, bi = math.huge, 0
	for i = 0, self.N - 1 do
		local dx, dy = self.px[i] - x, self.py[i] - y
		local d = dx * dx + dy * dy
		if d < best then
			best = d
			bi = i
		end
	end
	return bi
end

function Track:_buildBranch(cv, kind)
	local A = self:nearestIdx(cv[1], cv[2])
	local B = self:nearestIdx(cv[3], cv[4])
	local K = cv[5]
	local pax, pay = self.px[A], self.py[A]
	local pbx, pby = self.px[B], self.py[B]
	local c1x, c1y = pax + math.cos(self.ang[A]) * K, pay + math.sin(self.ang[A]) * K
	local c2x, c2y = pbx - math.cos(self.ang[B]) * K, pby - math.sin(self.ang[B]) * K
	local rx, ry = {}, {}
	for k = 0, 800 do
		local tt = k / 800
		local u = 1 - tt
		rx[k] = pax * u * u * u + c1x * 3 * u * u * tt + c2x * 3 * u * tt * tt + pbx * tt * tt * tt
		ry[k] = pay * u * u * u + c1y * 3 * u * u * tt + c2y * 3 * u * tt * tt + pby * tt * tt * tt
	end
	local bx, by = { [0] = rx[0] }, { [0] = ry[0] }
	local n = 1
	local acc = 0
	for k = 1, 800 do
		local dx, dy = rx[k] - rx[k - 1], ry[k] - ry[k - 1]
		acc += math.sqrt(dx * dx + dy * dy)
		if acc >= SPACING then
			bx[n] = rx[k]
			by[n] = ry[k]
			n += 1
			acc = 0
		end
	end
	local ba, bh, bg = {}, {}, {}
	for i = 0, n - 1 do
		local q = math.min(i + 1, n - 1)
		local o = math.max(i - 1, 0)
		ba[i] = math.atan2(by[q] - by[o], bx[q] - bx[o])
		local f = i / (n - 1)
		local base = self.hgt[A] + (self.hgt[B] - self.hgt[A]) * f
		if kind == "cave" then
			bh[i] = base - math.sin(f * math.pi) * 18
		elseif kind == "ledge" then
			bh[i] = base - math.sin(f * math.pi) * 40
		else
			bh[i] = base + math.sin(f * math.pi * 3) * 8
		end
		local k = key(math.floor(bx[i] / CELL), math.floor(by[i] / CELL))
		local arr = bg[k]
		if not arr then
			arr = {}
			bg[k] = arr
		end
		arr[#arr + 1] = i
	end
	return { kind = kind, px = bx, py = by, n = n, ang = ba, h = bh, grid = bg, half = cv[6] * 0.5, A = A, B = B }
end

-- Profil en long : somme de sinus + creux de la descente vers la caverne
function Track:_diveT(s)
	if self.dv_s0 < 0 or s < self.dv_s0 or s > self.dv_s1 then
		return -1
	end
	return (s - self.dv_s0) / (self.dv_s1 - self.dv_s0)
end

function Track:h_at(s)
	local h = 0
	local L = self.L
	for _, e in ipairs(self.elev) do
		h += e[1] * math.sin(TAU * e[2] * s / L + e[3])
	end
	local u = self:_diveT(s)
	if u >= 0 then
		h -= self.dv_d * 0.5 * (1 - math.cos(TAU * u))
	end
	return h
end

function Track:dh_at(s)
	local d = 0
	for _, e in ipairs(self.elev) do
		local w = TAU * e[2] / self.L
		d += e[1] * w * math.cos(w * s + e[3])
	end
	local u = self:_diveT(s)
	if u >= 0 then
		local k = TAU / (self.dv_s1 - self.dv_s0)
		d -= self.dv_d * 0.5 * math.sin(TAU * u) * k
	end
	return d
end

function Track:ddh_at(s)
	local d = 0
	for _, e in ipairs(self.elev) do
		local w = TAU * e[2] / self.L
		d -= e[1] * w * w * math.sin(w * s + e[3])
	end
	local u = self:_diveT(s)
	if u >= 0 then
		local k = TAU / (self.dv_s1 - self.dv_s0)
		d -= self.dv_d * 0.5 * math.cos(TAU * u) * k * k
	end
	return d
end

function Track:bendAt(i, span)
	local N = self.N
	return math.abs(Track.angDiff(self.ang[(i + span) % N], self.ang[(i - span) % N]))
end

-- (index, distance) du point le plus proche autour d'un index connu
function Track:localNearest(x, y, idx, back, fwd)
	local N = self.N
	local best, bi = math.huge, idx
	for k = -back, fwd do
		local i = (idx + k) % N
		local dx, dy = self.px[i] - x, self.py[i] - y
		local d = dx * dx + dy * dy
		if d < best then
			best = d
			bi = i
		end
	end
	return bi, math.sqrt(best)
end

function Track:globalNearest(x, y)
	local cx, cy = math.floor(x / CELL), math.floor(y / CELL)
	local best, bi = math.huge, -1
	for r = 1, 5 do
		for gx = cx - r, cx + r do
			for gy = cy - r, cy + r do
				local arr = self.grid[key(gx, gy)]
				if arr then
					for _, i in ipairs(arr) do
						local dx, dy = self.px[i] - x, self.py[i] - y
						local d = dx * dx + dy * dy
						if d < best then
							best = d
							bi = i
						end
					end
				end
			end
		end
		if bi >= 0 and r >= 2 then
			break
		end
	end
	if bi < 0 then
		for i = 0, self.N - 1, 4 do
			local dx, dy = self.px[i] - x, self.py[i] - y
			local d = dx * dx + dy * dy
			if d < best then
				best = d
				bi = i
			end
		end
	end
	return bi, math.sqrt(best)
end

-- Embranchements
function Track:bhalf(bi)
	return self.branches[bi].half
end

function Track:bkind(bi)
	return self.branches[bi].kind
end

function Track:blim(bi)
	local k = self.branches[bi].kind
	if k == "ledge" then
		return self:bhalf(bi) + 8
	end
	return self:bhalf(bi) + (if k == "cave" then Config.WALL * 0.5 else 26) - 12
end

function Track:bh_at(bi, k)
	return self.branches[bi].h[k]
end

-- (embranchement, index, distance) du point d'embranchement le plus proche ; bi = nil si aucun
function Track:branchNear(x, y)
	local cx, cy = math.floor(x / CELL), math.floor(y / CELL)
	local best, bb, bk = math.huge, nil, -1
	for bi, b in ipairs(self.branches) do
		for gx = cx - 1, cx + 1 do
			for gy = cy - 1, cy + 1 do
				local arr = b.grid[key(gx, gy)]
				if arr then
					for _, i in ipairs(arr) do
						local dx, dy = b.px[i] - x, b.py[i] - y
						local d = dx * dx + dy * dy
						if d < best then
							best = d
							bb = bi
							bk = i
						end
					end
				end
			end
		end
	end
	return bb, bk, if bb then math.sqrt(best) else 1e9
end

-- crevasse sous l'abscisse s (sur la piste principale), sinon nil
function Track:gapAt(s)
	for _, gp in ipairs(self.features.gaps) do
		if s >= gp.s0 and s <= gp.s1 then
			return gp
		end
	end
	return nil
end

function Track:inBigCave(i)
	return self.cave_i0 >= 0 and i >= self.cave_i0 and i <= self.cave_i1
end

-- Abscisse curviligne s et décalage latéral par rapport à la piste principale
function Track:sLat(x, y)
	local i = self:globalNearest(x, y)
	local a = self.ang[i]
	local dx, dy = x - self.px[i], y - self.py[i]
	local along = dx * math.cos(a) + dy * math.sin(a)
	return i * SPACING + along, dx * -math.sin(a) + dy * math.cos(a), i
end

-- Point de la piste (index i, décalage latéral lat) en unités de simulation
function Track:pointAt(i, lat)
	i = i % self.N
	local a = self.ang[i]
	return self.px[i] - math.sin(a) * lat, self.py[i] + math.cos(a) * lat, self.hgt[i]
end

-- Conversion unités -> studs (x plan, y plan, hauteur)
function Track:toWorld(x, y, h)
	local S = Config.STUD
	return self.origin + Vector3.new(x * S, h * S, y * S)
end

function Track:fromWorld(v)
	local S = Config.STUD
	local r = v - self.origin
	return r.X / S, r.Z / S, r.Y / S
end

-- Pavés de boost et rangées de boîtes à bonus, placés de façon déterministe
function Track:_buildFeatures()
	local rng = Random.new(self.index * 7919)
	local N = self.N
	local f = { boosts = {}, items = {} }
	local function free(i)
		if i < 40 or i > N - 25 then
			return false
		end
		for _, b in ipairs(self.branches) do
			if math.abs(i - b.A) < 25 or math.abs(i - b.B) < 25 then
				return false
			end
		end
		return true
	end
	-- boîtes : 4 rangées réparties sur le tour
	for _, frac in ipairs({ 0.12, 0.37, 0.62, 0.86 }) do
		local i = math.floor(N * frac)
		while not free(i) do
			i += 7
		end
		local row = { i = i % N, lats = {} }
		for k = -2, 2 do
			table.insert(row.lats, k * self.half * 0.32)
		end
		table.insert(f.items, row)
	end
	-- crevasse (prairie) ou gouffre (canyon) : un tremplin puis un trou sur toute la largeur.
	-- Cherché sur une ligne droite et plate, loin des embranchements, de la grotte et des boîtes.
	f.gaps = {}
	local glen = if self.canyon then 18 else 9
	local function nearItems(i, d)
		for _, row in ipairs(f.items) do
			local di = math.abs(i - row.i)
			if math.min(di, N - di) < d then
				return true
			end
		end
		return false
	end
	local function gapOk(i0, bend, slope, margin)
		for i = i0 - margin, i0 + glen + margin, 3 do
			if not free(i) or self:inBigCave(i) or nearItems(i, 30) then
				return false
			end
			if self:bendAt(i, 6) > bend or math.abs(self:dh_at(i * SPACING)) > slope then
				return false
			end
		end
		return true
	end
	-- loin du départ (voitures groupées), critères relâchés si aucune ligne droite ne convient
	local found = nil
	for _, crit in ipairs({ { 0.05, 0.12, 45 }, { 0.08, 0.2, 35 }, { 0.12, 0.3, 30 } }) do
		for i0 = math.floor(N * 0.3), math.floor(N * 0.9), 3 do
			if gapOk(i0, crit[1], crit[2], crit[3]) then
				found = i0
				break
			end
		end
		if found then
			break
		end
	end
	if found then
		table.insert(f.gaps, { i0 = found, i1 = found + glen, s0 = found * SPACING, s1 = (found + glen) * SPACING, ramp = 7, big = self.canyon })
	end
	-- gros rochers destructibles (turbo, nitro ou bouclier pour les briser), 2 par rangée, une voie libre
	f.rocks = {}
	local function nearGap(i, d)
		for _, gp in ipairs(f.gaps) do
			if i > gp.i0 - gp.ramp - d and i < gp.i1 + d then
				return true
			end
		end
		return false
	end
	local rid = 0
	for _, frac in ipairs({ 0.24, 0.53, 0.78 }) do
		local i = math.floor(N * frac)
		local tries = 0
		while (not free(i) or self:inBigCave(i) or nearItems(i, 25) or nearGap(i, 40)) and tries < 60 do
			i += 5
			tries += 1
		end
		if tries < 60 then
			local open = rng:NextInteger(1, 3)
			for k, fl in ipairs({ -0.55, 0, 0.55 }) do
				if k ~= open then
					rid += 1
					local lat = fl * self.half
					local x, y, h = self:pointAt(i % N, lat)
					table.insert(f.rocks, { id = rid, i = i % N, lat = lat, x = x, y = y, h = h, r = 20 })
				end
			end
		end
	end
	-- boosts : sur les lignes droites, en alternant les côtés
	local last = -9999
	local side = 1
	for i = 60, N - 60, 5 do
		if i - last > N / 9 and self:bendAt(i + 15, 15) < 0.08 and free(i) and not nearGap(i, 15) then
			table.insert(f.boosts, { i = i, lat = side * self.half * (0.2 + rng:NextNumber() * 0.25) })
			side = -side
			last = i
		end
	end
	return f
end

return Track
