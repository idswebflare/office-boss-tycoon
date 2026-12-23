--!strict
-- Chibi office workers built from Parts (no Humanoid: cheap enough for 12 per floor on phones).
-- Poses mirror the original game: type, phone, sleep, stun, angry, crash, strike, walk, cup, sip,
-- plus HR's clip/scold. Joint angles ease towards each pose every frame.
-- If ReplicatedStorage.Assets has a Model called "Worker" with the same part names it can be swapped
-- in later; for now everything is procedural.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Build = require(Shared.Build)

local Worker = {}

local SKINS = { "f3d2b6", "e2ae8c", "c48a5f", "8f5b3c", "5f3a25" }
local HAIRS = { "1d140e", "3b2416", "6b4426", "b48a4a", "0d0d10", "8a2b1b", "8c8c8c" }
local PANTS = { "23262e", "2d3340", "3b3a36", "1f2a3a", "4a4038" }
local STYLES = { "short", "long", "bun", "buzz", "afro" }

-- body dimensions (studs)
local TW, TH, TD = 2.0, 2.0, 1.15
local HS = Vector3.new(1.9, 1.8, 1.8)
local AS = Vector3.new(0.7, 1.75, 0.7)
local LS = Vector3.new(0.8, 1.75, 0.8)
local STAND_HIPS = 1.75
local SEAT_HIPS = 1.85

export type Look = { skin: Color3, hair: Color3, pants: Color3, shirt: Color3, style: string, acc: string? }

export type Rig = {
	model: Model,
	parts: { BasePart },
	torso: Part,
	head: Part,
	hair: { Part },
	armL: Part,
	armR: Part,
	legL: Part,
	legR: Part,
	acc: { { part: Part, off: CFrame, bone: string } },
	props: { [string]: { part: BasePart, off: CFrame } },
	stars: Part,
	label: BillboardGui,
	labelText: TextLabel,
	ang: { [string]: number },
	cfs: { CFrame },
}

local function seeded(seed: number, n: number, salt: number): number
	return (math.floor(seed / salt) + salt * 7) % n + 1
end

function Worker.lookFor(role: string, seed: number): Look
	local r = Config.Roles[role]
	return {
		skin = Color3.fromHex(SKINS[seeded(seed, #SKINS, 1)]),
		hair = Color3.fromHex(HAIRS[seeded(seed, #HAIRS, 11)]),
		pants = Color3.fromHex(PANTS[seeded(seed, #PANTS, 101)]),
		shirt = r.shirt,
		style = STYLES[seeded(seed, #STYLES, 1009)],
		acc = r.acc,
	}
end

function Worker.hrLook(): Look
	return {
		skin = Color3.fromHex("e2ae8c"),
		hair = Color3.fromHex("2b1a10"),
		pants = Color3.fromHex("1f2937"),
		shirt = Color3.fromHex("0f766e"),
		style = "bun",
		acc = "glasses",
	}
end

local function P(m: Model, size: Vector3, color: Color3, mat: Enum.Material?): Part
	return Build.part({
		Size = size,
		CFrame = CFrame.new(),
		Color = color,
		Material = mat or Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = m,
	})
end

function Worker.build(look: Look, parent: Instance): Rig
	local m = Build.model("Worker", parent)
	local torso = P(m, Vector3.new(TW, TH, TD), look.shirt)
	local head = P(m, HS, look.skin)
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head
	local armL = P(m, AS, look.shirt)
	local armR = P(m, AS, look.shirt)
	local legL = P(m, LS, look.pants)
	local legR = P(m, LS, look.pants)

	-- hair pieces are offsets from the head centre
	local hair: { Part } = {}
	local acc: { { part: Part, off: CFrame, bone: string } } = {}
	local function hairPiece(size: Vector3, off: CFrame, shape: Enum.PartType?)
		local p = P(m, size, look.hair)
		if shape then
			p.Shape = shape
		end
		table.insert(hair, p)
		table.insert(acc, { part = p, off = off, bone = "head" })
	end
	local st = look.style
	if st == "buzz" then
		hairPiece(Vector3.new(2.0, 0.25, 1.9), CFrame.new(0, 0.95, 0.02))
	elseif st == "afro" then
		hairPiece(Vector3.new(2.7, 2.7, 2.7), CFrame.new(0, 0.6, 0.25), Enum.PartType.Ball)
	else
		hairPiece(Vector3.new(2.05, 0.55, 1.95), CFrame.new(0, 0.95, 0.05))
		hairPiece(Vector3.new(2.05, 1.0, 0.4), CFrame.new(0, 0.45, 0.85))
		if st == "long" then
			hairPiece(Vector3.new(2.05, 2.2, 0.45), CFrame.new(0, -0.2, 1.0))
		elseif st == "bun" then
			hairPiece(Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 1.3, 0.7), Enum.PartType.Ball)
		end
	end

	local function accPart(size: Vector3, color: Color3, off: CFrame, bone: string, mat: Enum.Material?)
		local p = P(m, size, color, mat)
		table.insert(acc, { part = p, off = off, bone = bone })
	end
	if look.acc == "headset" then
		accPart(Vector3.new(2.15, 0.2, 0.25), Color3.fromHex("222222"), CFrame.new(0, 1.0, 0), "head")
		accPart(Vector3.new(0.3, 0.55, 0.55), Color3.fromHex("222222"), CFrame.new(-1.05, 0.1, 0), "head")
		accPart(Vector3.new(0.12, 0.12, 0.8), Color3.fromHex("222222"), CFrame.new(-0.9, -0.35, -0.5), "head")
	elseif look.acc == "tie" then
		accPart(Vector3.new(0.35, 1.4, 0.1), Color3.fromHex("c0392b"), CFrame.new(0, 0.2, -TD / 2 - 0.05), "torso")
	elseif look.acc == "lanyard" then
		accPart(Vector3.new(0.55, 0.7, 0.08), Color3.new(1, 1, 1), CFrame.new(0, -0.2, -TD / 2 - 0.05), "torso")
		accPart(Vector3.new(0.9, 0.08, 0.06), Color3.fromHex("e0702a"), CFrame.new(0, 0.5, -TD / 2 - 0.04) * CFrame.Angles(0, 0, 0.3), "torso")
	elseif look.acc == "glasses" then
		for _, sx in ipairs({ -0.45, 0.45 }) do
			accPart(Vector3.new(0.6, 0.45, 0.08), Color3.fromHex("111111"), CFrame.new(sx, 0.1, -HS.Z / 2 - 0.05), "head")
		end
		accPart(Vector3.new(0.3, 0.08, 0.08), Color3.fromHex("111111"), CFrame.new(0, 0.2, -HS.Z / 2 - 0.05), "head")
	end

	-- props (held in the right hand unless stated)
	local props: { [string]: { part: BasePart, off: CFrame } } = {}
	local function prop(name: string, size: Vector3, color: Color3, off: CFrame, mat: Enum.Material?)
		local p = P(m, size, color, mat)
		p.Name = name
		p.Transparency = 1
		props[name] = { part = p, off = off }
	end
	prop("phone", Vector3.new(0.5, 0.9, 0.12), Color3.fromHex("1d2430"), CFrame.new(0, -0.95, -0.35))
	prop("cup", Vector3.new(0.5, 0.6, 0.5), Color3.new(1, 1, 1), CFrame.new(0, -0.95, -0.3))
	prop("clip", Vector3.new(0.9, 1.2, 0.1), Color3.fromHex("8a5c3c"), CFrame.new(0, -0.9, -0.4))
	prop("choc", Vector3.new(0.35, 0.8, 0.12), Color3.fromHex("5a3220"), CFrame.new(0, -0.95, -0.3))
	prop("burger", Vector3.new(0.75, 0.5, 0.75), Color3.fromHex("d08a3a"), CFrame.new(0, -0.95, -0.35))
	prop("sign", Vector3.new(3, 1.6, 0.15), Color3.fromHex("f4f1e8"), CFrame.new(0.9, -1.2, -0.4))
	Build.label(props.sign.part :: Part, Enum.NormalId.Front, "PAY US!", Color3.fromHex("c0392b"), nil, 60)
	Build.label(props.sign.part :: Part, Enum.NormalId.Back, "PAY US!", Color3.fromHex("c0392b"), nil, 60)
	for _, g in ipairs(props.sign.part:GetChildren()) do
		if g:IsA("SurfaceGui") then
			g.Enabled = false
		end
	end

	local stars = P(m, Vector3.new(2.2, 0.15, 2.2), Color3.fromHex("ffd84d"), Enum.Material.Neon)
	stars.Shape = Enum.PartType.Cylinder
	stars.Transparency = 1
	local sg = Instance.new("BillboardGui")
	sg.Size = UDim2.fromOffset(60, 30)
	sg.AlwaysOnTop = false
	sg.Adornee = stars
	sg.Enabled = false
	sg.Parent = stars
	local st2 = Instance.new("TextLabel")
	st2.Size = UDim2.fromScale(1, 1)
	st2.BackgroundTransparency = 1
	st2.Text = "💫⭐💫"
	st2.TextScaled = true
	st2.Parent = sg

	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromOffset(140, 34)
	label.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	label.Adornee = head
	label.MaxDistance = 45
	label.LightInfluence = 0
	label.Parent = head
	local lt = Instance.new("TextLabel")
	lt.Size = UDim2.fromScale(1, 1)
	lt.BackgroundTransparency = 1
	lt.Font = Enum.Font.GothamBold
	lt.TextScaled = true
	lt.TextColor3 = Color3.new(1, 1, 1)
	lt.TextStrokeTransparency = 0.4
	lt.Text = ""
	lt.Parent = label

	local parts: { BasePart } = { torso, head, armL, armR, legL, legR }
	for _, a in ipairs(acc) do
		table.insert(parts, a.part)
	end
	for _, p in pairs(props) do
		table.insert(parts, p.part)
	end
	table.insert(parts, stars)
	m.PrimaryPart = torso

	return {
		model = m,
		parts = parts,
		torso = torso,
		head = head,
		hair = hair,
		armL = armL,
		armR = armR,
		legL = legL,
		legR = legR,
		acc = acc,
		props = props,
		stars = stars,
		label = label,
		labelText = lt,
		ang = {},
		cfs = table.create(#parts, CFrame.new()),
	}
end

-- target joint angles per pose. Angles: arms/legs ax = swing forward (rad), az = outward;
-- head hx (+ = look up), hy (turn); tilt = torso lean forward; seated = sitting on the chair.
type Pose = { seated: boolean, aLx: number, aLz: number, aRx: number, aRz: number, lL: number, lR: number, hx: number, hy: number, tilt: number, prop: string? }

local function pose(kind: string, t: number, ph: number): Pose
	local p: Pose = { seated = true, aLx = 0.15, aLz = 0.08, aRx = 0.15, aRz = 0.08, lL = 1.5, lR = 1.5, hx = 0, hy = 0, tilt = 0, prop = nil }
	if kind == "type" then
		p.aLx = 1.25 + math.sin(t * 13) * 0.08
		p.aRx = 1.25 + math.sin(t * 13 + 2) * 0.08
		p.aLz, p.aRz = 0.12, 0.12
		p.hx = -0.15 + math.sin(t * 1.3) * 0.04
	elseif kind == "phone" then
		p.aRx, p.aRz = 2.3, -0.25
		p.aLx = 0.5
		p.hx = -0.3
		p.prop = "phone"
	elseif kind == "sleep" then
		p.tilt = 0.85
		p.aLx, p.aRx = 1.9, 1.9
		p.aLz, p.aRz = -0.35, -0.35
		p.hx = 0.25 + math.sin(t * 1.5) * 0.03
	elseif kind == "stun" then
		p.hy = math.sin(t * 14) * 0.35
		p.hx = -0.1
		p.aLx, p.aRx = 0.3, 0.3
		p.aLz, p.aRz = 0.5, 0.5
	elseif kind == "angry" then
		p.aLx = 2.8 + math.sin(t * 22) * 0.2
		p.aRx = 2.8 + math.sin(t * 22 + 1.5) * 0.2
		p.aLz, p.aRz = 0.3, 0.3
		p.hy = math.sin(t * 9) * 0.2
	elseif kind == "crash" then
		p.aLx, p.aRx = 2.5, 2.5
		p.aLz, p.aRz = 0.95, 0.95
		p.hx = 0.15
	elseif kind == "strike" then
		p.aLx, p.aRx = 2.9, 2.9
		p.aLz, p.aRz = 0.2, 0.2
		p.hy = math.sin(t * 2) * 0.15
		p.prop = "sign"
	elseif kind == "sip" then
		p.aRx = 1.9 + math.sin(t * 1.2) * 0.15
		p.aLx = 0.4
		p.prop = "cup"
		p.tilt = -0.1
	elseif kind == "eat" then -- chocolate at the desk
		p.aRx = 2.05 + math.sin(t * 5) * 0.12
		p.aRz = -0.15
		p.aLx = 0.5
		p.hx = 0.05
		p.prop = "choc"
	elseif kind == "burger" then -- lunch, standing in the break corner
		p.seated = false
		p.lL, p.lR = 0, 0
		p.aRx = 1.9 + math.sin(t * 3) * 0.2
		p.aLx = 1.7 + math.sin(t * 3 + 0.4) * 0.15
		p.hy = math.sin(t * 0.4) * 0.15
		p.prop = "burger"
	elseif kind == "chat" then -- short break: chatting, no props
		p.seated = false
		p.lL, p.lR = 0, 0
		p.aRx = 0.6 + math.max(0, math.sin(t * 2.3)) * 0.9
		p.aRz = 0.2
		p.aLx = 0.2
		p.hy = math.sin(t * 0.8) * 0.35
		p.hx = math.sin(t * 3.1) * 0.06
	elseif kind == "walk" or kind == "walkclip" then
		p.seated = false
		local s = math.sin(ph)
		p.lL, p.lR = s * 0.6, -s * 0.6
		p.aLx, p.aRx = -s * 0.5, s * 0.5
		p.aLz, p.aRz = 0.06, 0.06
		if kind == "walkclip" then
			p.aLx = 1.0
			p.prop = "clip"
		end
	elseif kind == "cup" then
		p.seated = false
		p.lL, p.lR = 0, 0
		p.aRx = 1.3 + math.sin(t * 0.9) * 0.2
		p.aLx = 0.1
		p.hy = math.sin(t * 0.5) * 0.25
		p.prop = "cup"
	elseif kind == "clip" then
		p.seated = false
		p.lL, p.lR = 0, 0
		p.aLx = 1.0
		p.hy = math.sin(t * 0.7) * 0.4
		p.prop = "clip"
	elseif kind == "scold" then
		p.seated = false
		p.lL, p.lR = 0, 0
		p.aRx = 1.6 + math.sin(t * 16) * 0.25
		p.aLx = 1.0
		p.prop = "clip"
	end
	return p
end

local function approach(rig: Rig, key: string, target: number, k: number): number
	local v = rig.ang[key]
	if v == nil then
		v = target
	else
		v += (target - v) * k
	end
	rig.ang[key] = v
	return v
end

-- root: floor-level CFrame facing the direction the worker looks (-z = forward)
function Worker.update(rig: Rig, root: CFrame, kind: string, t: number, dt: number, ph: number, stunned: boolean?)
	local p = pose(kind, t, ph)
	local k = math.min(1, dt * 10)
	local hips = approach(rig, "hips", if p.seated then SEAT_HIPS else STAND_HIPS, k)
	local tilt = approach(rig, "tilt", p.tilt, k)
	local aLx, aLz = approach(rig, "aLx", p.aLx, k), approach(rig, "aLz", p.aLz, k)
	local aRx, aRz = approach(rig, "aRx", p.aRx, k), approach(rig, "aRz", p.aRz, k)
	local lL, lR = approach(rig, "lL", p.lL, k), approach(rig, "lR", p.lR, k)
	local hx, hy = approach(rig, "hx", p.hx, k), approach(rig, "hy", p.hy, k)

	local hipCF = root * CFrame.new(0, hips, 0)
	local body = hipCF * CFrame.Angles(-tilt, 0, 0)
	local torsoCF = body * CFrame.new(0, TH / 2, 0)
	local neck = body * CFrame.new(0, TH, 0) * CFrame.Angles(hx, hy, 0)
	local headCF = neck * CFrame.new(0, HS.Y / 2, 0)
	local shoulderY = TH - 0.3
	local armLCF = body * CFrame.new(-(TW / 2 + AS.X / 2), shoulderY, 0) * CFrame.Angles(aLx, 0, -aLz) * CFrame.new(0, -AS.Y / 2 + 0.3, 0)
	local armRCF = body * CFrame.new(TW / 2 + AS.X / 2, shoulderY, 0) * CFrame.Angles(aRx, 0, aRz) * CFrame.new(0, -AS.Y / 2 + 0.3, 0)
	local legLCF = hipCF * CFrame.new(-0.45, 0, 0) * CFrame.Angles(lL, 0, 0) * CFrame.new(0, -LS.Y / 2, 0)
	local legRCF = hipCF * CFrame.new(0.45, 0, 0) * CFrame.Angles(lR, 0, 0) * CFrame.new(0, -LS.Y / 2, 0)

	local cfs = rig.cfs
	local i = 1
	local function put(cf: CFrame)
		cfs[i] = cf
		i += 1
	end
	put(torsoCF)
	put(headCF)
	put(armLCF)
	put(armRCF)
	put(legLCF)
	put(legRCF)
	for _, a in ipairs(rig.acc) do
		put((if a.bone == "head" then headCF else torsoCF) * a.off)
	end
	for name, pr in pairs(rig.props) do
		local show = p.prop == name
		if (pr.part.Transparency == 0) ~= show then
			pr.part.Transparency = if show then 0 else 1
			-- text on a hidden prop would still show through the body (the "PAY US!" sign)
			for _, g in ipairs(pr.part:GetChildren()) do
				if g:IsA("SurfaceGui") then
					g.Enabled = show
				end
			end
		end
		local hand = if name == "clip" then armLCF else armRCF
		put(if show then hand * pr.off else torsoCF)
	end
	put(headCF * CFrame.new(0, HS.Y / 2 + 0.6, 0) * CFrame.Angles(0, t * 8, math.rad(90)))
	rig.stars.Transparency = 1
	local bg = rig.stars:FindFirstChildOfClass("BillboardGui")
	if bg then
		bg.Enabled = stunned == true
	end
	workspace:BulkMoveTo(rig.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function Worker.destroy(rig: Rig?)
	if rig then
		rig.model:Destroy()
	end
end

return Worker
