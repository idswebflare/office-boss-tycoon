--!strict
-- Every menu in the game. Each panel is a function that turns the current state into rows;
-- panels re-render whenever a new snapshot arrives, so prices and owed wages stay live.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Format = require(Shared.Format)
local Net = require(Shared.Net)
local Catalog = require(Shared.PenthouseCatalog)

local Store = require(script.Parent.Parent.Store)
local Kit = require(script.Parent.Kit)

local C = Kit.C
local fmt = Format.num
local me = Players.LocalPlayer

local Panels = {}
Panels.photoMode = nil :: (() -> ())?
local current: { name: string, args: any }? = nil
local renderers: { [string]: (any) -> () } = {}

local function btn(text: string, enabled: boolean, onClick: () -> (), color: Color3?)
	return { text = text, enabled = enabled, onClick = onClick, color = color }
end

local function act(name: string, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		Store.action(name, table.unpack(args, 1, args.n))
	end)
end

local function buy(cost: number, name: string, ...: any)
	local args = table.pack(...)
	Store.spend(cost, function()
		act(name, table.unpack(args, 1, args.n))
	end)
end

function Panels.open(name: string, args: any?)
	current = { name = name, args = args }
	Panels.render()
end

function Panels.close()
	current = nil
	Kit.close()
end

function Panels.render()
	local c = current
	if not c or not Store.S then
		return
	end
	local r = renderers[c.name]
	if r then
		r(c.args)
	end
end

Store.Changed:Connect(function()
	if current and Kit.isOpen() then
		Panels.render()
	end
end)

local function open(key: string, title: string)
	Kit.open(key, title, function()
		current = nil
	end)
end

-- ===== [NEW] vending / coffee machine =====
renderers.machine = function(a)
	local S = Store.S
	local i = a.i
	local tr = Config.Treats[i]
	local fi = a.fi
	local owned = bit32.btest(S.fl[fi].mc or 0, if i == 1 then 1 else 2)
	open("machine" .. i, tr.emoji .. " " .. tr.machine)
	local rows: { Kit.Row } = {}
	local size = Economy.traySize(S)
	local onTray = S.tray.n[1] + S.tray.n[2]
	if not owned then
		local c = Economy.machineCost(fi, i)
		table.insert(rows, {
			key = "buy",
			title = "Buy a " .. tr.machine .. " for Floor " .. fi,
			sub = string.format("Then grab %s for %d 💰 each and give them to workers: +%d%% output for %d min.", tr.emoji, tr.price,
				math.floor((tr.m - 1) * 100 + 0.5), tr.t // 60),
			order = 1,
			buttons = { btn(fmt(c) .. " 💰", S.coins >= c, function()
				buy(c, "BuyMachine", i)
			end) },
		})
	else
		table.insert(rows, {
			key = "take",
			title = string.format("%s %s · %d 💰 each", tr.emoji, tr.name, tr.price),
			sub = string.format("Your tray: %d/%d (🍫 %d · ☕ %d). Walk to a worker and tap Give.", onTray, size, S.tray.n[1], S.tray.n[2]),
			order = 1,
			buttons = {
				btn("Take 1", onTray < size and S.coins >= tr.price, function()
					act("TakeTreat", i, 1)
				end, C.good),
				btn("Fill tray", onTray < size and S.coins >= tr.price, function()
					act("TakeTreat", i, "fill")
				end, C.blue),
			},
		})
	end
	local tc = Economy.trayCost(S)
	table.insert(rows, {
		key = "tray",
		title = "🍽️ Tray: carries " .. size,
		sub = if tc then "Upgrade to carry " .. Config.Trays[S.tray.lv + 1] .. " treats at once (for every floor)." else "Biggest tray already!",
		order = 2,
		buttons = { btn(if tc then fmt(tc) .. " 💰" else "Max", tc ~= nil and S.coins >= (tc or 0), function()
			if tc then
				buy(tc, "UpgradeTray", i)
			end
		end) },
	})
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== hire =====
renderers.hire = function(a)
	local S = Store.S
	local fi, j = a.fi, a.j
	local d = S.fl[fi].d[j]
	if not d.o or d.w then
		return Panels.close()
	end
	open("hire" .. fi .. ":" .. j, "🖥️ Hire for this desk")
	local rows: { Kit.Row } = {}
	for i, key in ipairs(Config.RoleOrder) do
		local role = Config.Roles[key]
		local cost = Economy.hireCost(S, key, fi)
		local n = Economy.count(S, fi, key)
		local full = n >= role.limit
		local out = Economy.base(S, fi, key)
		local sub = string.format("%s\n%s · wage %s/day · %d/%d on this floor", role.desc,
			if out > 0 then "+" .. fmt(out) .. "/s" else "no output", fmt(Economy.wageFor(S, key, fi)), n, role.limit)
		table.insert(rows, {
			key = key,
			title = role.name,
			sub = sub,
			order = i,
			buttons = { btn(if full then "Full" elseif cost == 0 then "FREE" else fmt(cost) .. " 💰", not full and S.coins >= cost, function()
				buy(cost, "Hire", fi, j, key)
				Panels.close()
			end) },
		})
	end
	if Economy.ownedDesks(S, fi) >= 2 then
		local refund = Economy.deskRefund(S, fi, d)
		table.insert(rows, {
			key = "sell",
			title = "Sell this desk",
			sub = "You get back what you paid. You can build it again later.",
			order = 99,
			buttons = { btn("+" .. fmt(refund) .. " 💰", true, function()
				act("SellDesk", fi, j)
				Panels.close()
			end, C.off) },
		})
	end
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== worker =====
renderers.worker = function(a)
	local S = Store.S
	local fi, j = a.fi, a.j
	local d = S.fl[fi].d[j]
	if not d.w then
		return Panels.close()
	end
	local role = Config.Roles[d.w]
	open("worker" .. fi .. ":" .. j, (if d.nm ~= "" then d.nm .. " · " else "") .. role.name)
	local status = "Working"
	if (d.ms or 0) > 0 then
		status = "🏃 Ran off into the city! Catch them by the fountain, or they'll be back in a few minutes"
	elseif d.up >= Config.STRIKE then
		status = "📢 On strike"
	elseif d.br then
		status = "💥 PC crashed"
	elseif d.aw > 0 then
		status = if d.ab then "🍔 On lunch" else "💬 On a short break"
	elseif d.slk > 0 then
		status = if d.slt then "💤 Asleep at the desk" else "📱 On their phone"
	elseif d.cm > 0 then
		status = "😡 Complaining"
	end
	local owed = Economy.owed(S, fi, d)
	local rows: { Kit.Row } = {
		{
			key = "status",
			title = status,
			sub = string.format("Output %s/s · wage %s/day", fmt(Economy.workerCps(S, fi, d)), fmt(Economy.wageFor(S, d.w, fi))),
			order = 1,
		},
		{
			key = "pay",
			title = "🧾 Wages owed",
			sub = string.format("%s 💰 · %.1f days unpaid (strike at %d, quit at %d)", fmt(owed), d.up, Config.STRIKE, Config.QUIT),
			order = 2,
			buttons = { btn("Pay " .. fmt(owed), d.up > 0 and S.coins >= owed, function()
				act("PayOne", fi, j)
			end, C.good) },
		},
	}
	for i, tr in ipairs(Config.Treats) do
		local left = math.ceil(if i == 1 then d.bt else (d.ct or 0))
		local have = S.tray.n[i]
		table.insert(rows, {
			key = "treat" .. i,
			title = tr.emoji .. " " .. tr.name .. (if left > 0 then string.format(" · %d:%02d left", left // 60, left % 60) else ""),
			sub = string.format("+%d%% output for %d min. On your tray: %d. Get them from the %s.", math.floor((tr.m - 1) * 100 + 0.5), tr.t // 60, have, tr.machine),
			order = 2 + i,
			buttons = { btn(if left > 0 then "Top up" else "Give", have > 0, function()
				act("GiveTreat", fi, j, i)
			end, C.good) },
		})
	end
	local nc = Economy.nameCost(S)
	table.insert(rows, {
		key = "name",
		title = "🏷️ Name tag",
		sub = "Give them a name (max 14 characters).",
		order = 10,
		buttons = { btn(fmt(nc) .. " 💰", S.coins >= nc, function()
			Kit.ask("Name this worker (max 14 characters). Costs " .. fmt(nc) .. " 💰.", "Save name", function(v)
				if v and v ~= "" then
					act("Name", fi, j, v)
				end
			end, d.nm, "e.g. Sam")
		end) },
	})
	if d.br then
		local c = Economy.itCallout(fi)
		table.insert(rows, {
			key = "it",
			title = "🛠️ Remote IT fix",
			sub = "Or hit the PC 3 times with your bat for free.",
			order = 11,
			buttons = { btn(fmt(c) .. " 💰", S.coins >= c, function()
				act("FixIT", fi, j)
			end, C.blue) },
		})
	end
	local sev = Economy.layoffCost(S, fi, d) + owed
	table.insert(rows, {
		key = "fire",
		title = "👋 Let them go",
		sub = "With severance (wages + payout), or on the spot (free, but floor stress jumps to 80%).",
		order = 20,
		buttons = {
			btn("Severance " .. fmt(sev), S.coins >= sev, function()
				act("Fire", fi, j, true)
				Panels.close()
			end, C.off),
			btn("On the spot", true, function()
				Kit.ask("Fire them on the spot? Rumours spread and stress on this floor jumps to 80%.", "Fire", function()
					act("Fire", fi, j, false)
					Panels.close()
				end)
			end, C.bad),
		},
	})
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== payroll =====
renderers.payroll = function()
	local S = Store.S
	open("payroll", "🧾 Payroll")
	local rows: { Kit.Row } = {}
	table.insert(rows, {
		key = "sum",
		title = "Daily wage bill: " .. fmt(Economy.dailyBill(S)) .. " 💰",
		sub = string.format("Workers strike after %d unpaid days and quit after %d. A day lasts %ds.", Config.STRIKE, Config.QUIT, Config.DAY),
		order = 1,
	})
	if S.hr then
		local o = Economy.hrOwed(S)
		table.insert(rows, {
			key = "hr",
			title = "👮 HR" .. (if S.hr.sk then " (unpaid! auto-pay paused)" else ""),
			sub = "Pays every worker automatically when wages fall due, and patrols your floor. Wage " .. fmt(Economy.hrWage(S)) .. "/day, owed " .. fmt(o) .. ".",
			order = 2,
			buttons = {
				btn("Pay HR " .. fmt(o), S.hr.up > 0 and S.coins >= o, function()
					act("PayHR")
				end, C.good),
				btn("Fire HR", true, function()
					Kit.ask("Fire HR? Workers will no longer be paid automatically.", "Fire HR", function()
						act("FireHR")
					end)
				end, C.off),
			},
		})
	else
		table.insert(rows, {
			key = "hr",
			title = "👮 Hire HR",
			sub = "Auto-pays everyone on time. Careful: HR fines you if they see you bonking.",
			order = 2,
			buttons = { btn(fmt(Config.HR_COST) .. " 💰", S.coins >= Config.HR_COST, function()
				buy(Config.HR_COST, "HireHR")
			end) },
		})
	end
	for fi, f in ipairs(S.fl) do
		if not f.u then
			continue
		end
		local n, owed, strike = 0, 0, 0
		for _, d in ipairs(f.d) do
			if d.w then
				n += 1
				owed += Economy.owed(S, fi, d)
				if d.up >= Config.STRIKE then
					strike += 1
				end
			end
		end
		if n == 0 then
			continue
		end
		table.insert(rows, {
			key = "f" .. fi,
			title = string.format("Floor %d · %s", fi, Config.Floors[fi].name),
			sub = string.format("%d worker%s · owed %s 💰%s", n, if n == 1 then "" else "s", fmt(owed), if strike > 0 then " · 📢 " .. strike .. " on strike" else ""),
			order = 10 + fi,
			active = strike > 0,
			buttons = { btn("Pay floor", owed > 0, function()
				act("PayAll", fi)
			end, C.good) },
		})
	end
	Kit.rows(rows)
	Kit.footer({ { text = "💸 Pay everyone", enabled = true, color = C.good, onClick = function()
		act("PayAll")
	end } })
end

-- ===== upgrades (salary + bats) =====
local function upgrades(onlyBats: boolean)
	local S = Store.S
	if onlyBats then
		open("bats", "🏏 Bonk tools")
	else
		open("upgrades", "💵 Upgrades")
	end
	local rows: { Kit.Row } = {}
	if not onlyBats then
		table.insert(rows, { key = "hsal", title = "Salary tier", sub = "Higher pay = more output from every worker (and higher wages).", header = true, order = 1 })
	end
	for i, t in ipairs(if onlyBats then {} else Config.Salaries) do
		local b
		if i <= S.sal then
			b = btn(if i == S.sal then "Current" else "Owned", false, function() end)
		elseif i == S.sal + 1 then
			b = btn(fmt(t.cost) .. " 💰", S.coins >= t.cost, function()
				buy(t.cost, "BuySalary", i)
			end)
		else
			b = btn("🔒", false, function() end)
		end
		table.insert(rows, {
			key = "sal" .. i,
			title = t.name,
			sub = string.format("x%g output · %d%% of output paid as wages", t.mult, math.floor(Config.WAGE_SHARE[i] * 100 + 0.5)),
			order = 1 + i,
			active = i == S.sal,
			buttons = { b },
		})
	end
	table.insert(rows, { key = "hbat", title = "Bonk tools", sub = "Bonk a slacker to get them back to work and earn a share of the floor's income. Bonking hard workers pays 10% but stresses them out.", header = true, order = 20 })
	for i, b in ipairs(Config.Bats) do
		local spec
		if i <= S.bat then
			spec = btn(if i == S.eq then "Equipped" else "Equip", i ~= S.eq, function()
				act("EquipBat", i)
			end, C.blue)
		elseif i == S.bat + 1 then
			spec = btn(fmt(b.cost) .. " 💰", S.coins >= b.cost, function()
				buy(b.cost, "BuyBat", i)
			end)
		else
			spec = btn("🔒", false, function() end)
		end
		table.insert(rows, {
			key = "bat" .. i,
			title = b.name,
			sub = string.format("Slacker bonk: %g%% of the floor's income per second", b.slack * 100),
			order = 20 + i,
			active = i == S.eq,
			buttons = { spec },
		})
	end
	Kit.rows(rows)
	Kit.footer({})
end
renderers.upgrades = function()
	upgrades(false)
end
renderers.bats = function()
	upgrades(true)
end

-- ===== floors / elevator =====
renderers.floors = function()
	local S = Store.S
	local x = Store.x
	open("floors", "⬆️ Elevator")
	local rows: { Kit.Row } = {}
	local here = x.loc
	local visiting = here.host ~= me.UserId
	if visiting then
		table.insert(rows, { key = "home", title = "🏠 Back to my tower", order = 0, buttons = { btn("Go", true, function()
			act("GoHome")
			Panels.close()
		end, C.blue) } })
	end
	local phLevel = #Config.Floors + 1
	local phOk = S.fl[#Config.Floors].u
	table.insert(rows, {
		key = "ph",
		title = "👑 Penthouse",
		sub = if S.ph.u then string.format("Glass suite · +%d%% income from decor", math.floor((x.phB or 0) * 100 + 0.5))
			elseif phOk then "Double-height glass suite with spiral stairs and a mezzanine. Decor gives permanent income bonuses."
			else "Own Floor 10 to unlock",
		order = 1,
		active = not visiting and here.level == phLevel,
		buttons = { if S.ph.u then btn(if not visiting and here.level == phLevel then "You are here" else "Go", visiting or here.level ~= phLevel, function()
			act("Elevator", phLevel)
			Panels.close()
		end, C.blue) elseif phOk then btn(fmt(Config.PH_COST) .. " 💰", S.coins >= Config.PH_COST, function()
			buy(Config.PH_COST, "UnlockPH")
			Panels.close()
		end) else btn("🔒 Locked", false, function() end) },
	})
	local nextLocked: number? = nil
	for fi = #Config.Floors, 1, -1 do
		local f = S.fl[fi]
		local fl = Config.Floors[fi]
		local isHere = not visiting and here.kind == "floor" and here.level == fi
		local b
		if f.u then
			b = btn(if isHere then "You are here" else "Go", not isHere, function()
				act("Elevator", fi)
				Panels.close()
			end, C.blue)
		elseif fi == 1 or S.fl[fi - 1].u then
			b = btn(fmt(fl.cost) .. " 💰", S.coins >= fl.cost, function()
				buy(fl.cost, "UnlockFloor", fi)
				Panels.close()
			end)
			nextLocked = fi
		else
			b = btn("🔒", false, function() end)
		end
		local buttons = { b }
		if nextLocked == fi then
			table.insert(buttons, btn("💎 Unlock now", true, function()
				Store.buy("SkipFloor")
			end, C.blue))
		end
		table.insert(rows, {
			key = "f" .. fi,
			title = string.format("Floor %d · %s", fi, fl.name),
			sub = if f.u then string.format("x%s output · %s/s now", fmt(fl.mult), fmt(Economy.floorCps(S, fi))) else string.format("x%s output per worker", fmt(fl.mult)),
			order = 10 + (#Config.Floors - fi),
			active = isHere,
			buttons = buttons,
		})
	end
	local inLobby = not visiting and here.kind == "lobby"
	table.insert(rows, { key = "lobby", title = "Lobby", sub = "Ground floor, out to the city", order = 50, active = inLobby,
		buttons = { btn(if inLobby then "You are here" else "Go", not inLobby, function()
			act("Elevator", 0)
			Panels.close()
		end, C.blue) } })
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== penthouse decor =====
renderers.penthouse = function()
	local S = Store.S
	local x = Store.x
	open("penthouse", "👑 Penthouse decor")
	local rows: { Kit.Row } = {}
	if not S.ph.u then
		table.insert(rows, { key = "locked", title = "Penthouse locked", sub = "Own Floor 10, then unlock the penthouse in the elevator (" .. fmt(Config.PH_COST) .. " 💰).", order = 1 })
		Kit.rows(rows)
		Kit.footer({ { text = "👥 Visit friends", enabled = true, color = C.blue, onClick = function()
			Panels.open("visit")
		end } })
		return
	end
	table.insert(rows, { key = "bonus", title = string.format("Decor bonus: +%d%% income", math.floor((x.phB or 0) * 100 + 0.5)),
		sub = "Every item you own adds a permanent bonus, even when it isn't on display.", order = 0 })
	local order = 1
	for _, spot in ipairs(Catalog.Spots) do
		local owned = S.ph.o[spot.key] or 0
		local shown = S.ph.e[spot.key] or 0
		order += 1
		local hdr = spot.emoji .. " " .. spot.name
		if spot.vip then
			hdr ..= " · 💎 VIP"
		end
		table.insert(rows, {
			key = "h" .. spot.key,
			title = hdr,
			sub = if shown > 0 then "Showing: " .. spot.items[shown].name else "Nothing on display",
			header = true,
			order = order,
			buttons = if shown > 0 then { btn("Hide", true, function()
				act("SetDecor", spot.key, 0)
			end, C.off) } else nil,
		})
		for t, item in ipairs(spot.items) do
			order += 1
			local has = bit32.btest(owned, bit32.lshift(1, t - 1))
			local bonus = item.bonus or Config.PH_BONUS[t]
			local b
			if has then
				b = btn(if shown == t then "On display" else "Show", shown ~= t, function()
					act("SetDecor", spot.key, t)
				end, C.blue)
			elseif spot.vip and not x.passes.vipDecor then
				b = btn("💎 Get pass", true, function()
					act("BuyDecor", spot.key, t)
				end, C.blue)
			else
				b = btn(fmt(item.cost) .. " 💰", S.coins >= item.cost, function()
					buy(item.cost, "BuyDecor", spot.key, t)
				end)
			end
			table.insert(rows, {
				key = spot.key .. t,
				title = item.name,
				sub = string.format("%s · +%d%% income", item.desc, math.floor(bonus * 100 + 0.5)),
				order = order,
				active = shown == t,
				buttons = { b },
			})
		end
	end
	Kit.rows(rows)
	Kit.footer({ { text = "👥 Visit friends", enabled = true, color = C.blue, onClick = function()
		Panels.open("visit")
	end } })
end

-- ===== visiting =====
-- [FIXED] this used to be defined further down the file than the Visit panel that uses it, so the
-- Invite button there had no function to call and did nothing.
local function invite()
	local SocialService = game:GetService("SocialService")
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(me)
	end)
	if ok and can then
		pcall(function()
			SocialService:PromptGameInvite(me)
		end)
	else
		Store.toast("Invites aren't available on this device right now", true)
	end
end

renderers.visit = function(a)
	local S = Store.S
	local x = Store.x
	open("visit", "👥 Visit a friend")
	local rows: { Kit.Row } = {}
	local labels = { friends = "Friends only", everyone = "Everyone", nobody = "Nobody" }
	local nextMode = { friends = "everyone", everyone = "nobody", nobody = "friends" }
	table.insert(rows, {
		key = "mine",
		title = "Who can visit your tower",
		sub = (labels[S.set.visitors] or "Friends only") .. " · visitors can look around your offices and penthouse but can't touch anything",
		order = 0,
		buttons = { btn("Change", true, function()
			act("Setting", "visitors", nextMode[S.set.visitors] or "friends")
		end, C.off) },
	})
	if x.loc.host ~= me.UserId then
		table.insert(rows, { key = "home", title = "🏠 Back to my tower", order = 1, buttons = { btn("Go", true, function()
			act("GoHome")
			Panels.close()
		end, C.blue) } })
	end
	table.insert(rows, {
		key = "invite",
		title = "📨 Invite friends",
		sub = string.format("Every friend in your server gives you +%d%% income (up to +%d%%).", math.floor(Config.FRIEND_BONUS * 100), math.floor(Config.FRIEND_BONUS * Config.FRIEND_BONUS_MAX * 100)),
		order = 1,
		buttons = { btn("Invite", true, invite, C.good) },
	})
	local hostId = a and a.host
	local n = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= me then
			n += 1
			table.insert(rows, {
				key = "p" .. p.UserId,
				title = p.DisplayName .. "'s tower",
				sub = "@" .. p.Name .. " · offices are view only",
				order = if p.UserId == hostId then 2 else 10 + n,
				active = p.UserId == hostId,
				buttons = {
					btn("🏢 Offices", true, function()
						act("Visit", p.UserId, 1)
						Panels.close()
					end, C.blue),
					btn("👑 Penthouse", true, function()
						act("Visit", p.UserId)
						Panels.close()
					end, C.blue),
				},
			})
		end
	end
	if n == 0 then
		table.insert(rows, { key = "none", title = "Nobody else is in this server yet", sub = "Invite a friend: they'll get their own tower next to yours.", order = 5 })
	end
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== [NEW] elevator while visiting someone's offices =====
renderers.visitfloors = function()
	local V, vx, x = Store.V, Store.vx, Store.x
	if not V or not vx then
		return Panels.close()
	end
	local name = vx.name or "Their"
	open("visitfloors", "⬆️ " .. name .. "'s elevator")
	local rows: { Kit.Row } = {
		{ key = "info", title = "👀 You're visiting", sub = "Look around as much as you like. Nothing here can be touched.", order = 0 },
		{ key = "home", title = "🏠 Back to my tower", order = 1, buttons = { btn("Go", true, function()
			act("GoHome")
			Panels.close()
		end, C.good) } },
	}
	for fi, f in ipairs(V.fl) do
		if f.u then
			local here = x.loc.level == fi
			table.insert(rows, {
				key = "f" .. fi,
				title = string.format("Floor %d · %s", fi, Config.Floors[fi].name),
				order = 1 + fi,
				active = here,
				buttons = { btn(if here then "You're here" else "Go", not here, function()
					act("VisitFloor", fi)
					Panels.close()
				end, C.blue) },
			})
		end
	end
	if V.ph and V.ph.u then
		table.insert(rows, { key = "ph", title = "👑 Penthouse", order = 20, buttons = { btn("Go", true, function()
			act("VisitFloor", #Config.Floors + 1)
			Panels.close()
		end, C.blue) } })
	end
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== [NEW] daily missions =====
renderers.missions = function()
	local S, x = Store.S, Store.x
	open("missions", "🎯 Daily missions")
	local rows: { Kit.Row } = {
		{ key = "info", title = "3 new missions every day", sub = "Rewards are minutes of your income, so they stay worth it on every floor.", order = 0 },
	}
	if S.mis and S.mis.day > 0 then
		for k, idx in ipairs(Economy.missionsFor(me.UserId, S.mis.day)) do
			local m = Config.Missions[idx]
			local p, claimed = S.mis.p[k], S.mis.c[k]
			local done = p >= m.n
			local reward = Economy.missionReward(idx, (x and x.cps) or 0)
			table.insert(rows, {
				key = "m" .. k,
				title = (if claimed then "✅ " elseif done then "🎉 " else "🎯 ") .. Economy.missionText(idx),
				sub = string.format("%d / %d · reward %s 💰", p, m.n, fmt(reward)),
				order = k,
				active = done and not claimed,
				buttons = { btn(if claimed then "Claimed" elseif done then "Claim" else string.format("%d/%d", p, m.n), done and not claimed, function()
					act("ClaimMission", k)
				end, C.good) },
			})
		end
	end
	table.insert(rows, {
		key = "city",
		title = "⛲ City events",
		sub = string.format("Fountain: stand on the gold ring to donate 1 💰 every %ds. At %d, everyone gets x%d income for %d min + a coin shower. 🏃 Runaway interns appear every few minutes: catch one for a reward!",
			Config.Fountain.every, Config.Fountain.goal, Config.Fountain.boost, Config.Fountain.boostTime // 60),
		order = 10,
	})
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== ranks =====
local ranksCache: any = nil
local ranksAt = 0
renderers.ranks = function()
	local S = Store.S
	open("ranks", "🏆 Leaderboards")
	if os.clock() - ranksAt > 30 then
		ranksAt = os.clock()
		task.spawn(function()
			local ok, res = pcall(function()
				return Net.func("Ranks"):InvokeServer()
			end)
			if ok then
				ranksCache = res
				if current and current.name == "ranks" then
					Panels.render()
				end
			end
		end)
	end
	local rows: { Kit.Row } = {
		{ key = "you", title = "You", sub = string.format("Best money: %s 💰 · Floor 10: %s", fmt(S.best), if S.f10 then Format.time(S.f10) else "not yet"), order = 0 },
		{ key = "hm", title = "Richest bosses", header = true, order = 1 },
		{ key = "hf", title = "Fastest to Floor 10", header = true, order = 100 },
	}
	local rc = ranksCache or { money = {}, f10 = {} }
	for i, r in ipairs(rc.money) do
		table.insert(rows, { key = "m" .. i, title = string.format("%d. %s", i, r.name), sub = fmt(r.value) .. " 💰", order = 1 + i, active = r.userId == me.UserId })
	end
	for i, r in ipairs(rc.f10) do
		table.insert(rows, { key = "t" .. i, title = string.format("%d. %s", i, r.name), sub = Format.time(r.value), order = 100 + i, active = r.userId == me.UserId })
	end
	if #rc.money == 0 then
		table.insert(rows, { key = "m0", title = "Loading...", sub = "Leaderboards refresh every couple of minutes.", order = 2 })
	end
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== daily reward =====
renderers.daily = function()
	local x = Store.x
	local d = x and x.daily
	if not d then
		return
	end
	open("daily", "🎁 Daily reward")
	local rows: { Kit.Row } = {
		{ key = "info", title = if d.can then string.format("Day %d is ready! 🔥 %d-day streak", d.day, d.streak) else "Claimed today ✓ Come back tomorrow!",
			sub = "Come back every day to grow your streak. Miss a day and it starts again.", order = 0 },
	}
	for i, r in ipairs(Config.Daily) do
		local amount = Economy.dailyReward(i, x.cps or 0)
		local isNext = i == d.day
		table.insert(rows, {
			key = "d" .. i,
			title = string.format("Day %d%s", i, if i == #Config.Daily then "  ⭐ JACKPOT" else ""),
			sub = "+" .. fmt(amount) .. " 💰" .. (if r.overtime then string.format(" + ⚡ %d min Overtime x2", r.overtime // 60) else ""),
			order = i,
			active = isNext and d.can,
		})
	end
	Kit.rows(rows)
	Kit.footer({ { text = if d.can then "🎁 Claim day " .. d.day else "See you tomorrow", enabled = d.can, color = C.gold, onClick = function()
		act("ClaimDaily")
		Panels.close()
	end } })
end

-- ===== shop =====
renderers.shop = function()
	open("shop", "💎 Boss Shop")
	local rows: { Kit.Row } = {
		{ key = "h1", title = "Passes: yours forever", header = true, order = 1 },
		{ key = "h2", title = "Boosts: buy as often as you like", header = true, order = 50 },
	}
	for i, item in ipairs(Config.Shop) do
		local owned = item.kind == "pass" and Store.owns(item.key)
		local price = if owned then nil else Store.price(item.key, function()
			if current and current.name == "shop" then
				Panels.render()
			end
		end)
		local id = Store.idFor(item.key)
		local label = if owned then "Owned ✓" elseif id == 0 then "Soon" elseif price then "R$ " .. price else "Buy"
		table.insert(rows, {
			key = item.key,
			title = item.emoji .. " " .. item.name,
			sub = item.desc,
			order = (if item.kind == "pass" then 1 else 50) + i,
			active = owned,
			buttons = { btn(label, not owned and id ~= 0, function()
				Store.buy(item.key)
			end, C.good) },
		})
	end
	Kit.rows(rows)
	Kit.footer({})
end

-- ===== settings =====
renderers.settings = function()
	local S = Store.S
	open("settings", "⚙️ Settings")
	local labels = { friends = "Friends only", everyone = "Everyone", nobody = "Nobody" }
	local nextMode = { friends = "everyone", everyone = "nobody", nobody = "friends" }
	Kit.rows({
		{ key = "low", title = "🔋 Low graphics (smoother on phones)",
			sub = (if (if S.set.low ~= nil then S.set.low else Store.isPhone()) then "On" else "Off") .. " · turns off glowing windows, glow and shadows",
			order = 0,
			buttons = { btn(if (if S.set.low ~= nil then S.set.low else Store.isPhone()) then "Turn off" else "Turn on", true, function()
				act("Setting", "low", not (if S.set.low ~= nil then S.set.low else Store.isPhone()))
			end) } },
		{ key = "fp", title = "First-person view in the office", sub = if S.set.fp then "On" else "Off", order = 1,
			buttons = { btn(if S.set.fp then "Turn off" else "Turn on", true, function()
				act("Setting", "fp", not S.set.fp)
			end, C.off) } },
		{ key = "mute", title = "Sound effects", sub = if S.set.mute then "Muted" else "On", order = 2,
			buttons = { btn(if S.set.mute then "Unmute" else "Mute", true, function()
				act("Setting", "mute", not S.set.mute)
			end, C.off) } },
		{ key = "vis", title = "Penthouse visitors", sub = labels[S.set.visitors] or "Friends only", order = 3,
			buttons = { btn("Change", true, function()
				act("Setting", "visitors", nextMode[S.set.visitors] or "friends")
			end, C.off) } },
		{ key = "daily", title = "🎁 Daily reward", sub = "Your 7-day login streak.", order = 5,
			buttons = { btn("Open", true, function()
				Panels.open("daily")
			end, C.off) } },
		{ key = "invite", title = "📨 Invite friends", sub = "+10% income for every friend in your server.", order = 6,
			buttons = { btn("Invite", true, invite, C.good) } },
		{ key = "photo", title = "📸 Photo mode", sub = "Hides every button for clean screenshots. Tap the screen to bring them back.", order = 4,
			buttons = { btn("Hide UI", true, function()
				Panels.close()
				if Panels.photoMode then
					Panels.photoMode()
				end
			end, C.off) } },
		{ key = "restart", title = "Start a new company", sub = "Resets floors, staff and coins. Keeps your bats, penthouse decor and leaderboard records.", order = 10,
			buttons = { btn("Restart", true, function()
				Kit.ask("Start over with a brand new company? This can't be undone.", "Start over", function()
					act("Restart", "confirm")
					Panels.close()
				end)
			end, C.bad) } },
	})
	Kit.footer({})
end

-- ===== bankrupt =====
renderers.bankrupt = function()
	open("bankrupt", "📉 Bankrupt!")
	Kit.rows({
		{ key = "b", title = "Everyone's gone and you can't afford to hire.", sub = "Start a new company. You keep your bats, penthouse decor and leaderboard records.", order = 1 },
	})
	Kit.footer({ { text = "🔄 Start a new company", enabled = true, color = C.gold, onClick = function()
		act("Restart", "confirm")
		Panels.close()
	end } })
end

return Panels
