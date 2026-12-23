--!strict
-- Pure economy maths, shared by server (authoritative) and client (price labels).
-- Mirrors cost()/deskCost()/wcps()/wageFor()/reserve() from the original game.

local Config = require(script.Parent.Config)
local PenthouseCatalog = require(script.Parent.PenthouseCatalog)

export type Desk = {
	o: boolean, -- owned (desk built)
	pp: number, -- price paid (refund); -1 = unknown
	w: string?, -- role key, nil = empty
	nm: string, -- custom name
	br: boolean, -- PC crashed
	fx: number, -- reboot hits so far
	ft: number, -- IT auto-fix timer
	cm: number, -- complaining (angry) timer
	slk: number, -- slacking timer
	slt: boolean, -- slacking = asleep (else on phone)
	aw: number, -- away (break / lunch) timer
	ab: boolean, -- away on lunch
	lt: number, -- lunch countdown
	up: number, -- days unpaid
	sk: boolean, -- strike announced
	bt: number, -- chocolate boost timer
	ct: number, -- coffee boost timer
	ms: number, -- [NEW] ran off into the city (runaway intern), seconds until they come back
	bm: number, -- (unused, kept for old saves)
	rd: number, -- (unused, kept for old saves)
	stun: number,
	sl: number, -- slowed (neighbour quit) timer
	bb: number,
	hk: number, -- look seed
}

export type FloorState = { u: boolean, st: number, nc: number, d: { Desk }, mc: number }
-- mc: machines bought on this floor (bit 1 = vending, bit 2 = coffee)

export type State = {
	v: number,
	coins: number,
	best: number,
	sal: number,
	bat: number,
	eq: number,
	day: number,
	tm: number,
	hr: { up: number, sk: boolean }?,
	ot: number,
	nn: number,
	bk: boolean,
	pt: number,
	f10: number?,
	fl: { FloorState },
	ph: { u: boolean, o: { [string]: number }, e: { [string]: number } },
	set: { visitors: string, fp: boolean, mute: boolean, low: boolean? },
	last: number,
	hrStart: boolean?,
	receipts: { string }?,
	daily: { last: number, streak: number },
	tray: { lv: number, n: { number } }, -- tray level and how many of each treat you carry
	mis: { day: number, p: { number }, c: { boolean } }, -- today's missions: progress, claimed
}

local Economy = {}

function Economy.newDesk(owned: boolean): Desk
	return {
		o = owned,
		pp = -1,
		w = nil,
		nm = "",
		br = false,
		fx = 0,
		ft = 0,
		cm = 0,
		slk = 0,
		slt = false,
		aw = 0,
		ab = false,
		lt = 0,
		up = 0,
		sk = false,
		bt = 0,
		ct = 0,
		ms = 0,
		bm = 1,
		rd = 0,
		stun = 0,
		sl = 0,
		bb = 0,
		hk = 1,
	}
end

function Economy.fresh(): State
	local fl = {}
	for i = 1, #Config.Floors do
		local d = {}
		for j = 1, Config.DESKS do
			d[j] = Economy.newDesk(i == 1 and j == 1)
		end
		fl[i] = { u = i == 1, st = 0, nc = 70 + math.random() * 70, d = d, mc = 0 }
	end
	fl[1].d[1].w = "analyst"
	fl[1].d[1].pp = 0
	return {
		v = Config.SaveVersion,
		coins = Config.START_COINS,
		best = Config.START_COINS,
		sal = 1,
		bat = 1,
		eq = 1,
		day = 1,
		tm = Config.START_TIME,
		hr = if Config.HR_AT_START then { up = 0, sk = false } else nil,
		ot = 0,
		nn = 0,
		bk = false,
		pt = 0,
		f10 = nil,
		fl = fl,
		ph = { u = false, o = {}, e = {} },
		set = { visitors = "friends", fp = true, mute = false },
		last = os.time(),
		hrStart = Config.HR_AT_START,
		daily = { last = 0, streak = 0 },
		tray = { lv = 1, n = { 0, 0 } },
		mis = { day = 0, p = { 0, 0, 0 }, c = { false, false, false } },
	}
end

-- Fill in any fields missing from an older save.
function Economy.migrate(s: any): State
	local base = Economy.fresh()
	if type(s) ~= "table" or type(s.fl) ~= "table" or #s.fl ~= #Config.Floors then
		return base
	end
	for k, v in pairs(base :: any) do
		if s[k] == nil and k ~= "hr" and k ~= "f10" and k ~= "hrStart" then
			s[k] = v
		end
	end
	if type(s.mis) ~= "table" or type(s.mis.p) ~= "table" then
		s.mis = base.mis
	end
	if type(s.tray) ~= "table" or type(s.tray.n) ~= "table" then
		s.tray = base.tray
	end
	for i, f in ipairs(s.fl) do
		f.mc = f.mc or 0
		if type(f.d) ~= "table" or #f.d ~= Config.DESKS then
			f.d = base.fl[i].d
		end
		for _, d in ipairs(f.d) do
			for k, v in pairs(Economy.newDesk(false) :: any) do
				if d[k] == nil and k ~= "w" then
					d[k] = v
				end
			end
			d.ms = 0 -- a runaway intern is always back at their desk after a rejoin
		end
	end
	s.ph.o = s.ph.o or {}
	s.ph.e = s.ph.e or {}
	s.set = s.set or base.set
	if s.eq > s.bat then
		s.eq = s.bat
	end
	-- v2: progress no longer runs while you're away. Repair what offline time did to older saves once.
	if (s.v or 1) < 2 then
		for _, f in ipairs(s.fl) do
			for _, d in ipairs(f.d) do
				d.br = false
				d.fx = 0
				d.up = 0
				d.sk = false
				d.cm = 0
			end
		end
		if s.hr then
			s.hr.up = 0
			s.hr.sk = false
		end
		s.v = 2
	end
	-- saves from before "HR at start" get HR once
	if Config.HR_AT_START and not s.hrStart then
		s.hr = s.hr or { up = 0, sk = false }
		s.hrStart = true
	end
	return s :: State
end

-- ===== counts =====
function Economy.count(S: State, fi: number, role: string): number
	local n = 0
	for _, d in ipairs(S.fl[fi].d) do
		if d.w == role then
			n += 1
		end
	end
	return n
end

function Economy.has(S: State, fi: number, role: string): boolean
	for _, d in ipairs(S.fl[fi].d) do
		if d.w == role then
			return true
		end
	end
	return false
end

function Economy.ownedDesks(S: State, fi: number): number
	local n = 0
	for _, d in ipairs(S.fl[fi].d) do
		if d.o then
			n += 1
		end
	end
	return n
end

-- ===== cost curves [CHANGED]: time-based, see Config.Pricing =====
function Economy.anyWorkers(S: State): boolean
	for _, f in ipairs(S.fl) do
		for _, d in ipairs(f.d) do
			if d.w then
				return true
			end
		end
	end
	return false
end

function Economy.hireCost(S: State, role: string, fi: number): number
	if Config.FIRST_WORKER_FREE and role == "analyst" and fi == 1 and not Economy.anyWorkers(S) then
		return 0
	end
	local n = Economy.count(S, fi, role)
	local P, u = Config.Pricing, Config.unit(fi)
	if role == "analyst" then
		return math.ceil(u * P.analyst * (Config.deskGrowth(fi) - 0.02) ^ n)
	elseif role == "pioneer" then
		return math.ceil(u * P.pioneer * P.pioneerGrow ^ n)
	elseif role == "leader" then
		return math.ceil(u * P.leader)
	end
	return math.ceil(u * P.it)
end

local function deskAt(fi: number, k: number): number
	return math.ceil(Config.unit(fi) * Config.Pricing.desk * Config.deskGrowth(fi) ^ math.max(0, k))
end

function Economy.deskCost(S: State, fi: number): number
	return deskAt(fi, Economy.ownedDesks(S, fi) - 1)
end

function Economy.deskRefund(S: State, fi: number, d: Desk): number
	if d.pp >= 0 then
		return d.pp
	end
	return deskAt(fi, Economy.ownedDesks(S, fi) - 2)
end

-- ===== output =====
function Economy.base(S: State, fi: number, role: string): number
	return Config.Roles[role].out * Config.Floors[fi].mult * Config.Salaries[S.sal].mult * Config.PACE
end

function Economy.working(d: Desk): boolean
	return d.w ~= nil and not d.br and d.cm <= 0 and d.slk <= 0 and d.aw <= 0 and d.up < Config.STRIKE and (d.ms or 0) <= 0
end

function Economy.workerCps(S: State, fi: number, d: Desk): number
	if not Economy.working(d) then
		return 0
	end
	local f = S.fl[fi]
	local b = Economy.base(S, fi, d.w :: string)
	if d.w ~= "leader" and Economy.has(S, fi, "leader") then
		b *= 1.2
	end
	if f.st > 50 then
		b *= 1.1
	end
	if d.sl > 0 then
		b *= 0.8
	end
	if d.bt > 0 then
		b *= Config.Treats[1].m
	end
	if (d.ct or 0) > 0 then
		b *= Config.Treats[2].m
	end
	if S.ot > 0 then
		b *= 2
	end
	return b
end

function Economy.floorCps(S: State, fi: number): number
	local f = S.fl[fi]
	if not f.u then
		return 0
	end
	local t = 0
	for _, d in ipairs(f.d) do
		t += Economy.workerCps(S, fi, d)
	end
	return t
end

function Economy.phBonus(S: State, vip: boolean?): number
	local b = 0
	for _, spot in ipairs(PenthouseCatalog.Spots) do
		if spot.vip and not vip then
			continue
		end
		local owned = S.ph.o[spot.key] or 0
		for t = 1, #spot.items do
			if bit32.btest(owned, bit32.lshift(1, t - 1)) then
				b += spot.items[t].bonus or Config.PH_BONUS[t]
			end
		end
	end
	return b
end

-- vipDecor = owns the statue spot pass; vipBoss = owns the VIP pass (+25%)
-- extra = any other bonus share (e.g. 0.2 for two friends in the server)
function Economy.totalCps(S: State, doubleIncome: boolean, vipDecor: boolean?, vipBoss: boolean?, extra: number?): number
	local t = 0
	for fi = 1, #S.fl do
		t += Economy.floorCps(S, fi)
	end
	t *= 1 + Economy.phBonus(S, vipDecor) + (if vipBoss then Config.VIP_INCOME else 0) + (extra or 0)
	if doubleIncome then
		t *= 2
	end
	return t
end

-- ===== wages =====
local function wageBase(role: string): number
	return if role == "it" then 25 else Config.Roles[role].out
end

function Economy.wageFor(S: State, role: string, fi: number): number
	return math.ceil(
		wageBase(role)
			* Config.Floors[fi].mult
			* Config.Salaries[S.sal].mult
			* Config.PACE
			* Config.DAY
			* Config.WAGE_SHARE[S.sal]
	)
end

function Economy.owed(S: State, fi: number, d: Desk): number
	if not d.w then
		return 0
	end
	return math.ceil(Economy.wageFor(S, d.w, fi) * (d.up or 0))
end

function Economy.dailyBill(S: State): number
	local t = 0
	for fi, f in ipairs(S.fl) do
		for _, d in ipairs(f.d) do
			if d.w then
				t += Economy.wageFor(S, d.w, fi)
			end
		end
	end
	return t
end

function Economy.hrWage(S: State): number
	return math.ceil(Config.HR_WAGE_SHARE * Economy.dailyBill(S))
end

function Economy.hrOwed(S: State): number
	if not S.hr then
		return 0
	end
	return math.ceil(Economy.hrWage(S) * S.hr.up)
end

-- Coins that workers close to striking are owed; spending below this triggers a warning.
function Economy.reserve(S: State): number
	local r = 0
	for fi, f in ipairs(S.fl) do
		for _, d in ipairs(f.d) do
			if d.w and d.up >= Config.STRIKE - 2 then
				r += math.ceil(Economy.wageFor(S, d.w, fi) * math.max(Config.STRIKE, d.up))
			end
		end
	end
	if S.hr and S.hr.up >= Config.STRIKE - 2 then
		r += math.ceil(Economy.hrWage(S) * math.max(Config.STRIKE, S.hr.up))
	end
	return r
end

-- ===== misc prices =====
-- [NEW] a floor's vending (i=1) or coffee (i=2) machine
function Economy.machineCost(fi: number, i: number): number
	local P = Config.Pricing
	return math.ceil(Config.unit(fi) * (if i == 1 then P.vending else P.coffee))
end

function Economy.traySize(S: State): number
	return Config.Trays[math.clamp(S.tray.lv, 1, #Config.Trays)]
end

-- price of the next tray upgrade, or nil when maxed
function Economy.trayCost(S: State): number?
	local nxt = S.tray.lv + 1
	local fl = Config.Pricing.trayFloor[nxt]
	if not fl then
		return nil
	end
	return math.max(500, Config.Floors[fl].cost)
end

function Economy.nameCost(S: State): number
	return math.ceil(2500 * 2.5 ^ (S.nn or 0))
end

function Economy.layoffCost(S: State, fi: number, d: Desk): number
	return math.ceil(math.max(S.coins * 0.1, 0.25 * Economy.hireCost(S, d.w :: string, fi)))
end

function Economy.itCallout(fi: number): number
	return math.ceil(Config.unit(fi) * Config.Pricing.itCallout)
end

-- Daily reward: which day of the 7-day cycle comes next, and whether it can be claimed today
function Economy.dailyStatus(S: State, today: number): (boolean, number, number)
	local d = S.daily
	local can = d.last < today
	local streak = if d.last == today - 1 then d.streak + 1 elseif d.last == today then d.streak else 1
	local day = (streak - 1) % #Config.Daily + 1
	return can, streak, day
end

function Economy.dailyReward(day: number, cps: number): number
	local r = Config.Daily[day]
	return math.max(r.min, math.floor(cps * r.seconds))
end

function Economy.bonkGain(S: State, fi: number, slack: boolean, floorCps: number): number
	-- [CHANGED] slacker: 50/100/150/200/250/300% of the floor's income per second by bat tier;
	-- worker: 10% (and it adds stress). Small minimum so Floor 1 still pays.
	local b = Config.Bats[S.eq]
	if slack then
		return math.max(Config.BONK_MIN_SLACK * S.eq, floorCps * b.slack)
	end
	return math.max(Config.BONK_MIN_WORK, floorCps * Config.BONK_WORKER)
end

function Economy.fine(S: State, fi: number, cps: number): number
	local f = Config.FINE_BASE * 4 ^ (fi - 1) + cps * Config.FINE_SECONDS
	return math.floor(math.max(0, math.min(f, S.coins * Config.FINE_MAX_SHARE)))
end

-- ===== [NEW] daily missions =====
-- The same 3 missions all day for a player (seeded by user id + day), different tomorrow.
function Economy.missionsFor(userId: number, day: number): { number }
	local rng = Random.new((userId % 100000) * 7919 + day * 104729)
	local pool = {}
	for i = 1, #Config.Missions do
		pool[i] = i
	end
	local out = {}
	for k = 1, Config.MISSIONS_PER_DAY do
		local pick = rng:NextInteger(k, #pool)
		pool[k], pool[pick] = pool[pick], pool[k]
		out[k] = pool[k]
	end
	return out
end

-- start a fresh set when the day changes
function Economy.missionDay(S: State, today: number)
	if S.mis.day ~= today then
		S.mis = { day = today, p = { 0, 0, 0 }, c = { false, false, false } }
	end
end

-- add progress; returns the slot numbers that just got completed
function Economy.missionTick(S: State, userId: number, today: number, key: string, n: number?): { number }
	Economy.missionDay(S, today)
	local done = {}
	for k, idx in ipairs(Economy.missionsFor(userId, today)) do
		local m = Config.Missions[idx]
		if m.key == key and S.mis.p[k] < m.n then
			S.mis.p[k] = math.min(m.n, S.mis.p[k] + (n or 1))
			if S.mis.p[k] >= m.n then
				table.insert(done, k)
			end
		end
	end
	return done
end

function Economy.missionReward(idx: number, cps: number): number
	local m = Config.Missions[idx]
	return math.max(m.min, math.floor(cps * m.seconds))
end

function Economy.missionText(idx: number): string
	local m = Config.Missions[idx]
	return (string.format(m.text, m.n))
end

return Economy
