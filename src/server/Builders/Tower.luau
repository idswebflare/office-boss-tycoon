--!strict
-- Server-built world: the city (plaza, fountain, street lamps, trees, background skyline) and each
-- tower's shell, grand lobby, entrance and elevator. Office interiors are built on the owner's client.
-- Window panes are tagged Win=true / Lit=true|false; the client turns lit ones into glowing panels at night
-- (see client/View/Atmosphere.luau). Parts with a GlowColor attribute glow in that colour at night.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Layout = require(Shared.Layout)
local Build = require(Shared.Build)

local Tower = {}

local M = Layout.M
local W = Layout.HALF_W * 2 * M
local D = Layout.HALF_D * 2 * M
local FH = Layout.FLOOR_H
local LEVELS = #Config.Floors

local GLASS = Color3.fromHex("2f3d4c")
local FRAME = Color3.fromHex("23262c")
local FACADE = Color3.fromHex("d9d5cc")
local GOLD = Color3.fromHex("e8b54a")
local WARM = Color3.fromHex("ffcf7a")
local BLACK_MARBLE = Color3.fromHex("1e2026")

-- one accent colour per tower (fins, crown)
local ACCENTS = { "f6c343", "2e9bff", "ff5a7a", "22d39a", "b07aff", "ff8a3d", "3be0ff", "ff6bd5" }

export type TowerHandles = {
	model: Model,
	plotCF: CFrame,
	sign: TextLabel,
	stats: TextLabel,
	windows: { { Part } },
	elevatorPrompt: ProximityPrompt,
	roof: Model,
}

local function P(parent: Instance, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, extra: { [string]: any }?): Part
	local p = Build.part({ Size = size, CFrame = cf, Color = color, Material = mat or Enum.Material.SmoothPlastic, Parent = parent })
	if extra then
		for k, v in pairs(extra) do
			(p :: any)[k] = v
		end
	end
	return p
end

local function light(parent: BasePart, kind: string, color: Color3, range: number, brightness: number, face: Enum.NormalId?)
	local l: Light
	if kind == "spot" then
		local s = Instance.new("SpotLight")
		s.Face = face or Enum.NormalId.Bottom
		s.Angle = 80
		l = s
	elseif kind == "surface" then
		local s = Instance.new("SurfaceLight")
		s.Face = face or Enum.NormalId.Bottom
		s.Angle = 120
		l = s
	else
		l = Instance.new("PointLight")
	end
	l.Color = color
	l.Brightness = brightness
	l.Shadows = false;
	(l :: any).Range = range
	l.Parent = parent
end

local function glow(p: BasePart, color: Color3)
	p:SetAttribute("Win", true)
	p:SetAttribute("Lit", true)
	p:SetAttribute("GlowColor", color)
end

-- one wall run: solid sill, glass band, solid header. gap = {centre, width, height} opening at ground level
local function wall(parent: Instance, cf: CFrame, length: number, height: number, glass: boolean, gap: { number }?): { Part }
	local panes = {}
	local sill, header = 3, 3
	local function run(x0: number, x1: number, y0: number, y1: number, kind: string)
		if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local isGlass = kind == "Glass"
		local p = P(parent, Vector3.new(x1 - x0, y1 - y0, if isGlass then 0.4 else 1),
			cf * CFrame.new((x0 + x1) / 2 - length / 2, (y0 + y1) / 2, 0),
			if isGlass then GLASS else FACADE, if isGlass then Enum.Material.Glass else Enum.Material.Concrete,
			{ Transparency = if isGlass then 0.3 else 0, Reflectance = if isGlass then 0.25 else 0, Name = kind })
		if isGlass then
			p:SetAttribute("Win", true)
			p:SetAttribute("Lit", false)
			table.insert(panes, p)
		end
	end
	local segs = { { 0, length } }
	if gap then
		local g0, g1 = gap[1] + length / 2 - gap[2] / 2, gap[1] + length / 2 + gap[2] / 2
		segs = { { 0, g0 }, { g1, length } }
		run(g0, g1, gap[3] or 10, height, "Solid")
	end
	for _, s in ipairs(segs) do
		if glass then
			run(s[1], s[2], 0, sill, "Solid")
			run(s[1], s[2], sill, height - header, "Glass")
			run(s[1], s[2], height - header, height, "Solid")
		else
			run(s[1], s[2], 0, height, "Solid")
		end
	end
	if glass then
		local n = math.floor(length / 8)
		for i = 1, n - 1 do
			local x = i * length / n
			local inGap = gap and math.abs(x - (gap[1] + length / 2)) < gap[2] / 2 + 0.5
			if not inGap then
				P(parent, Vector3.new(0.5, height - sill - header, 0.7), cf * CFrame.new(x - length / 2, height / 2, 0), FRAME, Enum.Material.Metal, { Name = "Mullion" })
			end
		end
	end
	return panes
end

local function seat(parent: Instance, size: Vector3, cf: CFrame, color: Color3)
	local s = Instance.new("Seat")
	s.Anchored = true
	s.Size = size
	s.CFrame = cf
	s.Color = color
	s.Material = Enum.Material.Leather
	s.TopSurface = Enum.SurfaceType.Smooth
	s.Parent = parent
end

local function palm(parent: Instance, base: CFrame, scale: number)
	P(parent, Vector3.new(4, 3, 4) * scale, base * CFrame.new(0, 1.5 * scale, 0), Color3.fromHex("2a2c31"), Enum.Material.Slate, { Shape = Enum.PartType.Cylinder, CFrame = base * CFrame.new(0, 1.5 * scale, 0) * CFrame.Angles(0, 0, math.rad(90)), Size = Vector3.new(3, 4, 4) * scale })
	P(parent, Vector3.new(0.7, 7, 0.7) * scale, base * CFrame.new(0, 6 * scale, 0) * CFrame.Angles(0, 0, 0.08), Color3.fromHex("6b4f35"), Enum.Material.Wood)
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2
		P(parent, Vector3.new(0.3, 0.8, 5) * scale, base * CFrame.new(0, 9.5 * scale, 0) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(-25), 0, 0) * CFrame.new(0, 0, 2.3 * scale),
			Color3.fromHex("3f8f4a"):Lerp(Color3.fromHex("6fbf5a"), (i % 3) / 3), Enum.Material.Grass, { CanCollide = false })
	end
end

local function sofa(parent: Instance, cf: CFrame, len: number)
	local col = Color3.fromHex("1a1a1e")
	P(parent, Vector3.new(len, 1.6, 3.2), cf * CFrame.new(0, 0.8, 0), col, Enum.Material.Leather)
	P(parent, Vector3.new(len, 3.2, 0.9), cf * CFrame.new(0, 1.6, 1.3), col, Enum.Material.Leather)
	for _, sx in ipairs({ -1, 1 }) do
		P(parent, Vector3.new(0.9, 2.4, 3.2), cf * CFrame.new(sx * (len / 2 - 0.45), 1.2, 0), col, Enum.Material.Leather)
	end
	for i = 1, 2 do
		seat(parent, Vector3.new(len / 2 - 1.2, 0.4, 2.2), cf * CFrame.new((i - 1.5) * (len / 2 - 0.9), 1.8, -0.3), Color3.fromHex("2a2a30"))
	end
end

-- ================== lobby ==================
local function buildLobby(lobby: Model, lcf: CFrame, accent: Color3): (TextLabel, TextLabel, ProximityPrompt)
	local h = FH - 1
	-- dark marble floor with a gold border inlay and a medallion
	P(lobby, Vector3.new(W - 1, 0.1, D - 1), lcf * CFrame.new(0, 0.05, 0), BLACK_MARBLE, Enum.Material.Marble, { Reflectance = 0.08 })
	for _, s in ipairs({ { 0, -D / 2 + 4, W - 8, 0.5 }, { 0, D / 2 - 4, W - 8, 0.5 }, { -W / 2 + 4, 0, 0.5, D - 8 }, { W / 2 - 4, 0, 0.5, D - 8 } }) do
		P(lobby, Vector3.new(s[3], 0.12, s[4]), lcf * CFrame.new(s[1], 0.06, s[2]), GOLD, Enum.Material.Foil, { CanCollide = false })
	end
	P(lobby, Vector3.new(0.14, 14, 14), lcf * CFrame.new(0, 0.07, 2) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Foil, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	P(lobby, Vector3.new(0.16, 12, 12), lcf * CFrame.new(0, 0.08, 2) * CFrame.Angles(0, 0, math.rad(90)), BLACK_MARBLE, Enum.Material.Marble, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	-- red carpet from the street to reception
	local c0, c1 = -15, D / 2 + 10
	P(lobby, Vector3.new(8, 0.14, c1 - c0), lcf * CFrame.new(0, 0.11, (c0 + c1) / 2), Color3.fromHex("8a1020"), Enum.Material.Fabric, { CanCollide = false })

	-- ceiling with a glowing gold cove and three chandeliers
	P(lobby, Vector3.new(W - 2, 0.4, D - 2), lcf * CFrame.new(0, h - 0.3, 0), Color3.fromHex("f2ede4"), Enum.Material.Plaster)
	for _, s in ipairs({ { 0, -D / 2 + 2, W - 6, 0.4 }, { 0, D / 2 - 2, W - 6, 0.4 }, { -W / 2 + 2, 0, 0.4, D - 6 }, { W / 2 - 2, 0, 0.4, D - 6 } }) do
		local strip = P(lobby, Vector3.new(s[3], 0.3, s[4]), lcf * CFrame.new(s[1], h - 0.65, s[2]), WARM, Enum.Material.Neon, { CanCollide = false })
		light(strip, "surface", WARM, 12, 0.6)
	end
	for _, x in ipairs({ -20, 0, 20 }) do
		local c = lcf * CFrame.new(x, h - 3.4, -2)
		P(lobby, Vector3.new(0.25, 2.6, 0.25), lcf * CFrame.new(x, h - 1.8, -2), GOLD, Enum.Material.Foil, { CanCollide = false })
		local core = P(lobby, Vector3.new(1.6, 1.6, 1.6), c, Color3.fromHex("fff1d6"), Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false })
		light(core, "point", WARM, 34, 1.4)
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			P(lobby, Vector3.new(0.7, 0.7, 0.7), c * CFrame.new(math.cos(a) * 2.4, -0.4 - (i % 2) * 0.6, math.sin(a) * 2.4), Color3.fromHex("fff6e6"), Enum.Material.Glass,
				{ Shape = Enum.PartType.Ball, CanCollide = false, Reflectance = 0.3, Transparency = 0.2 })
		end
		P(lobby, Vector3.new(0.12, 5.4, 5.4), c * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Foil, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	end

	-- back wall: walnut panelling with a big glowing logo
	P(lobby, Vector3.new(W - 2, h - 1, 0.5), lcf * CFrame.new(0, (h - 1) / 2, -D / 2 + 0.9), Color3.fromHex("4a2f1c"), Enum.Material.WoodPlanks)
	for i = -3, 3 do
		P(lobby, Vector3.new(0.3, h - 1, 0.6), lcf * CFrame.new(i * 9.5, (h - 1) / 2, -D / 2 + 1), Color3.fromHex("2c1b10"), Enum.Material.Wood)
	end
	local logo = P(lobby, Vector3.new(34, 6, 0.6), lcf * CFrame.new(0, 8.4, -D / 2 + 1.4), Color3.fromHex("0f1013"), Enum.Material.SmoothPlastic)
	local ll = Build.label(logo, Enum.NormalId.Back, "OFFICE BOSS TYCOON", GOLD, nil, 40)
	ll.Font = Enum.Font.GothamBlack
	light(logo, "surface", WARM, 10, 1.2, Enum.NormalId.Back)

	-- reception desk: black marble, gold top, glowing front strip
	local rz = -D / 2 + 11
	P(lobby, Vector3.new(22, 3.6, 3.6), lcf * CFrame.new(0, 1.8, rz), Color3.fromHex("111216"), Enum.Material.Marble, { Reflectance = 0.1 })
	P(lobby, Vector3.new(22.4, 0.35, 4), lcf * CFrame.new(0, 3.75, rz), GOLD, Enum.Material.Foil)
	local strip = P(lobby, Vector3.new(21, 0.3, 0.12), lcf * CFrame.new(0, 0.7, rz + 1.85), accent, Enum.Material.Neon, { CanCollide = false })
	glow(strip, accent)
	for _, x in ipairs({ -5, 5 }) do
		P(lobby, Vector3.new(2.4, 1.5, 0.15), lcf * CFrame.new(x, 4.9, rz - 0.6) * CFrame.Angles(0, math.pi, 0), Color3.fromHex("3d7dff"), Enum.Material.Neon, { CanCollide = false })
	end

	-- marble columns with gold caps
	for _, cpos in ipairs({ Vector3.new(-14, 0, -8), Vector3.new(14, 0, -8), Vector3.new(-14, 0, 14), Vector3.new(14, 0, 14) }) do
		local cc = lcf * CFrame.new(cpos)
		P(lobby, Vector3.new(h - 1, 3, 3), cc * CFrame.new(0, (h - 1) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("f2f0eb"), Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
		for _, y in ipairs({ 0.4, h - 1.4 }) do
			P(lobby, Vector3.new(4, 0.8, 4), cc * CFrame.new(0, y, 0), GOLD, Enum.Material.Foil)
		end
	end

	-- lounge (east side) with sofas you can sit on
	P(lobby, Vector3.new(16, 0.14, 13), lcf * CFrame.new(24, 0.1, 6), Color3.fromHex("3a2f6b"), Enum.Material.Fabric, { CanCollide = false })
	sofa(lobby, lcf * CFrame.new(24, 0, 1) * CFrame.Angles(0, math.pi, 0), 10)
	sofa(lobby, lcf * CFrame.new(24, 0, 11), 10)
	P(lobby, Vector3.new(6, 0.3, 3), lcf * CFrame.new(24, 1.7, 6), Color3.fromHex("cfe3ee"), Enum.Material.Glass, { Transparency = 0.3 })
	P(lobby, Vector3.new(5, 1.5, 0.4), lcf * CFrame.new(24, 0.75, 6), GOLD, Enum.Material.Foil)

	-- live stats screen on the east wall
	local screen = P(lobby, Vector3.new(0.4, 8, 15), lcf * CFrame.new(W / 2 - 1.2, 7.5, -12), Color3.fromHex("0b0d10"), Enum.Material.SmoothPlastic)
	local stats = Build.label(screen, Enum.NormalId.Left, "", Color3.new(1, 1, 1), Color3.fromHex("0b1220"), 30)
	stats.Font = Enum.Font.GothamBold
	light(screen, "surface", Color3.fromHex("7fb4ff"), 10, 0.6, Enum.NormalId.Left)

	-- elevator bank (west wall): main doors with a prompt plus two decorative cars
	local prompt: ProximityPrompt? = nil
	for i, z in ipairs({ -12, 0, 12 }) do
		local ecf = lcf * CFrame.new(-W / 2 + 1.4, 0, z)
		local doors = P(lobby, Vector3.new(0.4, 9, 6.5), ecf * CFrame.new(0, 4.5, 0), Color3.fromHex("cfd4da"), Enum.Material.Metal, { Reflectance = 0.25, Name = if i == 2 then "ElevatorDoors" else "Doors" })
		P(lobby, Vector3.new(0.2, 9, 0.12), ecf * CFrame.new(0.21, 4.5, 0), Color3.fromHex("7a8088"), Enum.Material.Metal, { CanCollide = false })
		for _, s in ipairs({ -1, 1 }) do
			P(lobby, Vector3.new(0.6, 10, 0.8), ecf * CFrame.new(0.1, 5, s * 3.6), GOLD, Enum.Material.Foil)
		end
		P(lobby, Vector3.new(0.6, 0.8, 8), ecf * CFrame.new(0.1, 9.6, 0), GOLD, Enum.Material.Foil)
		local ind = P(lobby, Vector3.new(0.3, 1.4, 5), ecf * CFrame.new(0.2, 11, 0), Color3.fromHex("0b0d10"), Enum.Material.SmoothPlastic, { CanCollide = false })
		local il = Build.label(ind, Enum.NormalId.Right, if i == 2 then "⬆️ FLOORS 1-10  ·  👑" else "⬆️ " .. (if i == 1 then "STAFF" else "SERVICE"), Color3.fromHex("ff9a3d"), Color3.fromHex("0b0d10"), 40)
		il.Font = Enum.Font.Code
		if i == 2 then
			local p = Instance.new("ProximityPrompt")
			p.ActionText = "Elevator"
			p.ObjectText = "⬆️"
			p.MaxActivationDistance = 12
			p.RequiresLineOfSight = false
			p.Parent = doors
			prompt = p
		end
	end

	-- palms
	for _, c in ipairs({ { -30, 22 }, { 30, 22 }, { -30, -22 }, { 30, -22 }, { -12, -19 }, { 12, -19 } }) do
		palm(lobby, lcf * CFrame.new(c[1], 0, c[2]), 0.85)
	end

	-- outside: entrance canopy, gold door frame, planters with palms, bollard lights
	local front = lcf * CFrame.new(0, 0, D / 2)
	P(lobby, Vector3.new(26, 0.8, 11), front * CFrame.new(0, 11.2, 5.5), Color3.fromHex("14161a"), Enum.Material.Metal)
	local edge = P(lobby, Vector3.new(26, 0.3, 0.3), front * CFrame.new(0, 10.9, 11), accent, Enum.Material.Neon, { CanCollide = false })
	glow(edge, accent)
	for _, x in ipairs({ -8, 0, 8 }) do
		local dl = P(lobby, Vector3.new(1.2, 0.1, 1.2), front * CFrame.new(x, 10.75, 6), Color3.fromHex("fff1d6"), Enum.Material.Neon, { CanCollide = false })
		light(dl, "spot", WARM, 18, 2)
	end
	for _, s in ipairs({ -1, 1 }) do
		P(lobby, Vector3.new(1, 10.5, 1.2), front * CFrame.new(s * 9.5, 5.25, 0.2), GOLD, Enum.Material.Foil)
		P(lobby, Vector3.new(0.6, 10.5, 0.6), front * CFrame.new(s * 12.5, 5.25, 10.5), Color3.fromHex("14161a"), Enum.Material.Metal)
		palm(lobby, front * CFrame.new(s * 17, 0, 6), 1)
		for k = 0, 2 do
			local b = P(lobby, Vector3.new(0.8, 2.6, 0.8), front * CFrame.new(s * 5.5, 1.3, 3 + k * 4), Color3.fromHex("14161a"), Enum.Material.Metal)
			local cap = P(lobby, Vector3.new(0.85, 0.4, 0.85), b.CFrame * CFrame.new(0, 1.2, 0), WARM, Enum.Material.Neon, { CanCollide = false })
			light(cap, "point", WARM, 8, 0.8)
		end
	end
	local signPart = P(lobby, Vector3.new(24, 2.6, 0.4), front * CFrame.new(0, 12.9, 11), Color3.fromHex("0f1013"), Enum.Material.SmoothPlastic)
	local sign = Build.label(signPart, Enum.NormalId.Back, "Tower available", GOLD, nil, 40)
	sign.Font = Enum.Font.GothamBlack
	return sign, stats, prompt :: ProximityPrompt
end

-- ================== tower ==================
function Tower.build(index: number, parent: Instance): TowerHandles
	local plotCF = Layout.plotCFrame(index)
	local accent = Color3.fromHex(ACCENTS[(index - 1) % #ACCENTS + 1])
	local model = Build.model("Plot_" .. index, parent)
	model:SetAttribute("PlotIndex", index)
	local shell = Build.model("Shell", model)
	local windows: { { Part } } = {}
	local h = FH - 1

	for level = 0, LEVELS do
		local lcf = Layout.levelCFrame(plotCF, level)
		local lv = Build.model(if level == 0 then "Lobby" else "Floor" .. level, shell)
		P(lv, Vector3.new(W + 2, 1, D + 2), lcf * CFrame.new(0, -0.5, 0), FACADE, Enum.Material.Concrete, { Name = "Slab" })
		local panes = {}
		local function add(list: { Part })
			for _, p in ipairs(list) do
				table.insert(panes, p)
			end
		end
		add(wall(lv, lcf * CFrame.new(0, 0, -D / 2), W, h, true, nil))
		add(wall(lv, lcf * CFrame.new(0, 0, D / 2), W, h, true, if level == 0 then { 0, 18, 10.5 } else nil))
		add(wall(lv, lcf * CFrame.new(W / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), D, h, true, nil))
		wall(lv, lcf * CFrame.new(-W / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), D, h, false, nil)
		if level >= 1 then
			windows[level] = panes
		else
			for _, p in ipairs(panes) do
				p:SetAttribute("Lit", true) -- the lobby is always lit
			end
		end
	end

	-- corner fins in the tower's accent colour; they glow at night
	local top = (LEVELS + 1) * FH
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local fin = P(shell, Vector3.new(1.4, top + 3, 1.4), plotCF * CFrame.new(c[1] * (W / 2 + 0.9), (top + 3) / 2, c[2] * (D / 2 + 0.9)), accent:Lerp(Color3.new(0.15, 0.15, 0.18), 0.55), Enum.Material.Metal)
		glow(fin, accent)
	end

	-- roof with a glowing crown band (hidden once the penthouse is built on top)
	local roof = Build.model("Roof", model)
	local rcf = Layout.levelCFrame(plotCF, LEVELS + 1)
	P(roof, Vector3.new(W + 2, 1, D + 2), rcf * CFrame.new(0, -0.5, 0), Color3.fromHex("6f747b"), Enum.Material.Concrete)
	for _, s in ipairs({ { 0, -D / 2, W }, { 0, D / 2, W }, { W / 2, 0, D }, { -W / 2, 0, D } }) do
		local rot = if s[2] == 0 then CFrame.Angles(0, math.rad(90), 0) else CFrame.new()
		P(roof, Vector3.new(s[3] + 2, 3, 1), rcf * CFrame.new(s[1], 1.5, s[2]) * rot, FRAME, Enum.Material.Concrete)
		local band = P(roof, Vector3.new(s[3] + 2.2, 0.5, 1.2), rcf * CFrame.new(s[1], 3.1, s[2]) * rot, accent, Enum.Material.Metal, { CanCollide = false })
		glow(band, accent)
	end

	local lobbyM = shell:FindFirstChild("Lobby") :: Model
	local sign, stats, prompt = buildLobby(lobbyM, Layout.levelCFrame(plotCF, 0), accent)

	return { model = model, plotCF = plotCF, sign = sign, stats = stats, windows = windows, elevatorPrompt = prompt, roof = roof }
end

function Tower.setFloorLit(t: TowerHandles, level: number, lit: boolean)
	for _, p in ipairs(t.windows[level] or {}) do
		p:SetAttribute("Lit", lit)
	end
end

-- ================== city ==================
-- Only built if the place has no "City" folder of your own.
function Tower.buildCity()
	if workspace:FindFirstChild("City") then
		return
	end
	local rng = Random.new(42)
	local city = Instance.new("Folder")
	city.Name = "City"
	city.Parent = workspace

	P(city, Vector3.new(1600, 2, 1600), CFrame.new(0, -1.05, 0), Color3.fromHex("4f7d43"), Enum.Material.Grass)
	-- plaza
	P(city, Vector3.new(0.3, 150, 150), CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("c9c3b6"), Enum.Material.Pavement, { Shape = Enum.PartType.Cylinder })
	P(city, Vector3.new(0.34, 110, 110), CFrame.new(0, 0.01, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("b3ab9c"), Enum.Material.Cobblestone, { Shape = Enum.PartType.Cylinder })

	-- fountain
	P(city, Vector3.new(2.4, 32, 32), CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("ece8df"), Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	local water = P(city, Vector3.new(0.3, 29, 29), CFrame.new(0, 2.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("2f8fc4"), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.25, Reflectance = 0.2 })
	light(water, "point", Color3.fromHex("6ac2ff"), 26, 1)
	P(city, Vector3.new(7, 3, 3), CFrame.new(0, 5.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("ece8df"), Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	P(city, Vector3.new(1.2, 11, 11), CFrame.new(0, 9.4, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Foil, { Shape = Enum.PartType.Cylinder })
	local jet = P(city, Vector3.new(1, 1, 1), CFrame.new(0, 10.2, 0), Color3.fromHex("bfe6ff"), Enum.Material.Glass, { Transparency = 1, CanCollide = false })
	local spray = Instance.new("ParticleEmitter")
	spray.Color = ColorSequence.new(Color3.fromHex("d8f0ff"))
	spray.LightEmission = 0.6
	spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.2) })
	spray.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	spray.Lifetime = NumberRange.new(1.1, 1.5)
	spray.Rate = 70
	spray.Speed = NumberRange.new(16, 20)
	spray.SpreadAngle = Vector2.new(14, 14)
	spray.Acceleration = Vector3.new(0, -30, 0)
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = jet

	-- roads with sidewalks and street lamps
	for i = 1, Layout.MAX_PLOTS do
		local tcf = Layout.plotCFrame(i)
		local dir = tcf.Position.Unit
		local len = Layout.PLOT_RADIUS - D / 2 - 14 - 70 -- stop short of the tower entrance
		local mid = dir * (70 + len / 2)
		local cf = CFrame.lookAt(mid, mid + dir)
		P(city, Vector3.new(16, 0.2, len), cf * CFrame.new(0, 0.02, 0), Color3.fromHex("33363b"), Enum.Material.Asphalt)
		P(city, Vector3.new(0.4, 0.22, len), cf * CFrame.new(0, 0.03, 0), Color3.fromHex("e8d27a"), Enum.Material.SmoothPlastic, { CanCollide = false })
		for _, s in ipairs({ -1, 1 }) do
			P(city, Vector3.new(6, 0.5, len), cf * CFrame.new(s * 11, 0.15, 0), Color3.fromHex("bdb7ab"), Enum.Material.Pavement)
			for k = 0, 2 do
				local lp = cf * CFrame.new(s * 12.5, 0, -len / 2 + 22 + k * (len - 44) / 2)
				P(city, Vector3.new(0.6, 14, 0.6), lp * CFrame.new(0, 7, 0), Color3.fromHex("1d1f23"), Enum.Material.Metal)
				P(city, Vector3.new(3, 0.4, 0.5), lp * CFrame.new(-s * 1.3, 13.8, 0), Color3.fromHex("1d1f23"), Enum.Material.Metal)
				local bulb = P(city, Vector3.new(1.2, 0.5, 1.2), lp * CFrame.new(-s * 2.6, 13.4, 0), Color3.fromHex("fff1d6"), Enum.Material.Neon, { CanCollide = false })
				light(bulb, "spot", WARM, 26, 1.6)
			end
		end
	end

	-- trees around the plaza and between towers
	local function tree(pos: Vector3, s: number)
		P(city, Vector3.new(1.2, 7, 1.2) * s, CFrame.new(pos + Vector3.new(0, 3.5 * s, 0)), Color3.fromHex("5a4632"), Enum.Material.Wood)
		for k = 0, 2 do
			local off = Vector3.new(math.cos(k * 2.1) * 1.4, 7.5 + k * 1.2, math.sin(k * 2.1) * 1.4) * s
			P(city, Vector3.new(6, 6, 6) * s * (1 - k * 0.15), CFrame.new(pos + off), Color3.fromHex("3f7f3a"):Lerp(Color3.fromHex("6aa84f"), rng:NextNumber()), Enum.Material.Grass,
				{ Shape = Enum.PartType.Ball, CanCollide = false })
		end
	end
	for i = 0, 15 do
		local a = (i + 0.5) / 16 * math.pi * 2
		tree(Vector3.new(math.sin(a) * 82, 0, math.cos(a) * 82), 1 + rng:NextNumber() * 0.3)
	end
	for i = 1, Layout.MAX_PLOTS do
		local a = (i - 0.5) / Layout.MAX_PLOTS * math.pi * 2
		for k = 0, 2 do
			local r = 160 + k * 45
			tree(Vector3.new(math.sin(a) * r, 0, math.cos(a) * r), 1.1 + rng:NextNumber() * 0.4)
		end
	end

	-- background skyline: a ring of towers with window bands that glow at night
	local tones = { "2a3340", "3a4250", "4a4f58", "1f2630", "565c66" }
	for i = 0, 43 do
		local a = i / 44 * math.pi * 2 + rng:NextNumber() * 0.05
		local r = 430 + rng:NextNumber() * 170
		local w, d, hgt = 30 + rng:NextNumber() * 36, 30 + rng:NextNumber() * 36, 70 + rng:NextNumber() * 190
		local base = CFrame.new(math.sin(a) * r, 0, math.cos(a) * r) * CFrame.Angles(0, a, 0)
		local tone = Color3.fromHex(tones[rng:NextInteger(1, #tones)])
		P(city, Vector3.new(w, hgt, d), base * CFrame.new(0, hgt / 2, 0), tone, if rng:NextNumber() < 0.5 then Enum.Material.Glass else Enum.Material.Concrete, { Reflectance = 0.08 })
		local n = math.floor(hgt / 14)
		for k = 1, n - 1 do
			local band = P(city, Vector3.new(w + 0.3, 2.2, d + 0.3), base * CFrame.new(0, k * 14, 0), tone:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Glass, { CanCollide = false })
			band:SetAttribute("Win", true)
			band:SetAttribute("Lit", rng:NextNumber() < 0.7)
		end
		if rng:NextNumber() < 0.35 then
			local beacon = P(city, Vector3.new(1.2, 1.2, 1.2), base * CFrame.new(0, hgt + 3, 0), Color3.fromHex("ff3344"), Enum.Material.Neon, { CanCollide = false })
			P(city, Vector3.new(0.4, 6, 0.4), base * CFrame.new(0, hgt + 3, 0), Color3.fromHex("1d1f23"), Enum.Material.Metal)
			local _ = beacon
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 0.4, 10)
	spawn.CFrame = CFrame.new(0, 0.2, 40)
	spawn.Material = Enum.Material.Marble
	spawn.Color = Color3.fromHex("c9c3b6")
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = city
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
end

return Tower
