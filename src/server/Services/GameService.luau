--!strict
-- The authoritative game. One Session per player: their save state, their tower, where they are,
-- and the simulation (a direct port of sim()/payStep()/dropStep()/bonk() from the original).
-- Clients only ask; every price, timer and payout is decided here.

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Layout = require(Shared.Layout)
local Format = require(Shared.Format)
local Net = require(Shared.Net)
local Snapshot = require(Shared.Snapshot)
local Catalog = require(Shared.PenthouseCatalog)
local DayCycle = require(Shared.DayCycle)

local Services = script.Parent
local DataService = require(Services.DataService)
local PlotService = require(Services.PlotService)
local PenthouseService = require(Services.PenthouseService)
local LeaderboardService = require(Services.LeaderboardService)
local MonetizationService = require(Services.MonetizationService)
local CityService = require(Services.CityService)

type State = Economy.State
type Desk = Economy.Desk

export type Session = {
	player: Player,
	S: State,
	canSave: boolean,
	plot: number,
	loc: { kind: string, level: number, host: number },
	gift: { fi: number, x: number, z: number, t: number }?,
	giftT: number,
	giftGap: number,
	fineCd: number,
	lastSwing: number,
	hrPhase: number,
	bkT: number,
	syncT: number,
	syncN: number,
	silent: boolean,
	cps: number,
	ready: boolean,
	friends: number,
}

local GameService = {}
local sessions: { [Player]: Session } = {}

local NotifyEv = Net.event("Notify")
local StateEv = Net.event("State")
local BonkEv = Net.event("Bonk")
local ActionFn = Net.func("Action")
local RanksFn = Net.func("Ranks")

local function rnd(a: number, b: number): number
	return a + math.random() * (b - a)
end

-- ================= notifications =================
local function notify(s: Session, kind: string, payload: any?)
	if s.silent then
		return
	end
	NotifyEv:FireClient(s.player, kind, payload)
end
local function toast(s: Session, text: string, bad: boolean?)
	notify(s, "toast", { text = text, bad = bad == true })
end

function GameService.get(player: Player): Session?
	return sessions[player]
end
function GameService.byUserId(userId: number): Session?
	local p = Players:GetPlayerByUserId(userId)
	return if p then sessions[p] else nil
end

local function onOwnFloor(s: Session): number?
	if s.loc.kind == "floor" and s.loc.host == s.player.UserId then
		return s.loc.level
	end
	return nil
end

local function passes(s: Session)
	local has = MonetizationService.has
	local pl = s.player
	return {
		double = has(pl, "DoubleIncome"),
		vipDecor = has(pl, "VipDecor"),
		bonk2 = has(pl, "DoubleBonk"),
		auto = has(pl, "AutoBonker"),
		vip = has(pl, "VIP"),
	}
end

-- ================= simulation =================
local function quit(s: Session, fi: number, j: number, unpaid: boolean)
	local f = s.S.fl[fi]
	local d = f.d[j]
	local nm = if d.nm ~= "" then d.nm else Config.Roles[d.w :: string].name
	if onOwnFloor(s) == fi then
		notify(s, "float", { fi = fi, j = j, text = "💢 I QUIT!", color = "ff6b7a" })
		notify(s, "sfx", "error")
	end
	toast(s, if unpaid then string.format("🧳 %s quit on Floor %d: never got paid!", nm, fi) else string.format("😡 %s rage quit!", nm), true)
	d.w = nil
	d.nm = ""
	d.up = 0
	d.sk = false
	d.cm = 0
	d.slk = 0
	d.aw = 0
	d.bb = 2.5
	for _, n in ipairs(Layout.neighbours(j)) do
		f.d[n].sl = 10
	end
end

local function anyWorkers(S: State): boolean
	for _, f in ipairs(S.fl) do
		for _, d in ipairs(f.d) do
			if d.w then
				return true
			end
		end
	end
	return false
end

local function payStep(s: Session, dt: number)
	local S = s.S
	local k = dt / Config.DAY
	if S.hr then
		S.hr.up += k
	end
	local all = {}
	for fi, f in ipairs(S.fl) do
		for j, d in ipairs(f.d) do
			if d.w then
				d.up += k
				table.insert(all, { fi, j, d })
			end
		end
	end
	local hr = S.hr
	if hr and hr.up >= 1 and (hr.up < Config.STRIKE or not Config.HR_CAN_QUIT) then
		local c = Economy.hrOwed(S)
		if S.coins >= c then
			S.coins -= c
			hr.up = 0
			hr.sk = false
		end
	end
	if hr and hr.up < Config.STRIKE then
		local due = {}
		for _, a in ipairs(all) do
			if a[3].up >= 1 then
				table.insert(due, a)
			end
		end
		table.sort(due, function(x, y)
			return Economy.wageFor(S, x[3].w, x[1]) < Economy.wageFor(S, y[3].w, y[1])
		end)
		for _, a in ipairs(due) do
			local c = Economy.owed(S, a[1], a[3])
			if S.coins >= c then
				S.coins -= c
				a[3].up = 0
				a[3].sk = false
			end
		end
	end
	local ns, nq = 0, 0
	for _, a in ipairs(all) do
		local d: Desk = a[3]
		if d.up >= Config.QUIT then
			quit(s, a[1], a[2], true)
			nq += 1
		elseif d.up >= Config.STRIKE and not d.sk then
			d.sk = true
			ns += 1
		end
	end
	if nq > 0 and not anyWorkers(S) then
		notify(s, "info", {
			text = string.format(
				"😡 Everyone quit!\n\nAll your workers walked out because they weren't paid for %d days. Your first new Service Desk Analyst on Floor 1 is FREE, so you can always start earning again.",
				Config.QUIT
			),
		})
	end
	if ns > 0 then
		toast(s, string.format("📢 %d worker%s went on strike (%d days unpaid)! Open Payroll.", ns, if ns > 1 then "s" else "", Config.STRIKE), true)
	end
	if S.hr then
		if S.hr.up >= Config.QUIT and Config.HR_CAN_QUIT then
			S.hr = nil
			toast(s, "👮 HR quit, they were never paid! Re-hire in Payroll.", true)
		elseif S.hr.up >= Config.STRIKE and not S.hr.sk then
			S.hr.sk = true
			toast(s, "👮 HR is unpaid, auto-pay paused until you pay them!", true)
		end
	end
end

local function spawnGift(s: Session, fi: number)
	local spot = Layout.FREE[math.random(1, #Layout.FREE)]
	s.gift = { fi = fi, x = spot.X, z = spot.Z, t = Config.GIFT_LIFETIME }
	s.giftGap = Config.GIFT_GAP
	notify(s, "sfx", "gift")
	toast(s, "🎁 A surprise gift appeared! Grab it in 15s")
end

local function dropStep(s: Session, dt: number)
	if s.giftGap > 0 then
		s.giftGap -= dt
	end
	s.giftT += dt
	if s.giftT >= Config.GIFT_CHECK then
		s.giftT = 0
		local fi = onOwnFloor(s)
		if not s.gift and s.giftGap <= 0 and fi and not s.silent and math.random() < Config.GIFT_CHANCE then
			spawnGift(s, fi)
		end
	end
	local g = s.gift
	if g then
		g.t -= dt
		if g.t <= 0 then
			s.gift = nil
		end
	end
end

local function checkBankrupt(s: Session)
	local S = s.S
	if S.bk or anyWorkers(S) then
		return
	end
	local m = math.huge
	for fi, f in ipairs(S.fl) do
		if f.u and Economy.ownedDesks(S, fi) > 0 then
			m = math.min(m, Economy.hireCost(S, "analyst", fi))
		end
	end
	if S.coins < m then
		S.bk = true
		notify(s, "bankrupt")
	end
end

local function sim(s: Session, dt: number)
	local S = s.S
	local pp = passes(s)
	if S.bk then
		return
	end
	local pt = S.tm
	S.tm += dt / Config.DAY
	if S.tm >= 1 then
		S.tm -= 1
		S.day += 1
	end
	if pt < 0.5 and S.tm >= 0.5 then
		for _, f in ipairs(S.fl) do
			for _, d in ipairs(f.d) do
				if d.w then
					d.lt = rnd(1, 40)
				end
			end
		end
	end
	local night = DayCycle.isNight(S.tm)
	s.fineCd = math.max(0, s.fineCd - dt)
	local cur = onOwnFloor(s)
	for fi, f in ipairs(S.fl) do
		if not f.u then
			continue
		end
		local lead, it = Economy.has(S, fi, "leader"), Economy.has(S, fi, "it")
		f.st = math.max(0, f.st - (if f.st > 50 then 0.8 else 1) * (if lead then 1.5 else 1) * dt)
		f.nc -= dt
		if f.nc <= 0 then
			f.nc = rnd(70, 140)
			local cand = {}
			for j, d in ipairs(f.d) do
				if d.w and not d.br and d.w ~= "it" then
					table.insert(cand, j)
				end
			end
			if #cand > 0 and math.random() < (if it then 0.25 else 0.5) then
				local d = f.d[cand[math.random(1, #cand)]]
				d.br = true
				d.fx = 0
				d.ft = 0
				if cur == fi then
					toast(s, "💥 A PC crashed! Hit it 3x with your bat to reboot (or hire IT).")
					notify(s, "sfx", "error")
				end
			end
		end
		for j, d in ipairs(f.d) do
			d.cm = math.max(0, d.cm - dt)
			d.slk = math.max(0, d.slk - dt)
			d.bt = math.max(0, d.bt - dt)
			d.ct = math.max(0, (d.ct or 0) - dt)
			d.aw = math.max(0, d.aw - dt)
			if d.aw <= 0 then
				d.ab = false
			end
			d.sl = math.max(0, d.sl - dt)
			d.stun = math.max(0, d.stun - dt)
			d.bb = math.max(0, d.bb - dt)
			if d.lt > 0 then
				d.lt -= dt
				if d.lt <= 0 then
					d.lt = 0
					if d.w and not d.br and d.up < Config.STRIKE and d.aw <= 0 then
						d.aw = rnd(18, 26)
						d.ab = true
						d.slk = 0
					end
				end
			end
			if d.w and not d.br and d.aw <= 0 and d.slk <= 0 and d.up < Config.STRIKE then
				if math.random() < dt / (if night then 38 else 60) then
					d.slk = rnd(10, 20)
					d.slt = night or math.random() < 0.2
				elseif math.random() < dt / 150 then
					d.aw = rnd(12, 18)
					d.ab = false
				end
			end
			-- Auto Bonker pass: a robot bonks slackers for you
			if pp.auto and d.w and d.slk > 0 and math.random() < dt / Config.AUTO_BONK_DELAY then
				local g = Economy.bonkGain(S, fi, true, Economy.floorCps(S, fi)) * (if pp.bonk2 then 2 else 1)
				d.slk = 0
				S.coins += g
				if cur == fi then
					notify(s, "bonk", { j = j, gain = g, slack = true, auto = true })
				end
			end
			if d.br and it then
				if d.ft <= 0 then
					d.ft = rnd(3, 5)
				end
				d.ft -= dt
				if d.ft <= 0 then
					d.br = false
					d.fx = 0
					d.ft = 0
				end
			end
		end
	end
	s.cps = Economy.totalCps(S, pp.double, pp.vipDecor, pp.vip, s.friends * Config.FRIEND_BONUS) * CityService.boost()
	S.pt += dt
	S.coins += s.cps * dt
	if S.coins > S.best then
		S.best = S.coins
	end
	S.ot = math.max(0, S.ot - dt)
	payStep(s, dt)
	dropStep(s, dt)
	s.bkT += dt
	if s.bkT > 1 then
		s.bkT = 0
		checkBankrupt(s)
	end
end

-- ================= [NEW] daily missions =================
local function today(): number
	return os.time() // 86400
end

local function mission(s: Session, key: string, n: number?)
	for _, k in ipairs(Economy.missionTick(s.S, s.player.UserId, today(), key, n)) do
		local idx = Economy.missionsFor(s.player.UserId, today())[k]
		toast(s, "🎯 Mission complete: " .. Economy.missionText(idx) .. "! Claim it in 🎯 Missions.")
		notify(s, "sfx", "ding")
	end
end

-- ================= sync =================
local function sync(s: Session, full: boolean)
	Economy.missionDay(s.S, today())
	local cur = if s.loc.kind == "floor" and s.loc.host == s.player.UserId then s.loc.level else nil
	local snap = Snapshot.encode(s.S, cur, {
		cps = s.cps,
		phB = Economy.phBonus(s.S, passes(s).vipDecor),
		loc = s.loc,
		gift = s.gift,
		hrPhase = s.hrPhase,
		passes = passes(s),
		full = full,
		daily = (function()
			local can, streak, day = Economy.dailyStatus(s.S, os.time() // 86400)
			return { can = can, streak = streak, day = day }
		end)(),
		friends = s.friends,
	} :: any)
	-- [NEW] visiting someone's office: send a view-only copy of that one floor
	if s.loc.kind == "floor" and s.loc.host ~= s.player.UserId then
		local host = GameService.byUserId(s.loc.host)
		if host and host.ready then
			snap.visit = Snapshot.encode(host.S, s.loc.level, {
				cps = 0,
				phB = 0,
				loc = s.loc,
				hrPhase = host.hrPhase,
				passes = {},
				full = false,
				name = host.player.DisplayName,
			} :: any)
		end
	end
	StateEv:FireClient(s.player, snap)
end

local function updateLeaderstats(s: Session)
	local ls = s.player:FindFirstChild("leaderstats")
	if not ls then
		return
	end
	local c = ls:FindFirstChild("Coins") :: StringValue?
	local f = ls:FindFirstChild("Floor") :: IntValue?
	if c then
		c.Value = Format.num(s.S.coins)
	end
	if f then
		local top = 0
		for i, fl in ipairs(s.S.fl) do
			if fl.u then
				top = i
			end
		end
		f.Value = top
	end
end

-- ================= movement =================
local function hrp(player: Player): BasePart?
	local ch = player.Character
	return if ch then ch:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function teleport(s: Session, cf: CFrame, loc: { kind: string, level: number, host: number })
	notify(s, "fade")
	task.delay(0.35, function()
		local ch = s.player.Character
		if ch then
			ch:PivotTo(cf + Vector3.new(0, 3, 0))
		end
		s.loc = loc
		sync(s, true)
	end)
end

function GameService.goLevel(s: Session, level: number)
	local plotCF = PlotService.plotCFrame(s.plot)
	local uid = s.player.UserId
	if level == #Config.Floors + 1 then
		local cf = PenthouseService.arrivalCFrame(plotCF)
		teleport(s, cf, { kind = "ph", level = level, host = uid })
		return
	end
	local lcf = Layout.levelCFrame(plotCF, level)
	local pos = Layout.toWorld(lcf, Layout.ARRIVE.X, 0, Layout.ARRIVE.Z)
	teleport(s, CFrame.lookAt(pos, pos + lcf.RightVector), { kind = if level == 0 then "lobby" else "floor", level = level, host = uid })
end

function GameService.goHome(s: Session)
	GameService.goLevel(s, 0)
end

-- ================= bonking =================
local function busted(s: Session, fi: number, slack: boolean)
	if s.fineCd > 0 or (slack and not Config.FINE_SLACKERS) or passes(s).vip then
		return
	end
	local root = hrp(s.player)
	if not root then
		return
	end
	local lcf = Layout.levelCFrame(PlotService.plotCFrame(s.plot), fi)
	local lp = lcf:PointToObjectSpace(root.Position) / Layout.M
	local P = Vector3.new(lp.X, 0, lp.Z)
	local t = workspace:GetServerTimeNow()
	local by = 0
	for i = 1, Config.CamCount[fi] do
		if (Layout.camSpot(i, t) - P).Magnitude < Config.CAM_RADIUS then
			by = 1
			break
		end
	end
	if by == 0 and s.S.hr then
		local pos, dir = Layout.hrAt(t + s.hrPhase)
		local off = P - pos
		local dd = off.Magnitude
		if dd < Layout.HR_SIGHT and off:Dot(dir) / math.max(dd, 0.01) > 0.5 then
			by = 2
		end
	end
	if by == 0 then
		return
	end
	local fine = Economy.fine(s.S, fi, s.cps)
	if fine <= 0 then
		return
	end
	s.S.coins -= fine
	s.fineCd = Config.FINE_COOLDOWN
	notify(s, "sfx", "alarm")
	if by == 2 then
		notify(s, "scold")
	end
	toast(s, (if by == 1 then "📹 Caught on camera! Small fine: -" else "👮 HR saw that! Small fine: -") .. Format.num(fine) .. " 💰 (bonking slackers is allowed)", true)
end

local function bonk(s: Session, fi: number, j: number)
	local S = s.S
	local f = S.fl[fi]
	local d = f.d[j]
	local slack = d.slk > 0
	local g = Economy.bonkGain(S, fi, slack, Economy.floorCps(S, fi)) * (if passes(s).bonk2 then 2 else 1)
	if slack then
		d.slk = 0
		mission(s, "bonk", 1)
	else
		f.st = math.min(100, f.st + (if Economy.has(S, fi, "leader") then 1.2 else 2))
	end
	S.coins += g
	d.stun = 0.8
	notify(s, "bonk", { j = j, gain = g, slack = slack })
	busted(s, fi, slack)
	if not slack then
		local work = {}
		for i, x in ipairs(f.d) do
			if x.w then
				table.insert(work, i)
			end
		end
		if f.st >= 100 then
			if math.random() < 0.05 and #work > 0 then
				quit(s, fi, work[math.random(1, #work)], false)
			end
		elseif f.st >= 86 and math.random() < 0.1 then
			local ok = {}
			for _, i in ipairs(work) do
				if not f.d[i].br and f.d[i].cm <= 0 then
					table.insert(ok, i)
				end
			end
			if #ok > 0 then
				f.d[ok[math.random(1, #ok)]].cm = 6
			end
		end
	end
end

local function nearDesk(s: Session, fi: number, j: number, range: number): boolean
	local root = hrp(s.player)
	if not root then
		return false
	end
	local lcf = Layout.levelCFrame(PlotService.plotCFrame(s.plot), fi)
	local sp = Layout.seatPos(j)
	local wpos = Layout.toWorld(lcf, sp.X, 2.5, sp.Z)
	return (root.Position - wpos).Magnitude <= range
end

BonkEv.OnServerEvent:Connect(function(player: Player, j: any)
	local s = sessions[player]
	if not s or not s.ready or type(j) ~= "number" then
		return
	end
	j = math.floor(j)
	local fi = onOwnFloor(s)
	if not fi or j < 1 or j > Config.DESKS then
		return
	end
	local now = os.clock()
	if now - s.lastSwing < Config.SWING_TIME * 0.8 then
		return
	end
	s.lastSwing = now
	if not nearDesk(s, fi, j, Config.BONK_RANGE) then
		return
	end
	local d = s.S.fl[fi].d[j]
	if not d.o or (d.ms or 0) > 0 then
		return
	end
	if d.br then
		d.fx += 1
		notify(s, "fix", { j = j, n = d.fx })
		if d.fx >= Config.FIX_HITS then
			d.br = false
			d.fx = 0
			d.ft = 0
			toast(s, "PC rebooted ✅")
		end
		return
	end
	if not d.w then
		return
	end
	if d.aw > 0 then
		toast(s, if d.ab then "🍔 On lunch break, not at their desk" else "☕ On a break, not at their desk")
		return
	end
	if d.up >= Config.STRIKE then
		toast(s, "📢 On strike! Bonking does nothing. Open Payroll to pay them.", true)
		notify(s, "float", { fi = fi, j = j, text = "📢 Pay us!", color = "ff8a95" })
		return
	end
	bonk(s, fi, j)
end)

-- ================= actions =================


local function spend(s: Session, c: number): boolean
	if s.S.coins < c then
		return false
	end
	s.S.coins -= c
	return true
end

local function desk(s: Session, fi: any, j: any): (Desk?, number, number)
	if type(fi) ~= "number" or type(j) ~= "number" then
		return nil, 0, 0
	end
	fi, j = math.floor(fi), math.floor(j)
	if fi < 1 or fi > #Config.Floors or j < 1 or j > Config.DESKS then
		return nil, 0, 0
	end
	return s.S.fl[fi].d[j], fi, j
end

local function resetWorker(d: Desk, role: string?)
	d.w = role
	d.nm = ""
	d.up = 0
	d.sk = false
	d.aw = 0
	d.ab = false
	d.slk = 0
	d.bt = 0
	d.ct = 0
	d.ms = 0
	d.rd = 0
	d.cm = 0
	d.lt = 0
	d.hk = math.random(1, 1e6)
end

local A: { [string]: (Session, ...any) -> (boolean, string?) } = {}

-- desk-side actions need you standing on that floor
local function here(s: Session, fi: number): boolean
	return onOwnFloor(s) == fi
end

A.BuildDesk = function(s, fi, j)
	local d, f, k = desk(s, fi, j)
	if not d or d.o or not here(s, f) then
		return false
	end
	local c = Economy.deskCost(s.S, f)
	if not spend(s, c) then
		return false, "Need " .. Format.num(c) .. " 💰 to build this desk"
	end
	d.o = true
	d.pp = c
	notify(s, "sfx", "build")
	mission(s, "desk", 1)
	return true, "Desk built 🖥️"
end

A.Hire = function(s, fi, j, role)
	local d, f = desk(s, fi, j)
	if not d or not d.o or d.w or type(role) ~= "string" or not Config.Roles[role] then
		return false
	end
	if Economy.count(s.S, f, role) >= Config.Roles[role].limit then
		return false, "Limit reached for this floor"
	end
	local c = Economy.hireCost(s.S, role, f)
	if not spend(s, c) then
		return false, "Not enough coins"
	end
	resetWorker(d, role)
	s.S.bk = false
	notify(s, "sfx", "cash")
	mission(s, "hire", 1)
	return true, "🎉 " .. Config.Roles[role].name .. " hired!"
end

A.Fire = function(s, fi, j, clean)
	local d, f = desk(s, fi, j)
	if not d or not d.w then
		return false
	end
	if clean then
		local t = Economy.layoffCost(s.S, f, d) + Economy.owed(s.S, f, d)
		if not spend(s, t) then
			return false, "Not enough coins for severance"
		end
	else
		local fl = s.S.fl[f]
		fl.st = math.max(fl.st, 80)
		toast(s, "Rumours of layoffs! Stress jumps to 80%", true)
	end
	resetWorker(d, nil)
	return true, "Worker let go"
end

A.SellDesk = function(s, fi, j)
	local d, f = desk(s, fi, j)
	if not d or not d.o or d.w or Economy.ownedDesks(s.S, f) < 2 then
		return false
	end
	local r = Economy.deskRefund(s.S, f, d)
	s.S.coins += r
	d.o = false
	d.pp = -1
	d.br = false
	d.fx = 0
	d.ft = 0
	notify(s, "sfx", "cash")
	return true, "🖥️ Desk sold: +" .. Format.num(r) .. " 💰"
end

-- ===== [NEW] machines, tray and treats =====
local function nearMachine(s: Session, fi: number, i: number): boolean
	local root = hrp(s.player)
	if not root then
		return false
	end
	local lcf = Layout.levelCFrame(PlotService.plotCFrame(s.plot), fi)
	local m = Layout.MACHINES[i]
	return (root.Position - Layout.toWorld(lcf, m.X, 3, m.Z)).Magnitude <= 16
end

local function machineArg(s: Session, i: any): (number?, number?)
	local fi = onOwnFloor(s)
	if not fi or type(i) ~= "number" or not Config.Treats[i] or not nearMachine(s, fi, i) then
		return nil, nil
	end
	return fi, i
end

-- What you carry, visible to everyone: one treat = it's in your hand (a coffee cup or a chocolate bar),
-- two or more = a serving tray held in front of you with every cup and bar on it.
local function treatPart(m: Model, i: number, cf: CFrame, anchor: BasePart)
	local function piece(size: Vector3, color: Color3, at: CFrame, shape: Enum.PartType?, mat: Enum.Material?)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CFrame = at
		p.Parent = m
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = p, anchor
		w.Parent = p
	end
	local up = CFrame.Angles(0, 0, math.rad(90)) -- cylinder standing upright
	if i == 2 then -- coffee: white cup, sleeve, lid
		piece(Vector3.new(0.7, 0.45, 0.45), Color3.new(1, 1, 1), cf * CFrame.new(0, 0.35, 0) * up, Enum.PartType.Cylinder)
		piece(Vector3.new(0.25, 0.48, 0.48), Color3.fromHex("a0703c"), cf * CFrame.new(0, 0.3, 0) * up, Enum.PartType.Cylinder)
		piece(Vector3.new(0.08, 0.5, 0.5), Color3.fromHex("2b2b2b"), cf * CFrame.new(0, 0.73, 0) * up, Enum.PartType.Cylinder)
	else -- chocolate bar in a red wrapper
		piece(Vector3.new(0.55, 0.12, 0.28), Color3.fromHex("5a3220"), cf * CFrame.new(0, 0.07, 0))
		piece(Vector3.new(0.35, 0.14, 0.3), Color3.fromHex("d62828"), cf * CFrame.new(0.12, 0.08, 0))
	end
end

local function trayVisual(s: Session)
	local ch = s.player.Character
	if not ch then
		return
	end
	local old = ch:FindFirstChild("SnackTray")
	if old then
		old:Destroy()
	end
	local T = s.S.tray
	local total = T.n[1] + T.n[2]
	if total <= 0 then
		return
	end
	local m = Instance.new("Model")
	m.Name = "SnackTray"
	if total == 1 then
		-- a single treat sits in your right hand
		local hand = (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm")) :: BasePart?
		if not hand then
			return
		end
		local i = if T.n[2] > 0 then 2 else 1
		local cf = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - 0.1, -0.15)
		treatPart(m, i, CFrame.new(cf.Position) * (hand.CFrame - hand.CFrame.Position), hand)
	else
		-- a tray in front of your chest
		local root = ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local tray = Instance.new("Part")
		tray.Name = "Tray"
		tray.Size = Vector3.new(2.4, 0.12, 1.7)
		tray.Color = Color3.fromHex("c3c9d0")
		tray.Material = Enum.Material.Metal
		tray.CanCollide, tray.CanQuery, tray.CanTouch, tray.Massless = false, false, false, true
		tray.CFrame = root.CFrame * CFrame.new(0, 0.35, -1.45)
		tray.Parent = m
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = tray, root
		w.Parent = tray
		local rim = Instance.new("Part")
		rim.Size = Vector3.new(2.5, 0.2, 1.8)
		rim.Color = Color3.fromHex("9aa1a8")
		rim.Material = Enum.Material.Metal
		rim.Transparency = 0.6
		rim.CanCollide, rim.CanQuery, rim.CanTouch, rim.Massless = false, false, false, true
		rim.CFrame = tray.CFrame * CFrame.new(0, 0.05, 0)
		rim.Parent = m
		local rw = Instance.new("WeldConstraint")
		rw.Part0, rw.Part1 = rim, tray
		rw.Parent = rim
		-- up to 12 treats in a 4 x 3 grid: coffees first, then chocolate
		local k = 0
		for i = 2, 1, -1 do
			for _ = 1, T.n[i] do
				local col, row = k % 4, k // 4
				treatPart(m, i, tray.CFrame * CFrame.new(-0.85 + col * 0.57, 0.06, -0.55 + row * 0.55), tray)
				k += 1
			end
		end
	end
	m.Parent = ch
end

-- [NEW] bins next to the machines: throw away everything on your tray
local function nearBin(s: Session, fi: number, i: number): boolean
	local root = hrp(s.player)
	if not root then
		return false
	end
	local lcf = Layout.levelCFrame(PlotService.plotCFrame(s.plot), fi)
	local b = Layout.BINS[i]
	return (root.Position - Layout.toWorld(lcf, b.X, 3, b.Z)).Magnitude <= 14
end

A.EmptyTray = function(s, i)
	local fi = onOwnFloor(s)
	if not fi or type(i) ~= "number" or not Layout.BINS[i] or not nearBin(s, fi, i) then
		return false
	end
	local T = s.S.tray
	if T.n[1] + T.n[2] <= 0 then
		return false
	end
	T.n[1], T.n[2] = 0, 0
	trayVisual(s)
	notify(s, "sfx", "pop")
	return true, "🗑️ Tray emptied"
end

A.BuyMachine = function(s, i)
	local fi
	fi, i = machineArg(s, i)
	if not fi then
		return false
	end
	local f = s.S.fl[fi]
	local bitv = if i == 1 then 1 else 2
	if bit32.btest(f.mc, bitv) then
		return false
	end
	if not spend(s, Economy.machineCost(fi, i)) then
		return false, "Not enough coins"
	end
	f.mc += bitv
	notify(s, "sfx", "cash")
	local tr = Config.Treats[i]
	return true, string.format("%s %s installed on Floor %d!", tr.emoji, tr.machine, fi)
end

-- take `n` treats from this floor's machine (n = "fill" fills the tray)
A.TakeTreat = function(s, i, n)
	local fi
	fi, i = machineArg(s, i)
	if not fi then
		return false
	end
	local bitv = if i == 1 then 1 else 2
	if not bit32.btest(s.S.fl[fi].mc, bitv) then
		return false
	end
	local T = s.S.tray
	local room = Economy.traySize(s.S) - T.n[1] - T.n[2]
	local want = if n == "fill" then room else math.min(1, room)
	local tr = Config.Treats[i]
	want = math.min(want, math.floor(s.S.coins / tr.price))
	if room <= 0 then
		return false, "Your tray is full. Give treats to workers first!"
	end
	if want <= 0 or not spend(s, want * tr.price) then
		return false, "Not enough coins"
	end
	T.n[i] += want
	trayVisual(s)
	notify(s, "sfx", "pop")
	return true, string.format("%s x%d on your tray", tr.emoji, want)
end

A.UpgradeTray = function(s, i)
	local fi
	fi, i = machineArg(s, i)
	if not fi then
		return false
	end
	local c = Economy.trayCost(s.S)
	if not c then
		return false
	end
	if not spend(s, c) then
		return false, "Not enough coins"
	end
	s.S.tray.lv += 1
	notify(s, "sfx", "cash")
	return true, string.format("🍽️ Bigger tray: carry %d treats", Economy.traySize(s.S))
end

A.GiveTreat = function(s, fi, j, i)
	local d, f = desk(s, fi, j)
	if not d or not d.w or type(i) ~= "number" or not Config.Treats[i] then
		return false
	end
	if onOwnFloor(s) ~= f or not nearDesk(s, f, j, 18) then
		return false, "Walk over to them first"
	end
	if d.aw > 0 or d.br or d.up >= Config.STRIKE or (d.ms or 0) > 0 then
		return false, "They can't take it right now"
	end
	local T = s.S.tray
	if T.n[i] <= 0 then
		return false, "Get one from the machine first"
	end
	T.n[i] -= 1
	trayVisual(s)
	local tr = Config.Treats[i]
	if i == 1 then
		d.bt = tr.t
	else
		d.ct = tr.t
	end
	d.slk = 0
	notify(s, "treat", { fi = f, j = j, i = i })
	mission(s, if i == 1 then "choc" else "coffee", 1)
	mission(s, "treat", 1)
	return true, string.format("%s %s: +%d%% for %d min", tr.emoji, tr.name, math.floor((tr.m - 1) * 100 + 0.5), tr.t // 60)
end

A.Name = function(s, fi, j, text)
	local d = desk(s, fi, j)
	if not d or not d.w or type(text) ~= "string" then
		return false
	end
	text = string.sub(string.gsub(text, "^%s+", ""), 1, 14)
	if text == "" then
		return false
	end
	local c = Economy.nameCost(s.S)
	if s.S.coins < c then
		return false, "Not enough coins"
	end
	-- Roblox requires filtering any player-typed text that is shown in game
	local ok, filtered = pcall(function()
		local res = TextService:FilterStringAsync(text, s.player.UserId)
		return res:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return false, "Name check failed, try again"
	end
	s.S.coins -= c
	s.S.nn += 1
	d.nm = filtered
	return true, "Name saved"
end

A.FixIT = function(s, fi, j)
	local d, f = desk(s, fi, j)
	if not d or not d.br then
		return false
	end
	local c = Economy.itCallout(f)
	if not spend(s, c) then
		return false, "IT callout costs " .. Format.num(c) .. " 💰"
	end
	d.br = false
	d.fx = 0
	d.ft = 0
	return true, "🛠️ IT fixed it remotely (-" .. Format.num(c) .. ")"
end

local function payDesk(s: Session, fi: number, d: Desk): number
	if not d.w or d.up <= 0 then
		return 0
	end
	local c = Economy.owed(s.S, fi, d)
	if s.S.coins < c then
		return 0
	end
	s.S.coins -= c
	d.up = 0
	d.sk = false
	return c
end

A.PayOne = function(s, fi, j)
	local d, f = desk(s, fi, j)
	if not d then
		return false
	end
	local c = payDesk(s, f, d)
	if c > 0 then
		notify(s, "sfx", "cash")
		return true, "Paid " .. Format.num(c) .. " 💰 ✅"
	end
	return false, "Not enough coins"
end

A.PayAll = function(s, only)
	local S = s.S
	local n, sum = 0, 0
	if only == nil and S.hr and S.hr.up > 0 then
		local c = Economy.hrOwed(S)
		if S.coins >= c then
			S.coins -= c
			S.hr.up = 0
			S.hr.sk = false
			n += 1
			sum += c
		end
	end
	local l = {}
	for fi, f in ipairs(S.fl) do
		if only ~= nil and only ~= fi then
			continue
		end
		for _, d in ipairs(f.d) do
			if d.w and d.up > 0 then
				table.insert(l, { fi, d })
			end
		end
	end
	table.sort(l, function(a, b)
		return a[2].up > b[2].up
	end)
	for _, e in ipairs(l) do
		local c = payDesk(s, e[1], e[2])
		if c > 0 then
			n += 1
			sum += c
		end
	end
	if n > 0 then
		notify(s, "sfx", "cash")
		return true, string.format("Paid %d for %s 💰 ✅", n, Format.num(sum))
	end
	return false, "Nothing paid (no one owed, or not enough coins)"
end

A.PayHR = function(s)
	local S = s.S
	if not S.hr or S.hr.up <= 0 then
		return false
	end
	local c = Economy.hrOwed(S)
	if not spend(s, c) then
		return false, "Not enough coins"
	end
	S.hr.up = 0
	S.hr.sk = false
	return true, "Paid HR " .. Format.num(c) .. " 💰 ✅"
end

A.HireHR = function(s)
	if s.S.hr then
		return false
	end
	if not spend(s, Config.HR_COST) then
		return false, "Not enough coins"
	end
	s.S.hr = { up = 0, sk = false }
	return true, "👮 HR hired! Workers now get paid automatically."
end

A.FireHR = function(s)
	if not s.S.hr then
		return false
	end
	s.S.coins -= math.min(s.S.coins, Economy.hrOwed(s.S))
	s.S.hr = nil
	return true, "👮 HR has left the building."
end

A.BuySalary = function(s, i)
	if type(i) ~= "number" or i ~= s.S.sal + 1 or not Config.Salaries[i] then
		return false
	end
	if not spend(s, Config.Salaries[i].cost) then
		return false, "Not enough coins"
	end
	s.S.sal = i
	notify(s, "sfx", "cash")
	return true, "💵 Salary tier: " .. Config.Salaries[i].name
end

A.BuyBat = function(s, i)
	if type(i) ~= "number" or i ~= s.S.bat + 1 or not Config.Bats[i] then
		return false
	end
	if not spend(s, Config.Bats[i].cost) then
		return false, "Not enough coins"
	end
	s.S.bat = i
	s.S.eq = i
	notify(s, "bat", i)
	return true, "🏏 Bought and equipped: " .. Config.Bats[i].name
end

A.EquipBat = function(s, i)
	if type(i) ~= "number" or i < 1 or i > s.S.bat then
		return false
	end
	s.S.eq = i
	notify(s, "bat", i)
	return true, "🏏 Equipped: " .. Config.Bats[i].name
end

local function unlockFloor(s: Session, i: number)
	local f = s.S.fl[i]
	f.u = true
	f.d[1].o = true
	f.d[1].pp = 0
	if i == #Config.Floors and not s.S.f10 then
		s.S.f10 = math.floor(s.S.pt)
		LeaderboardService.submit(s.player.UserId, s.S.best, s.S.f10, true)
	end
	PlotService.setFloorLit(s.plot, i, true)
	notify(s, "levelup", i)
	GameService.goLevel(s, i)
end

A.UnlockFloor = function(s, i)
	if type(i) ~= "number" or not Config.Floors[i] or s.S.fl[i].u then
		return false
	end
	if i > 1 and not s.S.fl[i - 1].u then
		return false, "Unlock the floor below first"
	end
	if not spend(s, Config.Floors[i].cost) then
		return false, "Not enough coins"
	end
	unlockFloor(s, i)
	return true, "Floor unlocked! 🎉"
end

-- [NEW] who may look around someone's tower (offices and penthouse share one setting)
local function canVisit(s: Session, host: Session): (boolean, string?)
	if host == s then
		return true
	end
	local mode = host.S.set.visitors
	local allowed = mode == "everyone"
	if mode == "friends" then
		local ok, res = pcall(function()
			return s.player:IsFriendsWith(host.player.UserId)
		end)
		allowed = ok and res == true
	end
	if not allowed then
		return false, if mode == "friends" then "Only friends can visit " .. host.player.DisplayName .. "'s tower" else host.player.DisplayName .. "'s tower is closed to visitors"
	end
	return true
end

-- level 1..10 = an office floor (view only), 11 = penthouse
local function visitTo(s: Session, host: Session, level: number): (boolean, string?)
	local ok, why = canVisit(s, host)
	if not ok then
		return false, why
	end
	local hostId = host.player.UserId
	local plotCF = PlotService.plotCFrame(host.plot)
	local wasHere = s.loc.host == hostId
	if level == #Config.Floors + 1 then
		if not host.S.ph.u then
			return false, "That penthouse isn't open yet"
		end
		teleport(s, PenthouseService.arrivalCFrame(plotCF), { kind = "ph", level = level, host = hostId })
	else
		if not Config.Floors[level] or not host.S.fl[level].u then
			return false, "That floor isn't open yet"
		end
		local lcf = Layout.levelCFrame(plotCF, level)
		local pos = Layout.toWorld(lcf, Layout.ARRIVE.X, 0, Layout.ARRIVE.Z)
		teleport(s, CFrame.lookAt(pos, pos + lcf.RightVector), { kind = "floor", level = level, host = hostId })
	end
	if host ~= s and not wasHere then
		toast(host, "👋 " .. s.player.DisplayName .. " is visiting your " .. (if level > #Config.Floors then "penthouse!" else "offices!"))
	end
	return true
end

A.Elevator = function(s, level)
	if type(level) ~= "number" then
		return false
	end
	level = math.floor(level)
	if level == #Config.Floors + 1 then
		if not s.S.ph.u then
			return false, "Unlock the penthouse first"
		end
	elseif level ~= 0 then
		if not Config.Floors[level] or not s.S.fl[level].u then
			return false, "Floor locked"
		end
	end
	GameService.goLevel(s, level)
	return true
end

local function unlockPenthouse(s: Session)
	s.S.ph.u = true
	PenthouseService.ensure(s.player, s.plot, s.S)
	GameService.goLevel(s, #Config.Floors + 1)
	notify(s, "sfx", "ding")
end

A.UnlockPH = function(s)
	if s.S.ph.u or not s.S.fl[#Config.Floors].u then
		return false
	end
	if not spend(s, Config.PH_COST) then
		return false, "Not enough coins"
	end
	unlockPenthouse(s)
	return true, "👑 Penthouse unlocked! 🎉"
end

A.BuyDecor = function(s, key, tier)
	local spot, idx = Catalog.byKey(tostring(key))
	if not spot or not idx or type(tier) ~= "number" or not spot.items[tier] or not s.S.ph.u then
		return false
	end
	if spot.vip and not passes(s).vipDecor then
		return false, "needpass:VipDecor"
	end
	local owned = s.S.ph.o[spot.key] or 0
	local bitv = bit32.lshift(1, tier - 1)
	if bit32.btest(owned, bitv) then
		return false
	end
	local c = spot.items[tier].cost
	if not spend(s, c) then
		return false, "Not enough coins"
	end
	s.S.ph.o[spot.key] = bit32.bor(owned, bitv)
	s.S.ph.e[spot.key] = tier
	PenthouseService.refreshSpot(s.player, s.plot, s.S, idx)
	notify(s, "sfx", "ding")
	local bonus = spot.items[tier].bonus or Config.PH_BONUS[tier]
	return true, string.format("✨ %s placed! +%d%% income", spot.items[tier].name, math.floor(bonus * 100 + 0.5))
end

A.SetDecor = function(s, key, tier)
	local spot, idx = Catalog.byKey(tostring(key))
	if not spot or not idx or type(tier) ~= "number" then
		return false
	end
	if tier > 0 and not bit32.btest(s.S.ph.o[spot.key] or 0, bit32.lshift(1, tier - 1)) then
		return false
	end
	s.S.ph.e[spot.key] = tier
	PenthouseService.refreshSpot(s.player, s.plot, s.S, idx)
	return true
end

-- [NEW] riding the elevator inside someone else's tower (0 = go home)
A.VisitFloor = function(s, level)
	if type(level) ~= "number" then
		return false
	end
	local host = GameService.byUserId(s.loc.host)
	if level == 0 or not host or host == s then
		GameService.goHome(s)
		return true
	end
	return visitTo(s, host, math.floor(level))
end

-- Visit(hostId) = penthouse (as before); Visit(hostId, floor) = that office floor
A.Visit = function(s, hostId, level)
	if type(hostId) ~= "number" then
		return false
	end
	local host = GameService.byUserId(hostId)
	if not host or not host.ready then
		return false, "They're not in this server"
	end
	if type(level) ~= "number" then
		level = #Config.Floors + 1
	end
	return visitTo(s, host, math.floor(level))
end

-- send anyone who is no longer allowed in this tower back home
local function checkVisitors(host: Session, everyone: boolean?)
	for _, other in pairs(sessions) do
		if other ~= host and other.loc.host == host.player.UserId then
			if everyone or not canVisit(other, host) then
				GameService.goHome(other)
				toast(other, "🚪 " .. host.player.DisplayName .. " closed their tower to visitors.")
			end
		end
	end
end

A.ClaimMission = function(s, k)
	if type(k) ~= "number" then
		return false
	end
	k = math.floor(k)
	local t = today()
	Economy.missionDay(s.S, t)
	local idx = Economy.missionsFor(s.player.UserId, t)[k]
	if not idx or s.S.mis.c[k] or s.S.mis.p[k] < Config.Missions[idx].n then
		return false
	end
	s.S.mis.c[k] = true
	local v = Economy.missionReward(idx, s.cps)
	s.S.coins += v
	notify(s, "sfx", "cash")
	return true, "🎯 Mission reward: +" .. Format.num(v) .. " 💰"
end

A.GoHome = function(s)
	GameService.goHome(s)
	return true
end

A.Gift = function(s)
	local g = s.gift
	local fi = onOwnFloor(s)
	if not g or g.fi ~= fi then
		return false
	end
	local root = hrp(s.player)
	if not root then
		return false
	end
	local lcf = Layout.levelCFrame(PlotService.plotCFrame(s.plot), g.fi)
	if (root.Position - Layout.toWorld(lcf, g.x, 2, g.z)).Magnitude > 16 then
		return false
	end
	s.gift = nil
	local S = s.S
	local f = S.fl[g.fi]
	notify(s, "sfx", "gift")
	local r = math.random() * 100
	local function cash(): (boolean, string)
		local v = math.max(100, s.cps * 120)
		S.coins += v
		return true, "💰 Cash bundle! +" .. Format.num(v) .. " 💰 (2 min of income)"
	end
	if r < 40 then
		f.st = 0
		for _, x in ipairs(f.d) do
			x.br = false
			x.fx = 0
			x.cm = 0
			x.slk = 0
		end
		return true, "😌 Calm! Stress 0%, PCs fixed, slackers back to work"
	elseif r < 70 then
		return cash()
	elseif r < 90 then
		S.ot = 60
		return true, "⚡ Overtime surge! x2 output for 60s"
	end
	for _, x in ipairs(f.d) do
		if not x.o then
			x.o = true
			x.pp = 0
			resetWorker(x, "analyst")
			return true, "🖥️ Free desk + analyst!"
		end
	end
	for _, x in ipairs(f.d) do
		if x.o and not x.w and not x.br then
			resetWorker(x, "analyst")
			return true, "🖥️ Free analyst!"
		end
	end
	return cash()
end

A.Restart = function(s, confirm)
	if not s.S.bk and confirm ~= "confirm" then
		return false
	end
	local old = s.S
	local S = Economy.fresh()
	S.bat = old.bat
	S.eq = old.eq
	S.best = old.best
	S.f10 = old.f10
	S.set = old.set
	S.ph = old.ph -- penthouse decor is kept: it is the long-term flex
	s.S = S
	for i = 1, #Config.Floors do
		PlotService.setFloorLit(s.plot, i, S.fl[i].u)
	end
	GameService.goLevel(s, 1)
	return true, "🔄 New company founded!"
end

A.ClaimDaily = function(s)
	local today = os.time() // 86400
	local can, streak, day = Economy.dailyStatus(s.S, today)
	if not can then
		return false, "Already claimed today. Come back tomorrow!"
	end
	local v = Economy.dailyReward(day, s.cps)
	s.S.coins += v
	if s.S.coins > s.S.best then
		s.S.best = s.S.coins
	end
	s.S.daily = { last = today, streak = streak }
	local extra = ""
	local ot = Config.Daily[day].overtime
	if ot then
		s.S.ot = math.min(s.S.ot + ot, Config.OVERTIME_MAX)
		extra = " + ⚡ Overtime!"
	end
	notify(s, "sfx", "gift")
	return true, string.format("🎁 Day %d reward: +%s 💰%s (%d-day streak 🔥)", day, Format.num(v), extra, streak)
end

A.Setting = function(s, key, value)
	local set = s.S.set
	if key == "visitors" and (value == "friends" or value == "everyone" or value == "nobody") then
		set.visitors = value
		task.spawn(checkVisitors, s)
	elseif key == "fp" and type(value) == "boolean" then
		set.fp = value
	elseif key == "mute" and type(value) == "boolean" then
		set.mute = value
	elseif key == "low" and type(value) == "boolean" then
		set.low = value
	else
		return false
	end
	return true
end

ActionFn.OnServerInvoke = function(player: Player, name: any, ...: any)
	local s = sessions[player]
	if not s or not s.ready or type(name) ~= "string" then
		return false, nil
	end
	local fn = A[name]
	if not fn then
		return false, nil
	end
	local ok, res, msg = pcall(fn, s, ...)
	if not ok then
		warn("[Action]", name, res)
		return false, nil
	end
	sync(s, true)
	updateLeaderstats(s)
	return res, msg
end

RanksFn.OnServerInvoke = function()
	return LeaderboardService.get()
end

-- ================= purchases =================
local function grantProduct(s: Session, key: string): string
	local S = s.S
	local coins = (Config.ProductCoins :: any)[key]
	if coins then
		local v = math.max(coins.min, s.cps * coins.seconds)
		S.coins += v
		if S.coins > S.best then
			S.best = S.coins
		end
		notify(s, "sfx", "cash")
		return "💰 +" .. Format.num(v) .. " 💰 added!"
	elseif key == "Overtime" then
		S.ot = math.min(S.ot + Config.OVERTIME_PRODUCT, Config.OVERTIME_MAX)
		return string.format("⚡ Overtime Rush! x2 output for %d minutes", math.ceil(S.ot / 60))
	elseif key == "SkipFloor" then
		for i, f in ipairs(S.fl) do
			if not f.u then
				unlockFloor(s, i)
				return string.format("⬆️ Floor %d unlocked: %s!", i, Config.Floors[i].name)
			end
		end
		if not S.ph.u then
			unlockPenthouse(s)
			return "👑 Penthouse unlocked!"
		end
		-- everything is unlocked already: give a big coin pack instead
		local v = math.max(Config.ProductCoins.CoinsLarge.min, s.cps * Config.ProductCoins.CoinsLarge.seconds)
		S.coins += v
		return "🏦 Everything is unlocked, so here's " .. Format.num(v) .. " 💰 instead!"
	end
	return "Thanks!"
end

-- called by MonetizationService.ProcessReceipt; returns true once the reward is applied and saved
local function onPurchase(player: Player, key: string, purchaseId: string): boolean
	local s = sessions[player]
	if not s or not s.ready then
		return false
	end
	local S = s.S
	S.receipts = S.receipts or {}
	local receipts = S.receipts :: { string }
	if table.find(receipts, purchaseId) then
		return true -- already granted (Roblox is retrying)
	end
	local msg = grantProduct(s, key)
	table.insert(receipts, purchaseId)
	while #receipts > 50 do
		table.remove(receipts, 1)
	end
	sync(s, true)
	if not s.canSave or not DataService.save(player.UserId, S, false) then
		return false -- Roblox will retry; the PurchaseId above stops a second payout in this session
	end
	toast(s, "💎 " .. msg)
	return true
end

local function vipTag(s: Session)
	local ch = s.player.Character
	local head = ch and ch:FindFirstChild("Head")
	if not head or head:FindFirstChild("VipTag") or not passes(s).vip then
		return
	end
	local g = Instance.new("BillboardGui")
	g.Name = "VipTag"
	g.Size = UDim2.fromOffset(110, 28)
	g.StudsOffset = Vector3.new(0, 2.6, 0)
	g.MaxDistance = 80
	g.Parent = head
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromHex("f6c343")
	t.TextStrokeTransparency = 0.3
	t.Text = "👑 VIP BOSS"
	t.Parent = g
end

-- ================= lifecycle =================
local function onCharacter(s: Session, ch: Model)
	task.defer(function()
		ch:WaitForChild("HumanoidRootPart", 10)
		local plotCF = PlotService.plotCFrame(s.plot)
		local lcf = Layout.levelCFrame(plotCF, 0)
		-- spawn right in front of the lobby elevator, facing its doors
		local pos = Layout.toWorld(lcf, Layout.ARRIVE.X + 1.5, 3, 0)
		ch:PivotTo(CFrame.lookAt(pos, pos - lcf.RightVector))
		s.loc = { kind = "lobby", level = 0, host = s.player.UserId }
		sync(s, true)
		vipTag(s)
		trayVisual(s)
	end)
end

local function catchUp(s: Session)
	if Config.OFFLINE_CAP <= 0 then
		return -- paused while away: everything resumes exactly where you left it
	end
	local away = math.min(os.time() - (s.S.last or os.time()), Config.OFFLINE_CAP)
	if away < 5 then
		return
	end
	local c0 = s.S.coins
	s.silent = true
	local left = away
	while left > 0 do
		local step = math.min(5, left)
		sim(s, step)
		left -= step
	end
	s.silent = false
	local gained = s.S.coins - c0
	if gained > 1 then
		toast(s, "While you were away: +" .. Format.num(gained) .. " 💰")
	end
end

local function onJoin(player: Player)
	local plot = PlotService.claim(player)
	if not plot then
		-- all 8 towers are taken: move this player to a fresh server of their own instead of kicking them
		local ok = pcall(function()
			local opts = Instance.new("TeleportOptions")
			opts.ShouldReserveServer = true
			game:GetService("TeleportService"):TeleportAsync(game.PlaceId, { player }, opts)
		end)
		if not ok then
			player:Kick("This server is full of towers. Please rejoin to get your own!")
		end
		return
	end
	MonetizationService.load(player)
	local S, canSave = DataService.load(player.UserId)
	if not player.Parent then
		PlotService.release(plot)
		return
	end
	local s: Session = {
		player = player,
		S = S,
		canSave = canSave,
		plot = plot,
		loc = { kind = "lobby", level = 0, host = player.UserId },
		gift = nil,
		giftT = 0,
		giftGap = 30,
		fineCd = 0,
		lastSwing = 0,
		hrPhase = (player.UserId % 97) * 1.37,
		bkT = 0,
		syncT = 0,
		syncN = 0,
		silent = false,
		cps = 0,
		ready = false,
		friends = 0,
	}
	sessions[player] = s

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local coins = Instance.new("StringValue")
	coins.Name = "Coins"
	coins.Parent = ls
	local fl = Instance.new("IntValue")
	fl.Name = "Floor"
	fl.Parent = ls
	ls.Parent = player

	catchUp(s)
	for i = 1, #Config.Floors do
		PlotService.setFloorLit(plot, i, S.fl[i].u)
	end
	if S.ph.u then
		PenthouseService.ensure(player, plot, S)
	end
	if not canSave then
		toast(s, "⚠️ Couldn't load your save. Progress this session won't be saved, please rejoin later.", true)
	end
	s.ready = true
	player.CharacterAdded:Connect(function(ch)
		onCharacter(s, ch)
	end)
	if player.Character then
		onCharacter(s, player.Character)
	end
	updateLeaderstats(s)
	sync(s, true)
	task.delay(4, function()
		if s.ready and Economy.dailyStatus(s.S, os.time() // 86400) then
			notify(s, "panel", { name = "daily" })
		end
	end)
	task.spawn(GameService.refreshFriends, s, true)
end

local function saveSession(s: Session, release: boolean)
	if not s.canSave then
		return
	end
	DataService.save(s.player.UserId, s.S, release)
	LeaderboardService.submit(s.player.UserId, s.S.best, s.S.f10, release)
end

local function onLeave(player: Player)
	local s = sessions[player]
	if not s then
		return
	end
	sessions[player] = nil
	s.ready = false
	CityService.playerLeft(s)
	-- send visitors in this tower home
	for _, other in pairs(sessions) do
		if other.loc.host == player.UserId then
			GameService.goHome(other)
		end
	end
	PenthouseService.remove(s.plot)
	PlotService.release(s.plot)
	saveSession(s, true)
	task.spawn(GameService.refreshFriends)
end

-- ================= friends =================
local friendCache: { [string]: boolean } = {}
local function areFriends(a: Player, b: Player): boolean
	local key = math.min(a.UserId, b.UserId) .. ":" .. math.max(a.UserId, b.UserId)
	local v = friendCache[key]
	if v == nil then
		local ok, res = pcall(function()
			return a:IsFriendsWith(b.UserId)
		end)
		v = ok and res == true
		friendCache[key] = v
	end
	return v
end

-- counts friends in the server for everyone; announce=true when `joined` just arrived
function GameService.refreshFriends(joined: Session?, announce: boolean?)
	for _, s in pairs(sessions) do
		local n = 0
		for _, o in pairs(sessions) do
			if o ~= s and areFriends(s.player, o.player) then
				n += 1
				if announce and joined and o == joined then
					toast(s, string.format("👋 Your friend %s joined! +%d%% income while you play together", o.player.DisplayName, math.floor(Config.FRIEND_BONUS * 100)))
				end
			end
		end
		s.friends = math.min(n, Config.FRIEND_BONUS_MAX)
	end
	if announce and joined and joined.friends > 0 then
		toast(joined, string.format("👥 %d friend%s here: +%d%% income!", joined.friends, if joined.friends > 1 then "s" else "", math.floor(joined.friends * Config.FRIEND_BONUS * 100)))
	end
end

function GameService.start()
	-- prompts in towers and penthouses call back into here
	PlotService.onElevator(function(player: Player, ownerId: number?)
		local s = sessions[player]
		if not s then
			return
		end
		if ownerId == player.UserId then
			notify(s, "panel", { name = "floors" })
		else
			notify(s, "panel", { name = "visit", host = ownerId })
		end
	end)
	PenthouseService.onElevator(function(player: Player, ownerId: number)
		local s = sessions[player]
		if not s then
			return
		end
		if ownerId == player.UserId then
			notify(s, "panel", { name = "floors" })
		else
			GameService.goHome(s)
		end
	end)
	PenthouseService.setNotify(function(player: Player, kind: string, payload: any)
		local s = sessions[player]
		if s then
			notify(s, kind, payload)
		end
	end)

	MonetizationService.setGrant(onPurchase)
	MonetizationService.Changed:Connect(function(player: Player, name: string)
		local s = sessions[player]
		if s then
			for _, item in ipairs(Config.Shop) do
				if item.key == name then
					toast(s, "💎 Thanks! " .. item.name .. " is now active.")
				end
			end
			vipTag(s)
			sync(s, true)
		end
	end)

	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(onLeave)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(onJoin, p)
	end

	-- [NEW] fountain, coin shower and runaway intern
	CityService.start({
		sessions = function()
			local out = {}
			for _, x in pairs(sessions) do
				if x.ready then
					table.insert(out, x)
				end
			end
			return out
		end,
		byPlayer = function(pl: Player)
			local x = sessions[pl]
			return if x and x.ready then x else nil
		end,
		cps = function(x)
			return x.cps
		end,
		grant = function(x, v)
			x.S.coins += v
			if x.S.coins > x.S.best then
				x.S.best = x.S.coins
			end
		end,
		spend = function(x, v)
			if x.S.coins < v then
				return false
			end
			x.S.coins -= v
			return true
		end,
		toast = function(x, text, bad)
			toast(x, text, bad)
		end,
		toastAll = function(text)
			for _, x in pairs(sessions) do
				if x.ready then
					toast(x, text)
				end
			end
		end,
		notify = function(x, kind, payload)
			notify(x, kind, payload)
		end,
		mission = function(x, key, n)
			mission(x, key, n)
		end,
		pickIntern = function()
			local pool = {}
			for _, x in pairs(sessions) do
				if not x.ready or x.S.bk then
					continue
				end
				for fi, f in ipairs(x.S.fl) do
					if not f.u then
						continue
					end
					for j, d in ipairs(f.d) do
						if d.w and d.w ~= "it" and not d.br and d.aw <= 0 and d.up < Config.STRIKE and (d.ms or 0) <= 0 then
							table.insert(pool, { x, fi, j })
						end
					end
				end
			end
			if #pool == 0 then
				return nil, 0, 0, "", ""
			end
			-- every player has the same chance, however many workers they have
			local owners, byOwner = {}, {}
			for _, e in ipairs(pool) do
				if not byOwner[e[1]] then
					byOwner[e[1]] = {}
					table.insert(owners, e[1])
				end
				table.insert(byOwner[e[1]], e)
			end
			local list = byOwner[owners[math.random(1, #owners)]]
			local e = list[math.random(1, #list)]
			local x, fi, j = e[1], e[2], e[3]
			local d = x.S.fl[fi].d[j]
			d.ms = 1
			d.slk = 0
			d.cm = 0
			return x, fi, j, d.w :: string, d.nm
		end,
		internBack = function(x, fi, j)
			local d = x.S.fl[fi] and x.S.fl[fi].d[j]
			if d then
				d.ms = 0
			end
		end,
	})

	-- simulation + sync loop
	task.spawn(function()
		local fullEvery = math.max(1, math.floor(2 / Config.SIM_STEP))
		while true do
			local dt = task.wait(Config.SIM_STEP)
			for _, s in pairs(sessions) do
				if s.ready then
					local ok, err = pcall(sim, s, math.min(dt, 1))
					if not ok then
						warn("[sim]", err)
					end
					s.syncN += 1
					sync(s, s.syncN % fullEvery == 0)
				end
			end
		end
	end)

	-- autosave + leaderstats + leaderboard
	task.spawn(function()
		while true do
			task.wait(60)
			for _, s in pairs(sessions) do
				if s.ready then
					updateLeaderstats(s)
					task.spawn(saveSession, s, false)
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, s in pairs(sessions) do
				if s.ready then
					updateLeaderstats(s)
					local floors, staff = 0, 0
					for _, f in ipairs(s.S.fl) do
						if f.u then
							floors += 1
						end
						for _, d in ipairs(f.d) do
							if d.w then
								staff += 1
							end
						end
					end
					PlotService.setStats(s.plot, string.format("%s'S EMPIRE\n%d/%d floors  ·  %d staff\n+%s 💰/s%s",
						string.upper(s.player.DisplayName), floors, #Config.Floors, staff, Format.num(s.cps), if s.S.ph.u then "\n👑 Penthouse open" else ""))
				end
			end
		end
	end)

	game:BindToClose(function()
		local n = 0
		for _, s in pairs(sessions) do
			n += 1
			task.spawn(function()
				saveSession(s, true)
				n -= 1
			end)
		end
		local t0 = os.clock()
		while n > 0 and os.clock() - t0 < 25 do
			task.wait(0.2)
		end
	end)
end

return GameService
