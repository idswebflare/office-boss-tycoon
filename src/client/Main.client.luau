--!strict
-- Client entry point: wires snapshots, notifications, the office view, the bat and the UI together.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Layout = require(Shared.Layout)
local Format = require(Shared.Format)
local DayCycle = require(Shared.DayCycle)
local Net = require(Shared.Net)

local Store = require(script.Parent.Store)
local Sound = require(script.Parent.Sound)
local Bat = require(script.Parent.Bat)
local Office = require(script.Parent.View.Office)
local Held = require(script.Parent.View.Held)
local Fx = require(script.Parent.View.Fx)
local Atmosphere = require(script.Parent.View.Atmosphere)
local Guide = require(script.Parent.View.Guide)
local Kit = require(script.Parent.UI.Kit)
local Hud = require(script.Parent.UI.Hud)
local Panels = require(script.Parent.UI.Panels)

local player = Players.LocalPlayer
Atmosphere.init()
local lowGfx: boolean? = nil
Atmosphere.watchWindows()
local view: Office.View? = nil
local plotCF: CFrame? = nil

Store.bindUI(Kit.toast, function(text, okText, fn)
	Kit.ask(text, okText, function()
		fn()
	end)
end)

local fade = Hud.build(function(name)
	Panels.open(name)
end)
Fx.bindFade(fade)
Panels.photoMode = function()
	task.spawn(Hud.photoMode)
end
Bat.init(function()
	return view
end)

-- anyone's tower (for visiting)
local function plotCFFor(userId: number): CFrame?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, m in ipairs(plots:GetChildren()) do
		if m:GetAttribute("OwnerUserId") == userId then
			return Layout.plotCFrame(m:GetAttribute("PlotIndex") :: number)
		end
	end
	return nil
end

-- find our own tower
local function myPlotCF(): CFrame?
	if plotCF then
		return plotCF
	end
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, m in ipairs(plots:GetChildren()) do
		if m:GetAttribute("OwnerUserId") == player.UserId then
			plotCF = Layout.plotCFrame(m:GetAttribute("PlotIndex") :: number)
			return plotCF
		end
	end
	return nil
end

-- desk / station prompts from the office view
local function onDesk(j: number)
	local S = Store.S
	if not view or not S then
		return
	end
	local fi = view.fi
	if view.viewOnly then
		if j == -1 then
			Panels.open("visitfloors")
		end
		return
	end
	if j == -1 then
		return Panels.open("floors")
	elseif j == -2 then
		return Panels.open("bats")
	elseif j == -3 then
		return Panels.open("payroll")
	elseif j == -4 then
		task.spawn(Store.action, "Gift")
		return
	elseif j == -5 or j == -6 then
		return Panels.open("machine", { fi = fi, i = -4 - j })
	end
	local d = S.fl[fi].d[j]
	if not d.o then
		local c = Economy.deskCost(S, fi)
		if S.coins < c then
			Kit.toast("Need " .. Format.num(c) .. " 💰 to build this desk", true)
			return
		end
		Store.spend(c, function()
			task.spawn(Store.action, "BuildDesk", fi, j)
		end)
	elseif not d.w then
		Panels.open("hire", { fi = fi, j = j })
	else
		Panels.open("worker", { fi = fi, j = j })
	end
end

-- rebuild the office interior when we change floors
local function syncView()
	local fi = Store.floor()
	local cf = myPlotCF()
	local vf, vhost = Store.visitFloor()
	local vcf = if vhost then plotCFFor(vhost) else nil
	if fi and cf then
		if not view or view.fi ~= fi or view.viewOnly then
			Office.destroy(view)
			view = Office.build(cf, fi, onDesk, { host = player.UserId })
		end
		-- carrying treats: your hands are full (cup, bar or tray), so the bat goes away
		local tr = Store.S.tray
		if tr.n[1] + tr.n[2] > 0 then
			Bat.take()
		else
			Bat.give()
		end
		player.CameraMode = if Store.S.set.fp then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	elseif vf and vhost and vcf then
		-- [NEW] visiting a friend's office: build their floor, view only, no bat
		if not view or view.fi ~= vf or view.host ~= vhost then
			Office.destroy(view)
			view = Office.build(vcf, vf, onDesk, {
				host = vhost,
				viewOnly = true,
				getS = function()
					return Store.V
				end,
				getX = function()
					return Store.vx
				end,
			})
		end
		Bat.take()
		player.CameraMode = Enum.CameraMode.Classic
	else
		if view then
			Office.destroy(view)
			view = nil
		end
		Bat.take()
		player.CameraMode = Enum.CameraMode.Classic
	end
	Sound.muted = Store.S.set.mute
end

Store.Changed:Connect(syncView)
player.CharacterAdded:Connect(function()
	task.wait(0.5)
	if Store.ready() then
		syncView()
	end
end)

-- server notifications
Net.event("Notify").OnClientEvent:Connect(function(kind: string, p: any)
	if kind == "toast" then
		Kit.toast(p.text, p.bad)
	elseif kind == "info" then
		Kit.info(p.text)
	elseif kind == "sfx" then
		Sound.play(p)
	elseif kind == "fade" then
		Sound.play("whoosh", 0.8, 0.4)
		Fx.fade()
	elseif kind == "panel" then
		Panels.open(p.name, p)
	elseif kind == "levelup" then
		Kit.toast(string.format("⬆️ LEVEL UP! Floor %d: %s", p, Config.Floors[p].name))
		Sound.play("ding", 1, 0.7)
	elseif kind == "bankrupt" then
		Panels.open("bankrupt")
	elseif kind == "scold" then
		if view then
			Office.scold(view)
		end
	elseif kind == "scope" then
		Fx.scope(p.pos, p.dir)
	elseif kind == "bat" then
		Bat.restyle(p)
	elseif kind == "donate" or kind == "coin" then
		-- [NEW] fountain donation / coin shower catch, floating over your own head
		local ch = player.Character
		local head = ch and ch:FindFirstChild("Head") :: BasePart?
		if head then
			if kind == "donate" then
				Fx.float(head.Position + Vector3.new(0, 2, 0), string.format("⛲ -1 💰 (%d/%d)", p, Config.Fountain.goal), Color3.fromHex("bfe6ff"))
			else
				Fx.float(head.Position + Vector3.new(0, 2, 0), "+" .. Format.num(p) .. " 💰", Color3.fromHex("ffd84d"))
			end
		end
		Sound.play("coin", if kind == "coin" then 1.3 else 0.8, if kind == "coin" then 0.5 else 0.2)
	elseif view then
		if kind == "bonk" then
			local pos = Office.headPos(view, p.j)
			Office.stun(view, p.j)
			Fx.float(pos, (if p.auto then "🤖 +" else "+") .. Format.num(p.gain) .. "", if p.slack then Color3.fromHex("ffd84d") else Color3.new(1, 1, 1))
			if p.slack and not p.auto then
				Fx.float(pos + Vector3.new(0, 1.2, 0), "Back to work!", Color3.new(1, 1, 1))
			end
			Fx.burst(pos, if p.slack then 9 else 5)
			Fx.kick(0.07)
			Sound.play("bonk", 0.9 + math.random() * 0.3, 0.6)
			task.delay(0.06, Sound.play, "coin", 1.4, 0.3)
		elseif kind == "treat" then
			if p.fi == view.fi then
				local tr = Config.Treats[p.i]
				Fx.float(Office.headPos(view, p.j), tr.emoji .. string.format(" +%d%%", math.floor((tr.m - 1) * 100 + 0.5)), Color3.fromHex("ffd84d"))
				Sound.play("coin", 1.1, 0.4)
			end
		elseif kind == "fix" then
			Fx.float(Office.headPos(view, p.j), string.format("🔧 %d/%d", p.n, Config.FIX_HITS), Color3.fromHex("9fd3ff"))
			Sound.play("build", 1.3, 0.4)
		elseif kind == "float" then
			if p.fi == view.fi then
				Fx.float(Office.headPos(view, p.j), p.text, Color3.fromHex(p.color or "ffffff"))
			end
		end
	end
end)

Net.event("FX").OnClientEvent:Connect(function(kind: string, pos: Vector3, extra: any)
	Fx.penthouse(kind, pos, extra)
end)

-- per-frame: office animation, HUD, day/night
local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += dt
	if not Store.ready() then
		return
	end
	if view then
		Office.update(view, dt, t)
	end
	Hud.update()
	Guide.update(t)
	local S = Store.S
	local tm = (S.tm + math.min(os.clock() - Store.recvAt, 1) / Config.DAY) % 1
	-- [NEW] low graphics: phones by default, or whatever the player chose in Settings
	local S0 = Store.S
	local wantLow = if S0 and S0.set.low ~= nil then S0.set.low == true else Store.isPhone()
	if wantLow ~= lowGfx then
		lowGfx = wantLow
		Atmosphere.setLow(wantLow)
	end
	Atmosphere.update(dt, DayCycle.clock(tm))
	Held.update(dt)
end)

-- welcome
task.spawn(function()
	while not Store.ready() do
		task.wait(0.2)
	end
	if Store.S.day <= 1 and Store.S.pt < 30 then
		Kit.info("👔 Welcome, Boss!\n\nTake the ⬆️ elevator up to Floor 1. Build desks and hire staff. Your 👮 HR pays everyone automatically.\n\nWhen someone slacks off, bonk them with your foam bat for big coins! Buy a 🍫 vending machine and ☕ coffee machine on each floor and hand out treats for a boost. Bonking hard workers in front of 📹 cameras or HR costs a small fine.\n\nClimb all 10 floors, then decorate your 👑 penthouse.", "Let's go")
	end
end)
