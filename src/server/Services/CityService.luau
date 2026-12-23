--!strict
-- [NEW] Server-wide city events, shared by everyone in the server:
--   • Fountain boost: stand on the gold ring to donate 1 coin every 3 s. At 100 donations the whole
--     server gets x2 income for 2 minutes and a coin shower; then it refills for 10 minutes.
--   • Coin shower: 10 coins per player fall around the plaza; each is worth 1 s of the catcher's income.
--   • Runaway intern: every 8-12 minutes one worker in the server leaves their desk and wanders the
--     city. The first player to catch them gets a fixed reward; otherwise they come back after 3 minutes.
-- GameService owns the player saves, so it hands us a small API instead of us requiring it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)

export type Api = {
	sessions: () -> { any },
	byPlayer: (Player) -> any?,
	cps: (any) -> number,
	grant: (any, number) -> (),
	spend: (any, number) -> boolean,
	toast: (any, string, boolean?) -> (),
	toastAll: (string) -> (),
	notify: (any, string, any?) -> (),
	mission: (any, string, number?) -> (),
	-- runaway intern: pick a worker and mark them missing (returns owner, floor, desk, role, name)
	pickIntern: () -> (any?, number, number, string, string),
	internBack: (any, number, number) -> (),
}

local CityService = {}

local F = Config.Fountain
local I = Config.Intern
local api: Api = nil :: any
local now = function()
	return workspace:GetServerTimeNow()
end

-- shared state, mirrored to clients as attributes for the HUD
local state = Instance.new("Folder")
state.Name = "CityState"
state:SetAttribute("Count", 0)
state:SetAttribute("Goal", F.goal)
state:SetAttribute("BoostUntil", 0)
state:SetAttribute("RechargeUntil", 0)
state.Parent = ReplicatedStorage

local count = 0
local boostUntil, rechargeUntil = 0, 0
local donT: { [any]: number } = {}
local sign: TextLabel? = nil
local ring: Part? = nil

function CityService.boost(): number
	return if now() < boostUntil then F.boost else 1
end

local function mmss(sec: number): string
	sec = math.max(0, math.ceil(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

-- ===== fountain =====
local function buildFountainBits()
	local city = workspace:FindFirstChild("City") or workspace
	local r = Instance.new("Part")
	r.Name = "DonationRing"
	r.Anchored = true
	r.CanCollide = false
	r.CanQuery = false
	r.Shape = Enum.PartType.Cylinder
	r.Size = Vector3.new(0.12, F.ringOuter * 2, F.ringOuter * 2)
	r.CFrame = CFrame.new(0, 0.24, 0) * CFrame.Angles(0, 0, math.rad(90)) -- just above the cobblestones
	r.Color = Color3.fromHex("ffd24a")
	r.Material = Enum.Material.Neon
	r.Transparency = 0.45
	r.CastShadow = false
	r.Parent = city
	ring = r

	local anchor = Instance.new("Part")
	anchor.Name = "FountainSign"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(0, 17, 0)
	anchor.Parent = city
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(26, 7)
	bb.MaxDistance = 220
	bb.LightInfluence = 0
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.25
	t.Text = ""
	t.Parent = bb
	sign = t
end

local function refreshSign()
	local s = sign
	if not s then
		return
	end
	local n = now()
	if n < boostUntil then
		s.Text = string.format("⚡ FOUNTAIN BOOST ⚡\nx%d income for everyone · %s", F.boost, mmss(boostUntil - n))
		s.TextColor3 = Color3.fromHex("ffd84d")
	elseif n < rechargeUntil then
		s.Text = string.format("⛲ Fountain refilling\nDonations open again in %s", mmss(rechargeUntil - n))
		s.TextColor3 = Color3.fromHex("bfe6ff")
	else
		s.Text = string.format(
			"⛲ Fountain %d / %d\nStand on the gold ring: 1 💰 every %d s\nAt %d: x%d income for everyone for %d min + coin shower!",
			count, F.goal, F.every, F.goal, F.boost, F.boostTime // 60)
		s.TextColor3 = Color3.new(1, 1, 1)
	end
	if ring then
		ring.Transparency = if n < rechargeUntil then 0.85 else 0.45
	end
	state:SetAttribute("Count", count)
	state:SetAttribute("BoostUntil", boostUntil)
	state:SetAttribute("RechargeUntil", rechargeUntil)
end

-- ===== coin shower =====
local function spawnCoin(delay: number)
	task.delay(delay, function()
		local a = math.random() * math.pi * 2
		local r = F.ringOuter + 2 + math.random() * 46
		local x, z = math.sin(a) * r, math.cos(a) * r
		local c = Instance.new("Part")
		c.Name = "ShowerCoin"
		c.Anchored = true
		c.CanCollide = false
		c.Shape = Enum.PartType.Cylinder
		c.Size = Vector3.new(0.35, 2.4, 2.4)
		c.Color = Color3.fromHex("ffcf3a")
		c.Material = Enum.Material.Foil
		c.CFrame = CFrame.new(x, 48, z) * CFrame.Angles(0, a, 0)
		c.Parent = workspace
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("ffd84d")
		glow.Range = 8
		glow.Brightness = 1.5
		glow.Parent = c
		TweenService:Create(c, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(x, 1.8, z) * CFrame.Angles(0, a, 0) }):Play()
		local taken = false
		c.Touched:Connect(function(hit: BasePart)
			if taken then
				return
			end
			local ch = hit:FindFirstAncestorOfClass("Model")
			local pl = if ch then Players:GetPlayerFromCharacter(ch) else nil
			local s = if pl then api.byPlayer(pl) else nil
			if not s then
				return
			end
			taken = true
			c:Destroy()
			local v = math.max(F.coinMin, api.cps(s) * F.coinSeconds)
			api.grant(s, v)
			api.notify(s, "coin", v)
			api.mission(s, "coins", 1)
		end)
		task.delay(60, function()
			if c.Parent then
				c:Destroy()
			end
		end)
	end)
end

local function fill()
	count = 0
	local n = now()
	boostUntil = n + F.boostTime
	rechargeUntil = n + F.recharge
	local players = #api.sessions()
	api.toastAll(string.format("⛲ The fountain is full! x%d income for everyone for %d minutes, and coins are raining in the plaza!", F.boost, F.boostTime // 60))
	for k = 1, F.coinsPerPlayer * math.max(1, players) do
		spawnCoin(k * 0.12)
	end
	refreshSign()
end

local function fountainStep(dt: number)
	local n = now()
	local open = n >= rechargeUntil
	for _, s in ipairs(api.sessions()) do
		local ch = s.player.Character
		local root = if ch then ch:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local on = false
		if open and root then
			local p = root.Position
			local r = Vector2.new(p.X, p.Z).Magnitude
			on = r >= F.ringInner and r <= F.ringOuter and p.Y < 10
		end
		if not on then
			donT[s] = nil
			continue
		end
		donT[s] = (donT[s] or 0) + dt
		if donT[s] >= F.every then
			donT[s] -= F.every
			if api.spend(s, F.price) then
				count += 1
				api.notify(s, "donate", count)
				api.mission(s, "donate", 1)
				if count >= F.goal then
					fill()
					return
				end
			end
		end
	end
end

-- ===== runaway intern =====
type Intern = {
	owner: any,
	fi: number,
	j: number,
	model: Model,
	root: Part,
	target: Vector3,
	back: number,
	ph: number,
}
local intern: Intern? = nil
local nextIntern = 0

local function randomSpot(): Vector3
	local a = math.random() * math.pi * 2
	local r = 34 + math.random() * 100
	return Vector3.new(math.sin(a) * r, 0, math.cos(a) * r)
end

local function part(m: Model, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = name == "Root"
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = m
	return p
end

local function buildIntern(role: string, ownerName: string, pos: Vector3): (Model, Part)
	local m = Instance.new("Model")
	m.Name = "RunawayIntern"
	local shirt = Config.Roles[role].shirt
	local skin = Color3.fromHex(({ "f1c27d", "e0ac69", "c68642", "8d5524", "ffdbac" })[math.random(1, 5)])
	local root = part(m, "Root", Vector3.new(2.4, 5, 2), Color3.new(1, 1, 1))
	root.Transparency = 1
	part(m, "Torso", Vector3.new(2, 1.8, 1.2), shirt)
	part(m, "Head", Vector3.new(2.3, 2.1, 2.1), skin)
	part(m, "Hair", Vector3.new(2.4, 0.7, 2.2), Color3.fromHex("3a2a1a"))
	part(m, "LegL", Vector3.new(0.8, 1.3, 0.8), Color3.fromHex("2b2f3a"))
	part(m, "LegR", Vector3.new(0.8, 1.3, 0.8), Color3.fromHex("2b2f3a"))
	part(m, "Badge", Vector3.new(0.6, 0.5, 0.1), Color3.fromHex("ffd84d"))
	m.PrimaryPart = root
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(9, 2.4)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.MaxDistance = 260
	bb.AlwaysOnTop = true
	bb.Parent = root
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.fromHex("ffd84d")
	t.TextStrokeTransparency = 0.2
	t.Text = string.format("🏃 %s's intern\nCatch me!", ownerName)
	t.Parent = bb
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = "Catch!"
	pr.ObjectText = "Runaway intern"
	pr.MaxActivationDistance = 12
	pr.RequiresLineOfSight = false
	pr.HoldDuration = 0
	pr.Parent = root
	root.CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0))
	m.Parent = workspace
	return m, root
end

local function placeIntern(it: Intern)
	local cf = it.root.CFrame
	local bob = math.abs(math.sin(it.ph)) * 0.35
	local swing = math.sin(it.ph) * 0.7
	local m = it.model
	local base = cf * CFrame.new(0, -2.5 + bob, 0)
	local function at(name: string, c: CFrame)
		local p = m:FindFirstChild(name) :: BasePart?
		if p then
			p.CFrame = c
		end
	end
	at("LegL", base * CFrame.new(-0.45, 1.3, 0) * CFrame.Angles(swing, 0, 0) * CFrame.new(0, -0.65, 0))
	at("LegR", base * CFrame.new(0.45, 1.3, 0) * CFrame.Angles(-swing, 0, 0) * CFrame.new(0, -0.65, 0))
	at("Torso", base * CFrame.new(0, 2.2, 0))
	at("Badge", base * CFrame.new(0.4, 2.3, -0.65))
	at("Head", base * CFrame.new(0, 4.15, 0))
	at("Hair", base * CFrame.new(0, 5.15, 0.05))
end

local function endIntern(caughtBy: any?)
	local it = intern
	if not it then
		return
	end
	intern = nil
	it.model:Destroy()
	nextIntern = now() + I.gapMin + math.random() * (I.gapMax - I.gapMin)
	if it.owner.ready then
		api.internBack(it.owner, it.fi, it.j)
	end
	if caughtBy then
		local v = math.max(I.rewardMin, api.cps(caughtBy) * I.rewardSeconds)
		api.grant(caughtBy, v)
		api.mission(caughtBy, "intern", 1)
		api.notify(caughtBy, "sfx", "cash")
		if caughtBy == it.owner then
			api.toast(caughtBy, string.format("🎉 You caught your own intern! +%s 💰, and they're back at their desk.", Format.num(v)))
		else
			api.toast(caughtBy, string.format("🎉 You caught %s's intern! +%s 💰", it.owner.player.DisplayName, Format.num(v)))
			if it.owner.ready then
				api.toast(it.owner, string.format("🙌 %s caught your intern and sent them back to their desk!", caughtBy.player.DisplayName))
			end
		end
	elseif it.owner.ready then
		api.toast(it.owner, "🚶 Your runaway intern wandered back to their desk.")
	end
end

local function startIntern()
	local owner, fi, j, role, _name = api.pickIntern()
	if not owner then
		nextIntern = now() + 30
		return
	end
	local m, root = buildIntern(role, owner.player.DisplayName, randomSpot())
	local it: Intern = { owner = owner, fi = fi, j = j, model = m, root = root, target = randomSpot(), back = now() + I.away, ph = 0 }
	intern = it
	placeIntern(it)
	local pr = root:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	pr.Triggered:Connect(function(pl: Player)
		if intern ~= it then
			return
		end
		local s = api.byPlayer(pl)
		local ch = pl.Character
		local hrp = if ch then ch:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if s and hrp and (hrp.Position - root.Position).Magnitude < 16 then
			endIntern(s)
		end
	end)
	api.toastAll(string.format("🏃 %s's intern ran off into the city! First to catch them gets a reward.", owner.player.DisplayName))
	api.toast(owner, string.format("❓ Floor %d: one of your workers is missing! They're somewhere in the city.", fi))
end

local function internStep(dt: number)
	local it = intern
	if not it then
		if now() >= nextIntern then
			startIntern()
		end
		return
	end
	if not it.owner.ready or now() >= it.back then
		endIntern(nil)
		return
	end
	local pos = it.root.Position
	local flat = Vector3.new(pos.X, 0, pos.Z)
	local off = it.target - flat
	if off.Magnitude < 2 then
		it.target = randomSpot()
		return
	end
	local step = off.Unit * math.min(off.Magnitude, I.speed * dt)
	local np = flat + step
	-- stay out of the fountain basin
	if np.Magnitude < F.ringOuter + 1 then
		it.target = randomSpot()
		return
	end
	it.root.CFrame = CFrame.lookAt(np + Vector3.new(0, 2.5, 0), np + Vector3.new(0, 2.5, 0) + step)
	it.ph += dt * 11
	placeIntern(it)
end

function CityService.playerLeft(s: any)
	donT[s] = nil
	if intern and intern.owner == s then
		endIntern(nil)
	end
end

function CityService.start(a: Api)
	api = a
	nextIntern = now() + I.gapMin + math.random() * (I.gapMax - I.gapMin)
	buildFountainBits()
	refreshSign()
	local acc, signT = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(internStep, dt)
		if not ok then
			warn("[intern]", err)
		end
		acc += dt
		signT += dt
		if acc >= 0.25 then
			local ok2, err2 = pcall(fountainStep, acc)
			if not ok2 then
				warn("[fountain]", err2)
			end
			acc = 0
		end
		if signT >= 1 then
			signT = 0
			refreshSign()
		end
	end)
end

return CityService
