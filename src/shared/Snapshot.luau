--!strict
-- Compact state snapshots, server -> owner. Desks are packed into small arrays with a bit field,
-- so a late-game company (10 floors x 12 desks) stays a few KB.
-- The client decodes into a State-shaped table so it can reuse Economy for prices.

local Config = require(script.Parent.Config)
local Economy = require(script.Parent.Economy)

local Snapshot = {}

local ROLE_IDX: { [string]: number } = {}
for i, k in ipairs(Config.RoleOrder) do
	ROLE_IDX[k] = i
end

local F = {
	br = 1, slk = 2, slt = 4, aw = 8, ab = 16, cm = 32, stun = 64, bt = 128, sl = 256, sk = 512, ct = 1024, ms = 2048,
}
Snapshot.Flags = F

local function encDesk(S: Economy.State, d: Economy.Desk): { any }
	local f = 0
	if d.br then f += F.br end
	if d.slk > 0 then f += F.slk end
	if d.slt then f += F.slt end
	if d.aw > 0 then f += F.aw end
	if d.ab then f += F.ab end
	if d.cm > 0 then f += F.cm end
	if d.stun > 0 then f += F.stun end
	if d.bt > 0 then f += F.bt end
	if d.sl > 0 then f += F.sl end
	if d.sk then f += F.sk end
	if (d.ct or 0) > 0 then f += F.ct end
	if (d.ms or 0) > 0 then f += F.ms end
	return {
		if d.o then 1 else 0, if d.w then ROLE_IDX[d.w] else 0, f, math.floor(d.up * 100) / 100, d.hk, d.nm, d.fx,
		math.ceil(d.bt), math.ceil(d.ct or 0),
	}
end

export type Extra = {
	cps: number,
	phB: number,
	loc: { kind: string, level: number, host: number },
	gift: { fi: number, x: number, z: number, t: number }?,
	hrPhase: number,
	passes: { [string]: boolean },
	full: boolean,
}

-- full = include every unlocked floor's desks; otherwise only `curFloor`.
function Snapshot.encode(S: Economy.State, curFloor: number?, extra: Extra): { [string]: any }
	local floors = {}
	for fi, f in ipairs(S.fl) do
		local entry: { any } = { if f.u then 1 else 0, math.floor(f.st * 10) / 10, false, f.mc or 0 }
		if f.u and (extra.full or fi == curFloor) then
			local ds = {}
			for j, d in ipairs(f.d) do
				ds[j] = encDesk(S, d)
			end
			entry[3] = ds
		end
		floors[fi] = entry
	end
	return {
		coins = S.coins,
		best = S.best,
		sal = S.sal,
		bat = S.bat,
		eq = S.eq,
		day = S.day,
		tm = S.tm,
		hr = if S.hr then { S.hr.up, S.hr.sk } else false,
		ot = S.ot,
		nn = S.nn,
		bk = S.bk,
		pt = S.pt,
		tray = S.tray,
		mis = S.mis,
		f10 = S.f10 or false,
		ph = S.ph,
		set = S.set,
		fl = floors,
		x = extra,
	}
end

-- Merge a snapshot into the client's State-shaped mirror (keeps desks of floors not included).
function Snapshot.apply(mirror: any, snap: { [string]: any }): any
	mirror = mirror or Economy.fresh()
	for _, k in ipairs({ "coins", "best", "sal", "bat", "eq", "day", "tm", "ot", "nn", "bk", "pt", "ph", "set", "tray", "mis" }) do
		mirror[k] = snap[k]
	end
	mirror.hr = if snap.hr then { up = snap.hr[1], sk = snap.hr[2] } else nil
	mirror.f10 = if snap.f10 then snap.f10 else nil
	for fi, e in ipairs(snap.fl) do
		local f = mirror.fl[fi]
		f.u = e[1] == 1
		f.st = e[2]
		f.mc = e[4] or 0
		local ds = e[3]
		if ds then
			for j, a in ipairs(ds) do
				local d = f.d[j]
				local fl = a[3]
				d.o = a[1] == 1
				d.w = if a[2] > 0 then Config.RoleOrder[a[2]] else nil
				d.br = bit32.btest(fl, F.br)
				d.slk = if bit32.btest(fl, F.slk) then 1 else 0
				d.slt = bit32.btest(fl, F.slt)
				d.aw = if bit32.btest(fl, F.aw) then 1 else 0
				d.ab = bit32.btest(fl, F.ab)
				d.cm = if bit32.btest(fl, F.cm) then 1 else 0
				d.stun = if bit32.btest(fl, F.stun) then 1 else 0
				d.bt = a[8] or 0
				d.ct = a[9] or 0
				d.ms = if bit32.btest(fl, F.ms) then 1 else 0
				d.sl = if bit32.btest(fl, F.sl) then 1 else 0
				d.sk = bit32.btest(fl, F.sk)
				d.up = a[4]
				d.hk = a[5]
				d.nm = a[6]
				d.fx = a[7]
			end
		end
	end
	mirror.x = snap.x
	return mirror
end

return Snapshot
