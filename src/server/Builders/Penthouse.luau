--!strict
-- Penthouse shell (two-storey glass suite, mezzanine, spiral stairs, central lift) and the
-- placeholder decor for every catalog item. Each decor piece first tries ReplicatedStorage.Assets
-- (name = "<spotKey>_<tier-1>", e.g. "car_3", the same node names as dev/blender/build_decor.py)
-- so imported Blender meshes replace the primitives.

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Layout = require(Shared.Layout)
local Build = require(Shared.Build)
local Catalog = require(Shared.PenthouseCatalog)

local Penthouse = {}

local M = Layout.M
local W = Layout.HALF_W * 2 * M
local D = Layout.HALF_D * 2 * M
local H = Catalog.HEIGHT * M
local MZ = Catalog.MEZZ * M
local EDGE = Catalog.MEZZ_EDGE * M

local FRAME = Color3.fromHex("1b1c1f")
local GLASS = Color3.fromHex("cfe3ee")

export type Shell = {
	model: Model,
	cf: CFrame,
	elevatorPrompt: ProximityPrompt,
	liftUp: ProximityPrompt,
	liftDown: ProximityPrompt,
	shopPrompt: ProximityPrompt,
	decor: Model,
}

-- [CHANGED] the suite is turned around so its big open lounge and glass wall look toward the city
-- centre and the fountain (the mezzanine now sits on the outer side of the tower).
function Penthouse.levelCFrame(plotCF: CFrame): CFrame
	return Layout.levelCFrame(plotCF, #Config.Floors + 1) * CFrame.Angles(0, math.pi, 0)
end

local function prompt(parent: Instance, action: string, object: string?, dist: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object or ""
	p.MaxActivationDistance = dist or 9
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

function Penthouse.buildShell(plotCF: CFrame, parent: Instance): Shell
	local cf = Penthouse.levelCFrame(plotCF)
	local m = Build.model("Penthouse", parent)

	-- floor (marble) and roof
	Build.part({ Name = "Floor", Size = Vector3.new(W + 2, 1, D + 2), CFrame = cf * CFrame.new(0, -0.5, 0),
		Color = Color3.fromHex("f3f1ec"), Material = Enum.Material.Marble, Parent = m })
	Build.part({ Name = "Roof", Size = Vector3.new(W + 4, 1, D + 4), CFrame = cf * CFrame.new(0, H + 0.5, 0),
		Color = FRAME, Material = Enum.Material.Metal, Parent = m })

	-- glass walls on three sides, solid west wall with the elevator
	local function glassWall(wcf: CFrame, len: number)
		Build.part({ Name = "Glass", Size = Vector3.new(len, H, 0.4), CFrame = wcf * CFrame.new(0, H / 2, 0),
			Color = GLASS, Material = Enum.Material.Glass, Transparency = 0.7, Reflectance = 0.1, Parent = m })
		local n = math.floor(len / 10)
		for i = 0, n do
			Build.part({ Name = "Mullion", Size = Vector3.new(0.5, H, 0.6),
				CFrame = wcf * CFrame.new(-len / 2 + i * len / n, H / 2, 0), Color = FRAME, Material = Enum.Material.Metal, Parent = m })
		end
	end
	glassWall(cf * CFrame.new(0, 0, -D / 2), W)
	glassWall(cf * CFrame.new(0, 0, D / 2), W)
	glassWall(cf * CFrame.new(W / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), D)
	Build.part({ Name = "WestWall", Size = Vector3.new(1, H, D), CFrame = cf * CFrame.new(-W / 2, H / 2, 0),
		Color = Color3.fromHex("e6e1d8"), Material = Enum.Material.Plaster, Parent = m })

	-- mezzanine slab + glass balustrade
	local mzDepth = D / 2 - EDGE
	Build.part({ Name = "Mezzanine", Size = Vector3.new(W, 0.8, mzDepth), CFrame = cf * CFrame.new(0, MZ - 0.4, EDGE + mzDepth / 2),
		Color = Color3.fromHex("5a3822"), Material = Enum.Material.WoodPlanks, Parent = m })
	local liftX = Catalog.LIFT.X * M
	local stairX = Catalog.STAIR_CENTER.X * M
	-- railing with openings for the lift and the stairs
	local function rail(x0: number, x1: number)
		if x1 - x0 < 0.5 then
			return
		end
		Build.part({ Name = "Rail", Size = Vector3.new(x1 - x0, 3.2, 0.3), CFrame = cf * CFrame.new((x0 + x1) / 2, MZ + 1.6, EDGE),
			Color = GLASS, Material = Enum.Material.Glass, Transparency = 0.5, Parent = m })
		Build.part({ Name = "Handrail", Size = Vector3.new(x1 - x0, 0.3, 0.5), CFrame = cf * CFrame.new((x0 + x1) / 2, MZ + 3.3, EDGE),
			Color = Color3.fromHex("d2ab62"), Material = Enum.Material.Metal, Parent = m })
	end
	rail(-W / 2, stairX - 3)
	rail(stairX + 3, liftX - 3)
	rail(liftX + 3, W / 2)

	-- spiral stairs: 22 steps over 300 degrees, finishing at the mezzanine edge
	local sc = cf * CFrame.new(stairX, 0, Catalog.STAIR_CENTER.Z * M)
	local r = 5
	local steps = 22
	Build.part({ Name = "StairPole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(MZ + 4, 1, 1),
		CFrame = sc * CFrame.new(0, (MZ + 4) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromHex("d2ab62"),
		Material = Enum.Material.Metal, Parent = m })
	for i = 1, steps do
		local a = math.rad(-300 + 300 * i / steps)
		local y = MZ * i / steps
		Build.part({ Name = "Step", Size = Vector3.new(1.9, 0.5, r),
			CFrame = sc * CFrame.Angles(0, a, 0) * CFrame.new(0, y - 0.25, r / 2 + 0.3),
			Color = Color3.fromHex("8a6644"), Material = Enum.Material.Wood, Parent = m })
	end

	-- [NEW] landing at the top of the stairs: a wide platform to step onto before the mezzanine.
	-- It sits over the last step and spreads to the open side only, so it never hangs over the steps below.
	do
		local sz = Catalog.STAIR_CENTER.Z * M
		local x0, x1 = stairX - 0.95, stairX + 3
		local z0, z1 = sz + 2.8, EDGE + 0.4
		Build.part({ Name = "StairLanding", Size = Vector3.new(x1 - x0, 0.6, z1 - z0), CFrame = cf * CFrame.new((x0 + x1) / 2, MZ - 0.3, (z0 + z1) / 2),
			Color = Color3.fromHex("8a6644"), Material = Enum.Material.Wood, Parent = m })
		Build.part({ Name = "LandingTrim", Size = Vector3.new(x1 - x0, 0.12, 0.25), CFrame = cf * CFrame.new((x0 + x1) / 2, MZ + 0.03, z0 + 0.12),
			Color = Color3.fromHex("d2ab62"), Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	end

	-- central lift: a glass tube with call buttons up and down
	local lc = cf * CFrame.new(liftX, 0, Catalog.LIFT.Z * M)
	Build.part({ Name = "LiftTube", Shape = Enum.PartType.Cylinder, Size = Vector3.new(H, 6, 6),
		CFrame = lc * CFrame.new(0, H / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = GLASS,
		Material = Enum.Material.Glass, Transparency = 0.8, CanCollide = false, Parent = m })
	local padDown = Build.part({ Name = "LiftPadDown", Size = Vector3.new(5, 0.3, 5), CFrame = lc * CFrame.new(0, 0.15, 0),
		Color = Color3.fromHex("d2ab62"), Material = Enum.Material.Metal, Parent = m })
	local padUp = Build.part({ Name = "LiftPadUp", Size = Vector3.new(5, 0.3, 5),
		CFrame = cf * CFrame.new(liftX, MZ + 0.15, EDGE + 3), Color = Color3.fromHex("d2ab62"), Material = Enum.Material.Metal, Parent = m })
	local liftUp = prompt(padDown, "Ride up", "Lift")
	local liftDown = prompt(padUp, "Ride down", "Lift")

	-- elevator doors back down the tower
	local doors = Build.part({ Name = "ElevatorDoors", Size = Vector3.new(0.4, 8, 6), CFrame = cf * CFrame.new(-W / 2 + 0.8, 4, Catalog.ARRIVE.Z * M),
		Color = Color3.fromHex("c9a15a"), Material = Enum.Material.Metal, Reflectance = 0.2, Parent = m })
	local elevatorPrompt = prompt(doors, "Elevator", "⬆️", 12)

	-- [NEW] concierge desk by the elevator: walk up and shop for penthouse decor
	local dcf = cf * CFrame.new(-W / 2 + 1.9, 0, -1.8)
	Build.part({ Name = "ConciergeBase", Size = Vector3.new(2.8, 3.3, 6.4), CFrame = dcf * CFrame.new(0, 1.65, 0), Color = Color3.fromHex("1f1d1b"),
		Material = Enum.Material.Wood, Parent = m })
	Build.part({ Name = "ConciergeTrim", Size = Vector3.new(0.12, 0.25, 6.5), CFrame = dcf * CFrame.new(1.45, 2.6, 0), Color = Color3.fromHex("d2ab62"),
		Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	Build.part({ Name = "ConciergeTop", Size = Vector3.new(3.2, 0.25, 6.8), CFrame = dcf * CFrame.new(0.1, 3.42, 0), Color = Color3.fromHex("f3f1ec"),
		Material = Enum.Material.Marble, Parent = m })
	local tablet = Build.part({ Name = "ShopTablet", Size = Vector3.new(0.15, 1.5, 2.3), CFrame = dcf * CFrame.new(0.4, 4.25, 0) * CFrame.Angles(0, 0, math.rad(-20)),
		Color = Color3.fromHex("0b0d10"), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = m })
	local tl = Build.label(tablet, Enum.NormalId.Right, "👑 DECOR\nTap to shop", Color3.fromHex("ffd84d"), Color3.fromHex("14161a"), 60)
	tl.TextWrapped = true
	Build.part({ Name = "TabletStand", Size = Vector3.new(0.3, 0.7, 0.3), CFrame = dcf * CFrame.new(0.2, 3.8, 0), Color = Color3.fromHex("d2ab62"),
		Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	Build.part({ Name = "Bell", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = dcf * CFrame.new(0.6, 3.7, 2.2), Color = Color3.fromHex("d2ab62"),
		Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	local wallSign = Build.part({ Name = "DecorSign", Size = Vector3.new(0.2, 1.8, 9), CFrame = cf * CFrame.new(-W / 2 + 0.6, 8.2, -1.8), Color = Color3.fromHex("14161a"),
		Parent = m })
	Build.label(wallSign, Enum.NormalId.Right, "👑 PENTHOUSE DECOR", Color3.fromHex("ffd84d"))
	local shopPrompt = prompt(tablet, "Shop decor", "Concierge", 11)
	shopPrompt.HoldDuration = 0

	-- soft interior lights
	for _, p in ipairs({ Vector3.new(-18, H - 1, -10), Vector3.new(18, H - 1, -10), Vector3.new(0, H - 1, 0), Vector3.new(0, MZ - 1.2, 18) }) do
		local holder = Build.part({ Name = "Light", Size = Vector3.new(1, 0.2, 1), CFrame = cf * CFrame.new(p), Transparency = 1,
			CanCollide = false, Parent = m })
		local l = Instance.new("PointLight")
		l.Range = 40
		l.Brightness = 1.2
		l.Color = Color3.fromHex("fff1d6")
		l.Shadows = false
		l.Parent = holder
	end

	local decor = Build.model("Decor", m)
	return { model = m, cf = cf, elevatorPrompt = elevatorPrompt, liftUp = liftUp, liftDown = liftDown, shopPrompt = shopPrompt, decor = decor }
end

-- ================== decor ==================

type Pal = { main: Color3, fabric: Color3, metal: Color3, mainMat: Enum.Material, fabMat: Enum.Material, metMat: Enum.Material }

local PALETTES: { Pal } = {
	{ main = Color3.fromHex("5a3822"), fabric = Color3.fromHex("8a4a24"), metal = Color3.fromHex("9a7a52"),
		mainMat = Enum.Material.Wood, fabMat = Enum.Material.Leather, metMat = Enum.Material.Metal },
	{ main = Color3.fromHex("f3f1ec"), fabric = Color3.fromHex("1f5f48"), metal = Color3.fromHex("c9a15a"),
		mainMat = Enum.Material.Marble, fabMat = Enum.Material.Fabric, metMat = Enum.Material.Metal },
	{ main = Color3.fromHex("cfe3ee"), fabric = Color3.fromHex("ece7df"), metal = Color3.fromHex("eef1f4"),
		mainMat = Enum.Material.Glass, fabMat = Enum.Material.Fabric, metMat = Enum.Material.Metal },
	{ main = Color3.fromHex("f2c25a"), fabric = Color3.fromHex("141416"), metal = Color3.fromHex("f2c25a"),
		mainMat = Enum.Material.Foil, fabMat = Enum.Material.Leather, metMat = Enum.Material.Foil },
}

local function P(m: Model, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, extra: { [string]: any }?): Part
	local p = Build.part({ Size = size, CFrame = cf, Color = color, Material = mat, Parent = m })
	if extra then
		for k, v in pairs(extra) do
			(p :: any)[k] = v
		end
	end
	if mat == Enum.Material.Glass then
		p.Transparency = 0.45
	end
	return p
end

local function seat(m: Model, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Seat
	local s = Instance.new("Seat")
	s.Anchored = true
	s.Size = size
	s.CFrame = cf
	s.Color = color
	s.Material = mat
	s.TopSurface = Enum.SurfaceType.Smooth
	s.Parent = m
	return s
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

-- each builder gets the model, a base CFrame (floor level, facing -z), the box (studs) and tier
local K: { [string]: (Model, CFrame, Vector3, number, Pal, number?, number?) -> () } = {}

K.sofa = function(m, c, b, t, pal)
	local curve = t == 3
	P(m, Vector3.new(b.X, b.Y * 0.5, b.Z), c * CFrame.new(0, b.Y * 0.25, 0), pal.fabric, pal.fabMat)
	P(m, Vector3.new(b.X, b.Y * 1.1, b.Z * 0.3), c * CFrame.new(0, b.Y * 0.55, b.Z * 0.35) * CFrame.Angles(if curve then 0.15 else 0, 0, 0), pal.fabric, pal.fabMat)
	for _, sx in ipairs({ -1, 1 }) do
		P(m, Vector3.new(b.Z * 0.25, b.Y * 0.8, b.Z), c * CFrame.new(sx * (b.X / 2 - b.Z * 0.125), b.Y * 0.4, 0), pal.fabric, pal.fabMat)
	end
	if t == 2 or t == 4 then
		P(m, Vector3.new(b.X + 0.4, 0.4, b.Z + 0.4), c * CFrame.new(0, 0.2, 0), pal.metal, pal.metMat)
	end
	local n = 3
	for i = 1, n do
		local x = (i - (n + 1) / 2) * (b.X - b.Z * 0.5) / n
		seat(m, Vector3.new((b.X - b.Z * 0.5) / n - 0.2, 0.4, b.Z * 0.6), c * CFrame.new(x, b.Y * 0.52, -b.Z * 0.1), pal.fabric, pal.fabMat)
	end
end

K.table = function(m, c, b, t, pal)
	local top = if t == 3 then GLASS else (if t == 4 then Color3.fromHex("141416") else pal.main)
	P(m, Vector3.new(b.X, 0.3, b.Z), c * CFrame.new(0, b.Y - 0.15, 0), top, if t == 3 then Enum.Material.Glass else pal.mainMat)
	if t == 2 then
		P(m, Vector3.new(b.Y - 0.3, b.X * 0.8, b.X * 0.8), c * CFrame.new(0, (b.Y - 0.3) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), pal.main, pal.mainMat, { Shape = Enum.PartType.Cylinder })
	else
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				P(m, Vector3.new(0.3, b.Y - 0.3, 0.3), c * CFrame.new(sx * (b.X / 2 - 0.3), (b.Y - 0.3) / 2, sz * (b.Z / 2 - 0.3)), pal.metal, pal.metMat)
			end
		end
	end
	if t == 4 then
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2
			P(m, Vector3.new(0.25, 0.25, 0.25), c * CFrame.new(math.cos(a) * b.X * 0.45, b.Y + 0.05, math.sin(a) * b.Z * 0.42), Color3.new(1, 1, 1), Enum.Material.Glass, { Reflectance = 0.6 })
		end
	end
end

K.rug = function(m, c, b, t, pal)
	local cols = { Color3.fromHex("8c8c8c"), Color3.fromHex("7a2b1b"), Color3.fromHex("3a2f6b"), Color3.fromHex("c9a15a") }
	P(m, Vector3.new(b.X, 0.12, b.Z), c * CFrame.new(0, 0.06, 0), cols[t], Enum.Material.Fabric, { CanCollide = false })
	P(m, Vector3.new(b.X * 0.7, 0.13, b.Z * 0.6), c * CFrame.new(0, 0.07, 0), cols[t]:Lerp(Color3.new(1, 1, 1), 0.25), Enum.Material.Fabric, { CanCollide = false })
end

K.chand = function(m, c, b, t, pal, ceiling)
	local top = (ceiling or H) - 0.5
	local hang = c * CFrame.new(0, top - b.Y * 0.5, 0)
	P(m, Vector3.new(0.2, b.Y * 0.5, 0.2), c * CFrame.new(0, top - b.Y * 0.25, 0), pal.metal, pal.metMat)
	local glow = Color3.fromHex("fff1d8")
	if t == 1 or t == 2 then
		local n = if t == 1 then 9 else 16
		for i = 1, n do
			local a = i / n * math.pi * 2
			local rr = b.X * (if t == 1 then 0.35 else 0.3) * (if i % 2 == 0 then 1 else 0.6)
			local drop = (if t == 1 then 1 else 2.5) * ((i % 3) / 2)
			local bulb = P(m, Vector3.new(0.7, 0.7, 0.7), hang * CFrame.new(math.cos(a) * rr, -drop, math.sin(a) * rr), if t == 1 then glow else Color3.new(1, 1, 1),
				if t == 1 then Enum.Material.Neon else Enum.Material.Glass, { Shape = Enum.PartType.Ball, CanCollide = false })
			if i == 1 then
				light(bulb, glow, 30, 1.5)
			end
		end
	elseif t == 3 then
		for i = 1, 3 do
			local rr = b.X * 0.18 * i
			for k = 0, 15 do
				local a = k / 16 * math.pi * 2
				P(m, Vector3.new(rr * 0.42, 0.25, 0.25), hang * CFrame.new(math.cos(a) * rr, -i * 0.8, math.sin(a) * rr) * CFrame.Angles(0, -a + math.pi / 2, 0), glow, Enum.Material.Neon, { CanCollide = false })
			end
		end
		light((m:FindFirstChildWhichIsA("Part") :: Part), glow, 34, 1.6)
	else
		local core = P(m, Vector3.new(1.6, 1.6, 1.6), hang, pal.metal, Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false })
		light(core, Color3.fromHex("ffd27a"), 36, 1.8)
		for i = 0, 23 do
			local a = i / 24 * math.pi * 2
			local len = if i % 2 == 0 then b.X * 0.55 else b.X * 0.35
			P(m, Vector3.new(len, 0.15, 0.15), hang * CFrame.Angles(0, a, (i % 4) * 0.25) * CFrame.new(len / 2, 0, 0), pal.metal, Enum.Material.Foil, { CanCollide = false })
		end
	end
end

K.car = function(m, c, b, t, pal)
	if t == 1 then -- scooter
		local col = Color3.fromHex("8fd3c7")
		P(m, Vector3.new(1.2, 1.8, 4), c * CFrame.new(0, 1.4, 0), col, Enum.Material.SmoothPlastic)
		for _, z in ipairs({ -1.8, 1.8 }) do
			P(m, Vector3.new(0.5, 1.4, 1.4), c * CFrame.new(0, 0.7, z), Color3.fromHex("1d1f23"), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
		end
		P(m, Vector3.new(2, 0.3, 0.3), c * CFrame.new(0, 3, -1.6), Color3.fromHex("cfd4da"), Enum.Material.Metal)
		return
	end
	local body = ({ Color3.fromHex("b3242a"), Color3.fromHex("14161c"), pal.main })[t - 1]
	local mat = if t == 4 then Enum.Material.Foil else Enum.Material.SmoothPlastic
	local L, Wd = b.X * 0.95, b.Z * 0.45
	P(m, Vector3.new(Wd, b.Y * 0.55, L), c * CFrame.new(0, b.Y * 0.45, 0), body, mat, { Reflectance = 0.25 })
	P(m, Vector3.new(Wd * 0.85, b.Y * 0.4, L * 0.4), c * CFrame.new(0, b.Y * 0.85, L * 0.05), if t == 2 then body else Color3.fromHex("0f1115"), if t == 2 then mat else Enum.Material.Glass)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P(m, Vector3.new(0.9, 2.1, 2.1), c * CFrame.new(sx * Wd / 2, 1.05, sz * L * 0.32), Color3.fromHex("1d1f23"), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
		end
	end
	local lamp = P(m, Vector3.new(Wd * 0.8, 0.3, 0.2), c * CFrame.new(0, b.Y * 0.5, -L / 2), Color3.fromHex("fff6d8"), Enum.Material.Neon)
	lamp.Name = "Headlights"
end

K.sculpt = function(m, c, b, t, pal)
	P(m, Vector3.new(b.X * 1.4, 1.6, b.X * 1.4), c * CFrame.new(0, 0.8, 0), Color3.fromHex("1d1f23"), Enum.Material.Marble)
	local top = Build.model("Spinner", m)
	local y = 1.6 + (b.Y - 1.6) / 2
	if t == 1 then
		for i = 0, 2 do
			P(top :: any, Vector3.new(0.4, b.X * 1.6, b.X * 1.6), c * CFrame.new(0, y, 0) * CFrame.Angles(0, i * math.pi / 3, 0), Color3.fromHex("f3f1ec"), Enum.Material.Marble,
				{ Shape = Enum.PartType.Cylinder, Transparency = 0 })
		end
	elseif t == 2 then
		for i = 0, 8 do
			local a = i / 9 * math.pi * 2
			P(top :: any, Vector3.new(0.5, 1.8, 0.5), c * CFrame.new(math.cos(a) * 0.9, y, math.sin(a) * 0.9) * CFrame.Angles(math.cos(a) * 0.5, 0, math.sin(a) * 0.5),
				Color3.fromHex("7a3bd0"), Enum.Material.Neon)
		end
	elseif t == 3 then
		local orb = P(top :: any, Vector3.new(b.X * 1.5, b.X * 1.5, b.X * 1.5), c * CFrame.new(0, y + 1, 0), pal.metal, Enum.Material.Foil, { Shape = Enum.PartType.Ball })
		light(orb, Color3.fromHex("ffd27a"), 12, 1)
	else
		local d = P(top :: any, Vector3.new(b.X * 1.4, b.X * 1.4, b.X * 1.4), c * CFrame.new(0, y + 0.6, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
			Color3.fromHex("f6faff"), Enum.Material.Glass, { Reflectance = 0.5 })
		d.Transparency = 0.25
		light(d, Color3.new(1, 1, 1), 14, 1.2)
	end
end

K.bar = function(m, c, b, t, pal)
	if t == 1 then -- drinks cart
		P(m, Vector3.new(b.X * 0.4, 0.2, b.Z * 0.4), c * CFrame.new(0, 2.4, 0), pal.metal, pal.metMat)
		P(m, Vector3.new(b.X * 0.4, 0.2, b.Z * 0.4), c * CFrame.new(0, 1.2, 0), pal.metal, pal.metMat)
		for i = 1, 4 do
			P(m, Vector3.new(0.3, 0.9, 0.3), c * CFrame.new(-1 + i * 0.45, 2.95, 0), Color3.fromHex("ff9a3c"):Lerp(Color3.fromHex("6bd36b"), i / 4), Enum.Material.Glass)
		end
		return
	end
	local top = if t == 3 then Color3.fromHex("ffa850") else pal.main
	local counter = P(m, Vector3.new(b.X, b.Y * 0.9, b.Z * 0.4), c * CFrame.new(0, b.Y * 0.45, b.Z * 0.1), top, if t == 3 then Enum.Material.Neon else pal.mainMat)
	if t == 3 then
		counter.Transparency = 0.2
		light(counter, Color3.fromHex("ffa850"), 16, 1)
	end
	P(m, Vector3.new(b.X + 0.3, 0.25, b.Z * 0.5), c * CFrame.new(0, b.Y * 0.9 + 0.12, b.Z * 0.1), Color3.fromHex("5a3822"), Enum.Material.Wood)
	for i = 1, 4 do
		local x = (i - 2.5) * b.X / 4.5
		P(m, Vector3.new(0.3, b.Y * 0.55, 0.3), c * CFrame.new(x, b.Y * 0.27, -b.Z * 0.3), pal.metal, pal.metMat)
		seat(m, Vector3.new(1.4, 0.35, 1.4), c * CFrame.new(x, b.Y * 0.57, -b.Z * 0.3) * CFrame.Angles(0, math.pi, 0), pal.fabric, pal.fabMat)
	end
	if t == 4 then
		for i = 0, 5 do
			P(m, Vector3.new(0.5, 0.7, 0.5), c * CFrame.new(-1.2 + i * 0.48, b.Y * 0.9 + 0.6, b.Z * 0.1), Color3.fromHex("ffe48a"), Enum.Material.Glass)
		end
	end
end

K.aqua = function(m, c, b, t, pal)
	local cyl = t == 2
	local hgt = if cyl then H - 0.4 else b.Y * 1.4
	local w = if cyl then b.Z * 1.6 else b.X
	if cyl then
		P(m, Vector3.new(hgt, w, w), c * CFrame.new(0, hgt / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("2f8fc4"), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder })
	else
		P(m, Vector3.new(w * 1.02, 1, b.Z * 1.02), c * CFrame.new(0, 0.5, 0), Color3.fromHex("141416"), Enum.Material.Metal)
		P(m, Vector3.new(w, hgt, b.Z), c * CFrame.new(0, 1 + hgt / 2, 0), Color3.fromHex("2f8fc4"), Enum.Material.Glass)
	end
	local fish = Build.model("Fish", m)
	local n = if t == 3 then 2 else 7
	for i = 1, n do
		local col = if t == 3 then Color3.fromHex("8a9099") else Color3.fromHSV((i * 0.13) % 1, 0.8, 1)
		local size = if t == 3 then Vector3.new(0.6, 0.7, 2.4) else Vector3.new(0.25, 0.45, 0.6)
		P(fish :: any, size, c * CFrame.new((i / n - 0.5) * w * 0.7, 2 + (i % 3) * hgt * 0.22, 0), col, Enum.Material.SmoothPlastic, { CanCollide = false })
	end
	local lamp = P(m, Vector3.new(0.4, 0.4, 0.4), c * CFrame.new(0, hgt, 0), Color3.fromHex("9fd0f2"), Enum.Material.Neon, { CanCollide = false })
	light(lamp, Color3.fromHex("6ac2ff"), 14, 1)
end

K.desk = function(m, c, b, t, pal)
	local top = if t == 2 then GLASS else pal.main
	P(m, Vector3.new(b.X, 0.35, b.Z * 0.55), c * CFrame.new(0, b.Y * 0.62, -b.Z * 0.2), top, if t == 2 then Enum.Material.Glass else pal.mainMat)
	if t == 3 or t == 4 then
		P(m, Vector3.new(b.X * 0.9, b.Y * 0.6, b.Z * 0.5), c * CFrame.new(0, b.Y * 0.3, -b.Z * 0.2), pal.main, pal.mainMat)
	else
		for _, sx in ipairs({ -1, 1 }) do
			P(m, Vector3.new(0.3, b.Y * 0.6, b.Z * 0.5), c * CFrame.new(sx * (b.X / 2 - 0.2), b.Y * 0.3, -b.Z * 0.2), pal.metal, pal.metMat)
		end
	end
	if t >= 2 then
		for i = -1, 1 do
			local scr = P(m, Vector3.new(1.6, 1, 0.12), c * CFrame.new(i * 1.7, b.Y * 0.62 + 0.8, -b.Z * 0.38) * CFrame.Angles(0, i * -0.35, 0),
				Color3.fromHex("3d7dff"), Enum.Material.Neon)
			scr.CanCollide = false
		end
	end
	local throne = t >= 3
	seat(m, Vector3.new(1.8, 0.4, 1.8), c * CFrame.new(0, b.Y * 0.42, b.Z * 0.25), pal.fabric, pal.fabMat)
	P(m, Vector3.new(1.8, if throne then 4 else 2.2, 0.35), c * CFrame.new(0, b.Y * 0.42 + (if throne then 2 else 1.1), b.Z * 0.25 + 0.9),
		if throne then Color3.fromHex("1f5f48") else pal.fabric, pal.fabMat)
end

K.piano = function(m, c, b, t, pal)
	local body = ({ Color3.fromHex("0f0f12"), Color3.fromHex("f4f4f2"), Color3.fromHex("eef5ff") })[t]
	local mat = if t == 3 then Enum.Material.Glass else Enum.Material.SmoothPlastic
	P(m, Vector3.new(b.X, b.Y * 0.35, b.Z), c * CFrame.new(0, b.Y * 0.62, 0), body, mat, { Reflectance = 0.2 })
	P(m, Vector3.new(b.X, 0.15, b.Z * 0.9), c * CFrame.new(-b.X * 0.25, b.Y * 1.1, 0) * CFrame.Angles(0, 0, math.rad(35)), body, mat)
	P(m, Vector3.new(b.X * 0.95, 0.2, 0.9), c * CFrame.new(0, b.Y * 0.62, b.Z / 2 + 0.3), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	for _, p in ipairs({ { -1, -1 }, { 1, -1 }, { 0, 1 } }) do
		P(m, Vector3.new(0.35, b.Y * 0.45, 0.35), c * CFrame.new(p[1] * b.X * 0.38, b.Y * 0.22, p[2] * b.Z * 0.38), if t == 3 then Color3.fromHex("f2c25a") else body,
			if t == 3 then Enum.Material.Foil else mat)
	end
	seat(m, Vector3.new(2.2, 0.4, 1), c * CFrame.new(0, 1.6, b.Z / 2 + 1.6), Color3.fromHex("1d1f23"), Enum.Material.Leather)
end

K.scope = function(m, c, b, t, pal)
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2
		P(m, Vector3.new(0.2, b.Y * 1.1, 0.2), c * CFrame.new(math.cos(a) * 0.5, b.Y * 0.5, math.sin(a) * 0.5) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), pal.metal, pal.metMat)
	end
	local tube = P(m, Vector3.new(b.Z * 1.8, 0.7 + t * 0.15, 0.7 + t * 0.15), c * CFrame.new(0, b.Y * 1.05, 0) * CFrame.Angles(0, math.rad(90), math.rad(25)),
		if t == 2 then Color3.fromHex("eef1f4") else pal.metal, if t == 2 then Enum.Material.SmoothPlastic else pal.metMat, { Shape = Enum.PartType.Cylinder })
	tube.Name = "Tube"
end

K.statue = function(m, c, b, t, pal, _, userId: number?)
	P(m, Vector3.new(3, 1.2, 3), c * CFrame.new(0, 0.6, 0), Color3.fromHex("1d1f23"), Enum.Material.Marble)
	local ok, avatar = pcall(function()
		return Players:CreateHumanoidModelFromUserId(userId or 1)
	end)
	if ok and avatar then
		for _, d in ipairs(avatar:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.Material = Enum.Material.Foil
				d.Color = Color3.fromHex("f2c25a")
				d.CanCollide = false
			elseif d:IsA("Decal") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Clothing") or d:IsA("ShirtGraphic") then
				d:Destroy()
			end
		end
		local hum = avatar:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		local _, size = avatar:GetBoundingBox()
		avatar:PivotTo(c * CFrame.new(0, 1.2 + size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0))
		avatar.Parent = m
	else
		P(m, Vector3.new(1.5, 3, 1.5), c * CFrame.new(0, 2.7, 0), Color3.fromHex("f2c25a"), Enum.Material.Foil)
	end
end

-- Build (or rebuild) one spot. tier 0 = empty.
function Penthouse.buildSpot(shell: Shell, spotIndex: number, tier: number, ownerId: number): Model?
	local spot = Catalog.Spots[spotIndex]
	local old = shell.decor:FindFirstChild(spot.key)
	if old then
		old:Destroy()
	end
	if tier <= 0 then
		return nil
	end
	local m = Build.model(spot.key, shell.decor)
	m:SetAttribute("Tier", tier)
	local box = spot.box * M
	local base = shell.cf * CFrame.new(spot.p.X * M, spot.p.Y * M, spot.p.Z * M)
	if spot.key == "car" then
		base *= CFrame.Angles(0, math.rad(-35), 0)
	end
	if not Build.placeAsset(spot.key .. "_" .. (tier - 1), base, box, m) then
		K[spot.key](m, base, box, tier, PALETTES[math.min(tier, 4)], H, ownerId)
	end
	-- an invisible anchor for prompts and effects
	local anchor = Build.part({ Name = "Anchor", Size = Vector3.new(1, 1, 1),
		CFrame = base * CFrame.new(0, if spot.key == "chand" then 3 else math.min(box.Y, 4), 0),
		Transparency = 1, CanCollide = false, Parent = m })
	m.PrimaryPart = anchor
	if spot.use then
		local p = prompt(anchor, spot.useText or "Use", spot.items[tier].name, if spot.key == "chand" then 14 else 9)
		p.Name = "UsePrompt"
		p:SetAttribute("Spot", spot.key)
	end
	return m
end

return Penthouse
