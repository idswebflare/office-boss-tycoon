--!strict
-- Builds the interior of the office floor the local player is standing on (their own tower only)
-- and animates it from the synced state: desks, screens, workers walking to breaks, HR patrol,
-- security camera sweeps and gifts. Everything here is local to this client.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Layout = require(Shared.Layout)
local Format = require(Shared.Format)
local Build = require(Shared.Build)

local Store = require(script.Parent.Parent.Store)
local Worker = require(script.Parent.Worker)
local Machines = require(script.Parent.Machines)

local Office = {}

local M = Layout.M
local W = Layout.HALF_W * 2 * M
local D = Layout.HALF_D * 2 * M
local CEIL = Layout.FLOOR_H - 1

type DeskView = {
	model: Model,
	owned: boolean?,
	anchor: Part,
	prompt: ProximityPrompt,
	missing: BillboardGui,
	give: { ProximityPrompt }, -- [NEW] "Give 🍫" / "Give ☕" right on the worker while you carry one
	screen: Frame?,
	screenText: TextLabel?,
	screenKey: string,
	rig: Worker.Rig?,
	key: string,
	vs: string, -- seat | out | idle | back
	path: { Vector3 },
	pos: Vector3, -- metres, current worker position
	yaw: number,
	spot: number,
	face: number,
	ph: number,
	stunT: number,
	eatT: number,
	sipT: number,
	lastBt: number,
	lastCt: number,
}

export type View = {
	fi: number,
	lcf: CFrame,
	folder: Folder,
	desks: { DeskView },
	spots: { number },
	hr: Worker.Rig?,
	hrZone: Part,
	scoldT: number,
	cams: { { zone: Part, head: Part } },
	gift: Part?,
	giftPrompt: ProximityPrompt?,
	bats: { Part },
	machines: { { ghost: Model, real: Model, prompt: ProximityPrompt, owned: boolean? } },
	bins: { ProximityPrompt },
	onDesk: (number) -> (),
	host: number, -- whose tower this is
	viewOnly: boolean, -- visiting someone else's office: look, don't touch
	getS: () -> any,
	getX: () -> any,
}

export type Opts = { host: number, viewOnly: boolean?, getS: (() -> any)?, getX: (() -> any)? }

local DCOL = {
	wood = Color3.fromHex("9a6a45"),
	metal = Color3.fromHex("c3cad2"),
	dark = Color3.fromHex("1d2025"),
	seat = Color3.fromHex("25292f"),
	plant = Color3.fromHex("4a9f52"),
	pot = Color3.fromHex("b4532a"),
}

local function L(v: View, x: number, y: number, z: number): CFrame
	return v.lcf * CFrame.new(x * M, y, z * M)
end

-- Only touch an Instance property when the value really changes. The office updates every frame, and
-- writing the same text/flag to dozens of prompts and labels 60 times a second is wasted work on phones.
local written: { [Instance]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
local function set(o: Instance, k: string, val: any)
	local c = written[o]
	if not c then
		c = {}
		written[o] = c
	end
	if c[k] ~= val then
		c[k] = val;
		(o :: any)[k] = val
	end
end

local function prompt(parent: Instance, action: string, object: string?, dist: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object or ""
	p.MaxActivationDistance = dist or 8
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Default
	p.Parent = parent
	return p
end

-- ===== desk =====
local function buildDesk(v: View, j: number, owned: boolean)
	local dv = v.desks[j]
	for _, c in ipairs(dv.model:GetChildren()) do
		c:Destroy()
	end
	dv.screen = nil
	dv.screenText = nil
	dv.screenKey = ""
	local p = Layout.deskPos(j)
	local dc = L(v, p.X, 0, p.Z)
	local m = dv.model
	local theme = Config.Themes[v.fi]
	if not owned then
		local ghost = Build.part({ Name = "Ghost", Size = Vector3.new(4.8, 2.9, 2.4), CFrame = dc * CFrame.new(0, 1.45, 0),
			Color = Color3.fromHex(theme.a), Material = Enum.Material.ForceField, Transparency = 0.2, CanCollide = false, Parent = m })
		ghost.CastShadow = false
		return
	end
	if not Build.placeAsset("Desk", dc, Vector3.new(4.8, 5, 4.6), m) then
		Build.part({ Name = "Top", Size = Vector3.new(4.8, 0.3, 2.4), CFrame = dc * CFrame.new(0, 2.75, 0), Color = DCOL.wood, Material = Enum.Material.Wood, Parent = m })
		for _, sx in ipairs({ -1, 1 }) do
			Build.part({ Name = "Side", Size = Vector3.new(0.25, 2.6, 2.2), CFrame = dc * CFrame.new(sx * 2.25, 1.3, 0), Color = DCOL.metal, Material = Enum.Material.Metal, Parent = m })
		end
		Build.part({ Name = "Partition", Size = Vector3.new(4.6, 4.2, 0.2), CFrame = dc * CFrame.new(0, 2.1, -1.35), Color = Color3.fromHex(theme.p), Material = Enum.Material.Fabric, Parent = m })
		Build.part({ Name = "Keyboard", Size = Vector3.new(1.8, 0.1, 0.6), CFrame = dc * CFrame.new(0, 2.95, 0.4), Color = Color3.fromHex("3b4049"), CanCollide = false, Parent = m })
		-- chair
		local sp = Layout.seatPos(j) - p
		local cc = dc * CFrame.new(0, 0, sp.Z * M + 0.2)
		Build.part({ Name = "ChairSeat", Size = Vector3.new(1.9, 0.35, 1.9), CFrame = cc * CFrame.new(0, 1.55, 0), Color = DCOL.seat, Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
		Build.part({ Name = "ChairBack", Size = Vector3.new(1.9, 2.2, 0.3), CFrame = cc * CFrame.new(0, 2.75, 0.95), Color = DCOL.seat, Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
		Build.part({ Name = "ChairPole", Size = Vector3.new(0.3, 1.4, 0.3), CFrame = cc * CFrame.new(0, 0.7, 0), Color = DCOL.metal, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
	end
	-- monitor (always ours: it carries the live screen)
	Build.part({ Name = "Stand", Size = Vector3.new(0.3, 0.9, 0.3), CFrame = dc * CFrame.new(0, 3.3, -0.75), Color = DCOL.dark, Parent = m })
	local mon = Build.part({ Name = "Monitor", Size = Vector3.new(2.6, 1.6, 0.2), CFrame = dc * CFrame.new(0, 4.0, -0.7) * CFrame.Angles(0, math.pi, 0),
		Color = DCOL.dark, Parent = m })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front -- the monitor is turned to face the chair (+z)
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 50
	g.LightInfluence = 0
	g.Brightness = 1.5
	g.Parent = mon
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -8, 1, -8)
	f.Position = UDim2.fromOffset(4, 4)
	f.BorderSizePixel = 0
	f.Parent = g
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Code
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Parent = f
	dv.screen = f
	dv.screenText = t
end

local SCREENS: { [string]: { Color3 | string } } = {
	off = { Color3.fromHex("05070a"), "" },
	bsod = { Color3.fromHex("1f4fbf"), ":(  PC crashed\nhit it 3x" },
	strike = { Color3.fromHex("7a1020"), "ON STRIKE" },
	lock = { Color3.fromHex("2a2f38"), "🔒" },
	vid = { Color3.fromHex("c4302b"), "▶ CatTube" },
	tick = { Color3.fromHex("0f3d2e"), "TICKET #" },
	code = { Color3.fromHex("0b1220"), "</> deploying..." },
	brb = { Color3.fromHex("3b2a05"), "brb 🏃" },
}

local function setScreen(dv: DeskView, key: string, j: number)
	if dv.screenKey == key or not dv.screen then
		return
	end
	dv.screenKey = key
	local s = SCREENS[key]
	dv.screen.BackgroundColor3 = s[1] :: Color3
	local txt = s[2] :: string
	if key == "tick" then
		txt = "TICKET #" .. (4100 + j * 37)
	end
	(dv.screenText :: TextLabel).Text = txt
end

-- ===== room =====
local function buildRoom(v: View)
	local theme = Config.Themes[v.fi]
	local f = v.folder
	Build.part({ Name = "Carpet", Size = Vector3.new(W - 2, 0.2, D - 2), CFrame = L(v, 0, 0.1, 0), Color = Color3.fromHex(theme.c):Lerp(Color3.new(1, 1, 1), 0.12),
		Material = Enum.Material.Fabric, Parent = f })
	-- inner wall skins + accent stripe
	Build.part({ Name = "WestSkin", Size = Vector3.new(0.3, CEIL, D - 2), CFrame = L(v, -Layout.HALF_W + 0.25, CEIL / 2, 0), Color = Color3.fromHex(theme.w),
		Material = Enum.Material.Plaster, Parent = f })
	for _, z in ipairs({ -1, 1 }) do
		Build.part({ Name = "Stripe", Size = Vector3.new(W - 2, 0.6, 0.2), CFrame = L(v, 0, 2.4, z * (Layout.HALF_D - 0.4)), Color = Color3.fromHex(theme.a),
			Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = f })
	end
	-- drop ceiling with recessed light panels (bright, slightly warm office light)
	local ceilY = CEIL - 2.5
	Build.part({ Name = "Ceiling", Size = Vector3.new(W - 2, 0.3, D - 2), CFrame = L(v, 0, ceilY + 0.15, 0), Color = Color3.fromHex("efece6"),
		Material = Enum.Material.Plaster, Parent = f })
	for _, x in ipairs({ -8, 0, 8 }) do
		for _, z in ipairs({ -6, -0.5, 5 }) do
			local panel = Build.part({ Name = "LightPanel", Size = Vector3.new(7, 0.12, 2.6), CFrame = L(v, x, ceilY - 0.02, z), Color = Color3.fromHex("fff8ec"),
				Material = Enum.Material.Neon, CanCollide = false, Parent = f })
			panel.CastShadow = false
			local sl = Instance.new("SurfaceLight")
			sl.Face = Enum.NormalId.Bottom
			sl.Range = 16
			sl.Brightness = 1.6
			sl.Angle = 120
			sl.Color = Color3.fromHex("fff1dc")
			sl.Shadows = false
			sl.Parent = panel
		end
	end
	-- a soft fill so corners never go black at night
	local fill = Build.part({ Name = "Fill", Size = Vector3.new(1, 1, 1), CFrame = L(v, 0, ceilY - 2, 0), Transparency = 1, CanCollide = false, Parent = f })
	local pl = Instance.new("PointLight")
	pl.Range = 60
	pl.Brightness = 0.6
	pl.Color = Color3.fromHex("fff4e6")
	pl.Shadows = false
	pl.Parent = fill
	-- floor sign
	local sign = Build.part({ Name = "FloorSign", Size = Vector3.new(30, 3.4, 0.3), CFrame = L(v, 0, 8.6, -Layout.HALF_D + 0.5), Color = Color3.fromHex("14171c"),
		Parent = f })
	Build.label(sign, Enum.NormalId.Back, string.format("FLOOR %d  ·  %s", v.fi, string.upper(Config.Floors[v.fi].name)), Color3.fromHex(theme.a))

	-- elevator doors (west wall)
	local doors = Build.part({ Name = "Elevator", Size = Vector3.new(0.4, 8, 6), CFrame = L(v, -Layout.HALF_W + 0.5, 4, 0), Color = Color3.fromHex("d0d5db"),
		Material = Enum.Material.Metal, Reflectance = 0.2, Parent = f })
	local ep = prompt(doors, "Elevator", "⬆️", 10)
	ep.Triggered:Connect(function()
		v.onDesk(-1)
	end)

	-- bat rack (east wall)
	local rack = Build.part({ Name = "BatRack", Size = Vector3.new(0.4, 6, 9), CFrame = L(v, Layout.HALF_W - 0.5, 4.5, 0), Color = Color3.fromHex("2a2d33"),
		Material = Enum.Material.Wood, Parent = f })
	local rp = prompt(rack, "Bat rack", "🏏", 10)
	rp.Enabled = not v.viewOnly
	rp.Triggered:Connect(function()
		v.onDesk(-2)
	end)
	for i = 1, #Config.Bats do
		local b = Build.part({ Name = "Bat" .. i, Size = Vector3.new(0.45, 3.6, 0.45), CFrame = L(v, Layout.HALF_W - 0.9, 4.5, 0) * CFrame.new(0, 0, (i - 3.5) * 1.3),
			Color = DCOL.dark, CanCollide = false, Parent = f })
		v.bats[i] = b
	end

	-- payroll terminal (south wall)
	local kiosk = Build.part({ Name = "Payroll", Size = Vector3.new(3, 5, 1.2), CFrame = L(v, Layout.PAY.X, 2.5, Layout.PAY.Z - 0.2), Color = DCOL.dark, Parent = f })
	Build.label(kiosk, Enum.NormalId.Front, "🧾 PAYROLL", Color3.fromHex("22c55e"))
	local pp = prompt(kiosk, "Payroll", "🧾", 10)
	pp.Enabled = not v.viewOnly
	pp.Triggered:Connect(function()
		v.onDesk(-3)
	end)

	-- coffee bar along the east wall (far right corner): cabinets, marble top, tiled splashback.
	-- Decoration is built inside pcall so a mistake here can never stop the desks and workers from appearing.
	local okBar, errBar = pcall(function()
		local cx, cz, len = Layout.COFFEE.X, Layout.COFFEE.Z, 9.6
		Build.part({ Name = "CounterBase", Size = Vector3.new(2.6, 2.9, len), CFrame = L(v, cx, 1.45, cz), Color = Color3.fromHex("f1ece3"), Material = Enum.Material.Wood, Parent = f })
		for k = -1, 1 do
			Build.part({ Name = "DoorLine", Size = Vector3.new(0.05, 2.3, 0.06), CFrame = L(v, cx - 0.44, 1.45, cz + k * len / 4 / M), Color = Color3.fromHex("cfc6b8"),
				CanCollide = false, Parent = f })
		end
		for k = 0, 3 do
			Build.part({ Name = "Handle", Size = Vector3.new(0.08, 0.6, 0.1), CFrame = L(v, cx - 0.45, 2.3, cz + (-len / 2 + len / 8 + k * len / 4) / M + 0.12),
				Color = Color3.fromHex("8f969d"), Material = Enum.Material.Metal, CanCollide = false, Parent = f })
		end
		Build.part({ Name = "CounterTop", Size = Vector3.new(2.9, 0.2, len + 0.3), CFrame = L(v, cx - 0.04, 3.0, cz), Color = Color3.fromHex("ebe8e2"), Material = Enum.Material.Marble, Parent = f })
		Build.part({ Name = "Splashback", Size = Vector3.new(0.1, 2.6, len + 0.3), CFrame = L(v, Layout.HALF_W - 0.27, 4.4, cz), Color = Color3.fromHex("dce6ea"), Material = Enum.Material.CeramicTiles,
			CanCollide = false, Parent = f })
		-- cups, sugar and a napkin box at the far end
		for k = 0, 2 do
			Build.part({ Name = "CupStack", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 0.45, 0.45),
				CFrame = L(v, cx - 0.05, 3.1 + 0.45, cz - 1.25 + k * 0.17) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(1, 1, 1), CanCollide = false, Parent = f })
		end
		Build.part({ Name = "SugarJar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.7, 0.55, 0.55), CFrame = L(v, cx + 0.1, 3.45, cz - 0.62) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromHex("e8f4ff"), Material = Enum.Material.Glass, Transparency = 0.3, CanCollide = false, Parent = f })
		Build.part({ Name = "Napkins", Size = Vector3.new(0.6, 0.5, 0.9), CFrame = L(v, cx + 0.05, 3.35, cz - 0.95), Color = Color3.fromHex("c98b5a"), CanCollide = false, Parent = f })
	end)
	if not okBar then
		warn("[office] coffee bar:", errBar)
	end
	for _, c in ipairs({ { -11, -8.6 }, { 11, -8.6 }, { -11, 8.6 }, { 6.2, 8.6 } }) do
		Build.part({ Name = "Pot", Size = Vector3.new(1.6, 1.6, 1.6), CFrame = L(v, c[1], 0.8, c[2]), Color = DCOL.pot, Material = Enum.Material.Slate, Parent = f })
		Build.part({ Name = "Plant", Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), CFrame = L(v, c[1], 2.6, c[2]), Color = DCOL.plant,
			Material = Enum.Material.Grass, CanCollide = false, Parent = f })
	end

	-- [NEW] buyable machines. Unbought = a glowing "for sale" outline in the same spot.
	for i = 1, #Config.Treats do
		local mp, face = Layout.MACHINES[i], Layout.MACHINE_FACE[i]
		local tr = Config.Treats[i]
		local y = if i == 2 then Layout.COUNTER_TOP else 0
		local pos = Layout.toWorld(v.lcf, mp.X, y, mp.Z)
		local base = CFrame.lookAt(pos, pos + v.lcf:VectorToWorldSpace(face))
		local real = if i == 1 then Machines.vending(f, base) else Machines.coffee(f, base)
		local size = if i == 1 then Machines.VENDING_SIZE else Machines.COFFEE_SIZE
		local cxo = if i == 1 then 0 else Machines.COFFEE_CENTER_X
		local ghost = Build.model("MachineSpot" .. i, f)
		local gp = Build.part({ Name = "Outline", Size = size, CFrame = base * CFrame.new(cxo, size.Y / 2, 0), Color = Color3.fromHex("38bdf8"),
			Material = Enum.Material.ForceField, Transparency = 0.2, CanCollide = false, Parent = ghost })
		gp.CastShadow = false
		local sb = Instance.new("SelectionBox")
		sb.Adornee = gp
		sb.LineThickness = 0.06
		sb.Color3 = Color3.fromHex("38bdf8")
		sb.SurfaceTransparency = 1
		sb.Parent = gp
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromScale(6, 1.6)
		bb.StudsOffset = Vector3.new(0, size.Y / 2 + 1, 0)
		bb.MaxDistance = 60
		bb.Parent = gp
		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 1
		tl.TextScaled = true
		tl.Font = Enum.Font.GothamBold
		tl.TextColor3 = Color3.new(1, 1, 1)
		tl.TextStrokeTransparency = 0.3
		tl.Text = tr.emoji .. " " .. tr.machine .. " · Buy"
		tl.Parent = bb
		local anchor = Build.part({ Name = "MachinePrompt" .. i, Size = Vector3.new(1, 1, 1), CFrame = base * CFrame.new(cxo, 4 - y, -size.Z / 2 - 1.5),
			Transparency = 1, CanCollide = false, Parent = f })
		local pr = prompt(anchor, "", "", 9)
		pr.Triggered:Connect(function()
			v.onDesk(-4 - i)
		end)
		real.Parent = nil
		v.machines[i] = { ghost = ghost, real = real, prompt = pr, owned = nil }
	end

	-- [NEW] pedal bins beside the machines: throw away everything on your tray
	for i, bp in ipairs(Layout.BINS) do
		local okBin, errBin = pcall(function()
			local base = L(v, bp.X, 0, bp.Z)
			local up = CFrame.Angles(0, 0, math.rad(90))
			Build.part({ Name = "BinBody", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.6, 1.5, 1.5), CFrame = base * CFrame.new(0, 1.3, 0) * up,
				Color = Color3.fromHex("8f969d"), Material = Enum.Material.Metal, Reflectance = 0.15, Parent = f })
			Build.part({ Name = "BinLid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 1.6, 1.6), CFrame = base * CFrame.new(0, 2.68, 0) * up,
				Color = Color3.fromHex("2b2f36"), Material = Enum.Material.Metal, CanCollide = false, Parent = f })
			Build.part({ Name = "BinPedal", Size = Vector3.new(0.5, 0.12, 0.35), CFrame = base * CFrame.new(if bp.X < 0 then 0.85 else -0.85, 0.12, 0),
				Color = Color3.fromHex("2b2f36"), CanCollide = false, Parent = f })
			local tag = Build.part({ Name = "BinTag", Size = Vector3.new(0.05, 0.5, 0.5), CFrame = base * CFrame.new(if bp.X < 0 then 0.76 else -0.76, 1.6, 0),
				Color = Color3.fromHex("2b2f36"), CanCollide = false, Parent = f })
			Build.label(tag, if bp.X < 0 then Enum.NormalId.Right else Enum.NormalId.Left, "🗑", Color3.new(1, 1, 1))
			local anchor = Build.part({ Name = "BinPrompt" .. i, Size = Vector3.new(1, 1, 1), CFrame = base * CFrame.new(0, 3, 0), Transparency = 1, CanCollide = false, Parent = f })
			local pr = prompt(anchor, "Throw away", "", 7)
			pr.Enabled = false
			pr.Triggered:Connect(function()
				task.spawn(Store.action, "EmptyTray", i)
			end)
			v.bins[i] = pr
		end)
		if not okBin then
			warn("[office] bin:", errBin)
		end
	end

	-- security cameras
	for i = 1, Config.CamCount[v.fi] do
		local c = Layout.Cams[i]
		local head = Build.part({ Name = "Cam", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = L(v, c.m.X, c.m.Y * M, c.m.Z),
			Color = Color3.fromHex("1d2025"), CanCollide = false, Parent = f })
		local zone = Build.part({ Name = "CamZone", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, Config.CAM_RADIUS * 2 * M, Config.CAM_RADIUS * 2 * M),
			CFrame = L(v, 0, 0.25, 0), Color = Color3.fromHex("ff3344"), Material = Enum.Material.Neon, Transparency = 0.82, CanCollide = false, Parent = f })
		zone.CastShadow = false
		table.insert(v.cams, { zone = zone, head = head })
	end

	-- HR sight zone (shown only while HR is hired)
	v.hrZone = Build.part({ Name = "HRZone", Size = Vector3.new(Layout.HR_SIGHT * M * 1.4, 0.06, Layout.HR_SIGHT * M), CFrame = L(v, 0, -50, 0),
		Color = Color3.fromHex("ff3344"), Material = Enum.Material.Neon, Transparency = 0.85, CanCollide = false, Parent = f })
	v.hrZone.CastShadow = false
end

function Office.build(plotCF: CFrame, fi: number, onDesk: (number) -> (), opts: Opts): View
	local folder = Instance.new("Folder")
	folder.Name = "LocalOffice"
	folder.Parent = workspace
	local v: View = {
		fi = fi,
		lcf = Layout.levelCFrame(plotCF, fi),
		folder = folder,
		desks = {},
		spots = table.create(#Layout.BREAK_SPOTS, 0),
		hr = nil,
		hrZone = nil :: any,
		scoldT = 0,
		cams = {},
		gift = nil,
		giftPrompt = nil,
		bats = {},
		machines = {},
		bins = {},
		onDesk = onDesk,
		host = opts.host,
		viewOnly = opts.viewOnly == true,
		getS = opts.getS or function()
			return Store.S
		end,
		getX = opts.getX or function()
			return Store.x
		end,
	}
	buildRoom(v)
	for j = 1, Config.DESKS do
		local p = Layout.deskPos(j)
		local m = Build.model("Desk" .. j, folder)
		local anchor = Build.part({ Name = "Anchor", Size = Vector3.new(1, 1, 1), CFrame = L(v, p.X, 4, p.Z + 0.6), Transparency = 1, CanCollide = false, Parent = folder })
		local pr = prompt(anchor, "", "", 7)
		pr.Triggered:Connect(function()
			v.onDesk(j)
		end)
		local miss = Instance.new("BillboardGui")
		miss.Size = UDim2.fromScale(5, 1.3)
		miss.StudsOffset = Vector3.new(0, 2.5, 0)
		miss.MaxDistance = 70
		miss.Enabled = false
		miss.Parent = anchor
		local ml = Instance.new("TextLabel")
		ml.Size = UDim2.fromScale(1, 1)
		ml.BackgroundTransparency = 1
		ml.TextScaled = true
		ml.Font = Enum.Font.GothamBold
		ml.TextColor3 = Color3.fromHex("ffd84d")
		ml.TextStrokeTransparency = 0.3
		ml.Text = "❓ Missing!"
		ml.Parent = miss
		local give = {}
		for i, tr in ipairs(Config.Treats) do
			local gp = prompt(anchor, "Give " .. tr.emoji, tr.name, 9)
			gp.KeyboardKeyCode = if i == 1 then Enum.KeyCode.F else Enum.KeyCode.G
			gp.GamepadKeyCode = if i == 1 then Enum.KeyCode.ButtonX else Enum.KeyCode.ButtonY
			gp.HoldDuration = 0
			gp.Enabled = false
			gp.Triggered:Connect(function()
				task.spawn(Store.action, "GiveTreat", fi, j, i)
			end)
			give[i] = gp
		end
		local sp = Layout.seatPos(j)
		v.desks[j] = {
			model = m,
			owned = nil,
			anchor = anchor,
			prompt = pr,
			missing = miss,
			give = give,
			screen = nil,
			screenText = nil,
			screenKey = "",
			rig = nil,
			key = "",
			vs = "seat",
			path = {},
			pos = sp,
			yaw = 0,
			spot = 0,
			face = 0,
			ph = 0,
			stunT = 0,
			eatT = 0,
			sipT = 0,
			lastBt = 1e9,
			lastCt = 1e9,
		}
	end
	return v
end

function Office.destroy(v: View?)
	if v then
		v.folder:Destroy()
	end
end

-- world position of a worker's head (for floating text) or the desk if empty
function Office.headPos(v: View, j: number): Vector3
	local dv = v.desks[j]
	if dv and dv.rig then
		return dv.rig.head.Position + Vector3.new(0, 1.5, 0)
	end
	local p = Layout.seatPos(j)
	return Layout.toWorld(v.lcf, p.X, 5, p.Z)
end

function Office.stun(v: View, j: number)
	local dv = v.desks[j]
	if dv then
		dv.stunT = 0.8
	end
end

function Office.scold(v: View)
	v.scoldT = 3
end

local function claimSpot(v: View, j: number): number
	local free = {}
	for i, owner in ipairs(v.spots) do
		if owner == 0 then
			table.insert(free, i)
		end
	end
	local i = if #free > 0 then free[math.random(1, #free)] else math.random(1, #v.spots)
	v.spots[i] = j
	return i
end

local function releaseSpot(v: View, dv: DeskView, j: number)
	if dv.spot > 0 and v.spots[dv.spot] == j then
		v.spots[dv.spot] = 0
	end
	dv.spot = 0
end

local function walk(dv: DeskView, dt: number): boolean
	local target = dv.path[1]
	if not target then
		return true
	end
	local off = target - dv.pos
	local d = off.Magnitude
	if d < 0.06 then
		table.remove(dv.path, 1)
		return #dv.path == 0
	end
	local step = math.min(d, 1.35 * dt)
	dv.pos += off.Unit * step
	local ty = math.atan2(-off.X, -off.Z)
	local da = math.atan2(math.sin(ty - dv.yaw), math.cos(ty - dv.yaw))
	dv.yaw += da * math.min(1, dt * 9)
	dv.ph += dt * 9
	return false
end

local function labelFor(d: Economy.Desk, vs: string): string
	local tag = ""
	if d.up >= Config.STRIKE then
		tag = "📢 Strike"
	elseif d.br then
		tag = "💥 Crashed"
	elseif vs ~= "seat" then
		tag = if d.ab then "🍔 Lunch" else "💬 Break"
	elseif d.cm > 0 then
		tag = "😡"
	elseif d.slk > 0 then
		tag = if d.slt then "💤" else "📱"
	elseif d.up >= Config.STRIKE - 2 then
		tag = "💸 Unpaid"
	end
	-- treats you gave them (☕ only ever appears for a coffee you actually brought)
	if vs == "seat" and d.up < Config.STRIKE and not d.br then
		local treats = (if d.bt > 0 then "🍫" else "") .. (if (d.ct or 0) > 0 then "☕" else "")
		if treats ~= "" then
			tag = if tag ~= "" then tag .. " " .. treats else treats
		end
	end
	if d.nm ~= "" then
		return if tag ~= "" then d.nm .. " · " .. tag else d.nm
	end
	return tag
end

function Office.update(v: View, dt: number, t: number)
	local S = v.getS()
	if not S then
		return
	end
	local f = S.fl[v.fi]
	local held = if v.viewOnly then 0 else Store.S.tray.n[1] + Store.S.tray.n[2]
	local carrying = held > 0
	for _, bp in ipairs(v.bins) do
		set(bp, "Enabled", carrying)
		if carrying then
			set(bp, "ObjectText", string.format("☕ %d · 🍫 %d", Store.S.tray.n[2], Store.S.tray.n[1]))
		end
	end
	local anyBroken = false
	for _, d in ipairs(f.d) do
		if d.br then
			anyBroken = true
		end
	end

	for j, dv in ipairs(v.desks) do
		local d = f.d[j]
		if dv.owned ~= d.o then
			dv.owned = d.o
			buildDesk(v, j, d.o)
		end
		-- prompt text
		local pr = dv.prompt
		-- carrying treats: only the "Give" buttons show at a desk
		set(pr, "Enabled", not v.viewOnly and not carrying)
		local canTake = not v.viewOnly and d.w ~= nil and d.aw <= 0 and not d.br and d.up < Config.STRIKE and (d.ms or 0) <= 0
		for i, gp in ipairs(dv.give) do
			local have = if v.viewOnly then 0 else (Store.S.tray.n[i] or 0)
			local on = canTake and have > 0
			set(gp, "Enabled", on)
			if on then
				local left = if i == 1 then d.bt else (d.ct or 0)
				set(gp, "ObjectText", if left > 0 then string.format("top up · %d on tray", have) else string.format("%d on tray", have))
			end
		end
		if not d.o then
			set(pr, "ActionText", "Build desk")
			set(pr, "ObjectText", Format.num(Economy.deskCost(S, v.fi)) .. " 💰")
		elseif not d.w then
			set(pr, "ActionText", "Hire")
			set(pr, "ObjectText", "Empty desk")
		else
			set(pr, "ActionText", "Manage")
			set(pr, "ObjectText", if d.nm ~= "" then d.nm else Config.Roles[d.w].name)
		end

		-- worker rig lifecycle
		local key = if d.w then d.w .. ":" .. d.hk else ""
		if dv.key ~= key then
			Worker.destroy(dv.rig)
			dv.rig = nil
			dv.key = key
			releaseSpot(v, dv, j)
			dv.path = {}
			if d.w then
				dv.rig = Worker.build(Worker.lookFor(d.w, d.hk), dv.model)
				if d.aw > 0 then
					dv.spot = claimSpot(v, j)
					dv.pos = Layout.BREAK_SPOTS[dv.spot]
					dv.vs = "idle"
				else
					dv.pos = Layout.seatPos(j)
					dv.vs = "seat"
				end
				dv.yaw = 0
			end
		end

		-- screen
		local scr = "off"
		if d.o and d.br then
			scr = "bsod"
		elseif d.w then
			if (d.ms or 0) > 0 then
				scr = "brb"
			elseif d.up >= Config.STRIKE then
				scr = "strike"
			elseif dv.vs ~= "seat" then
				scr = "lock"
			elseif d.slk > 0 and not d.slt then
				scr = "vid"
			elseif d.slk > 0 then
				scr = "lock"
			elseif d.w == "it" and not anyBroken then
				scr = "vid"
			else
				scr = if j % 2 == 1 then "tick" else "code"
			end
		end
		setScreen(dv, scr, j)

		local rig = dv.rig
		-- [NEW] runaway intern: their chair is empty and the desk says so
		local missing = d.w ~= nil and (d.ms or 0) > 0
		if dv.missing.Enabled ~= missing then
			dv.missing.Enabled = missing
		end
		if rig then
			local want = if missing then nil else dv.model
			if rig.model.Parent ~= want then
				rig.model.Parent = want
			end
		end
		if not rig or missing then
			continue
		end
		local away = d.aw > 0
		if dv.vs == "seat" and away then
			dv.vs = "out"
			dv.spot = claimSpot(v, j)
			local sp, stand = Layout.BREAK_SPOTS[dv.spot], Layout.standPos(j)
			dv.path = { stand, Vector3.new(10.2, 0, stand.Z), Vector3.new(10.2, 0, sp.Z), sp }
			dv.face = math.atan2(-(Layout.COFFEE.X - sp.X), -(Layout.COFFEE.Z - sp.Z))
		end
		if (dv.vs == "out" or dv.vs == "idle") and not away then
			dv.vs = "back"
			releaseSpot(v, dv, j)
			local stand = Layout.standPos(j)
			dv.path = { Vector3.new(10.2, 0, dv.pos.Z), Vector3.new(10.2, 0, stand.Z), stand, Layout.seatPos(j) }
		end
		local kind = "type"
		if dv.vs == "out" or dv.vs == "back" then
			kind = "walk"
			if walk(dv, dt) then
				if dv.vs == "out" then
					dv.vs = "idle"
				else
					dv.vs = "seat"
					dv.pos = Layout.seatPos(j)
				end
			end
		end
		if dv.vs == "idle" then
			kind = if d.ab then "burger" else "chat"
			local da = math.atan2(math.sin(dv.face - dv.yaw), math.cos(dv.face - dv.yaw))
			dv.yaw += da * math.min(1, dt * 3)
		end
		dv.stunT = math.max(0, dv.stunT - dt)
		if dv.vs == "seat" then
			local da = math.atan2(math.sin(-dv.yaw), math.cos(-dv.yaw))
			dv.yaw += da * math.min(1, dt * 8)
			if d.up >= Config.STRIKE then
				kind = "strike"
			elseif dv.stunT > 0 then
				kind = "stun"
			elseif d.br then
				kind = "crash"
			elseif d.cm > 0 then
				kind = "angry"
			elseif d.slk > 0 then
				kind = if d.slt then "sleep" else "phone"
			elseif dv.eatT > 0 then
				kind = "eat"
			elseif (d.ct or 0) > 0 and (dv.sipT > 0 or (t + j * 3.1) % 14 < 2.6) then
				kind = "sip" -- the coffee you brought, sipped now and then
			end
		end
		-- a treat just arrived (its timer jumped up): eat / sip it straight away
		if d.bt > dv.lastBt + 5 then
			dv.eatT = 5
		end
		if (d.ct or 0) > dv.lastCt + 5 then
			dv.sipT = 4
		end
		dv.lastBt, dv.lastCt = d.bt, d.ct or 0
		dv.eatT = math.max(0, dv.eatT - dt)
		dv.sipT = math.max(0, dv.sipT - dt)
		local root = v.lcf * CFrame.new(dv.pos.X * M, 0.2, dv.pos.Z * M) * CFrame.Angles(0, dv.yaw, 0)
		Worker.update(rig, root, kind, t + j * 1.37, dt, dv.ph, dv.stunT > 0)
		set(rig.labelText, "Text", labelFor(d, dv.vs))
	end

	-- machines: bought or still a "for sale" outline
	for i, mv in ipairs(v.machines) do
		local owned = bit32.btest(f.mc or 0, if i == 1 then 1 else 2)
		set(mv.prompt, "Enabled", not v.viewOnly)
		if mv.owned ~= owned then
			mv.owned = owned
			mv.real.Parent = if owned then v.folder else nil
			mv.ghost.Parent = if owned then nil else v.folder
		end
		local tr = Config.Treats[i]
		if owned then
			set(mv.prompt, "ActionText", "Get " .. tr.emoji)
			set(mv.prompt, "ObjectText", string.format("%s · %d 💰 each", tr.machine, tr.price))
		else
			set(mv.prompt, "ActionText", "Buy " .. tr.machine)
			set(mv.prompt, "ObjectText", Format.num(Economy.machineCost(v.fi, i)) .. " 💰")
		end
	end

	-- bats on the rack
	for i, b in ipairs(v.bats) do
		local owned = i <= S.bat
		b.Color = if owned then Config.Bats[i].color else DCOL.dark
		b.Material = if owned and Config.Bats[i].glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		b.Transparency = if i == S.eq then 0.75 else 0
	end

	-- cameras
	local now = workspace:GetServerTimeNow()
	for i, c in ipairs(v.cams) do
		local spot = Layout.camSpot(i, now)
		c.zone.CFrame = L(v, spot.X, 0.25, spot.Z) * CFrame.Angles(0, 0, math.rad(90))
		local m = Layout.Cams[i].m
		c.head.CFrame = CFrame.lookAt(Layout.toWorld(v.lcf, m.X, m.Y * M, m.Z), Layout.toWorld(v.lcf, spot.X, 0, spot.Z))
	end

	-- HR patrol
	if S.hr then
		if not v.hr then
			v.hr = Worker.build(Worker.hrLook(), v.folder)
		end
		local pos, dir, moving = Layout.hrAt(now + ((v.getX() or {}).hrPhase or 0))
		local yaw = math.atan2(-dir.X, -dir.Z)
		local kind = if moving then "walkclip" else "clip"
		v.scoldT = math.max(0, v.scoldT - dt)
		if v.scoldT > 0 then
			kind = "scold"
			local me = Players.LocalPlayer.Character
			local r = me and me:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				local lp = v.lcf:PointToObjectSpace(r.Position) / M
				yaw = math.atan2(-(lp.X - pos.X), -(lp.Z - pos.Z))
			end
		end
		local root = L(v, pos.X, 0.2, pos.Z) * CFrame.Angles(0, yaw, 0)
		Worker.update(v.hr, root, kind, t, dt, now * 9.5, false)
		set(v.hr.labelText, "Text", "👮 HR")
		v.hrZone.CFrame = root * CFrame.new(0, 0.1, -Layout.HR_SIGHT * M / 2)
	else
		if v.hr then
			Worker.destroy(v.hr)
			v.hr = nil
		end
		v.hrZone.CFrame = L(v, 0, -50, 0)
	end

	-- gift
	local g = if v.viewOnly then nil else Store.x and Store.x.gift
	if g and g.fi == v.fi then
		if not v.gift then
			local box = Build.part({ Name = "Gift", Size = Vector3.new(2.2, 2.2, 2.2), CFrame = L(v, g.x, 1.4, g.z), Color = Color3.fromHex("e84a5f"),
				Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = v.folder })
			Build.part({ Name = "Ribbon", Size = Vector3.new(2.3, 2.3, 0.5), CFrame = box.CFrame, Color = Color3.fromHex("ffd84d"), CanCollide = false, Parent = box })
			local light = Instance.new("PointLight")
			light.Color = Color3.fromHex("ffd84d")
			light.Range = 10
			light.Parent = box
			local gp = prompt(box, "Open gift", "🎁", 10)
			gp.Triggered:Connect(function()
				v.onDesk(-4)
			end)
			v.gift = box
			v.giftPrompt = gp
		end
		local box = v.gift :: Part
		local cf = L(v, g.x, 1.6 + math.sin(t * 3) * 0.3, g.z) * CFrame.Angles(0, t * 1.5, 0)
		box.CFrame = cf
		local ribbon = box:FindFirstChild("Ribbon") :: Part?
		if ribbon then
			ribbon.CFrame = cf
		end
	elseif v.gift then
		v.gift:Destroy()
		v.gift = nil
		v.giftPrompt = nil
	end
end

return Office
