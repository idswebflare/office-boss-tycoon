--!strict
-- [NEW] What you're carrying, as you see it in first person.
-- Roblox hides your own body (and anything stuck to it) in first person, so the cup / tray the server puts in
-- your hands is invisible to you there. This draws a local copy in front of the camera instead: one treat is held
-- low on the right, two or more sit on a tray held with both hands. In third person the server's copy shows.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Build = require(Shared.Build)

local Store = require(script.Parent.Parent.Store)

local Held = {}

local player = Players.LocalPlayer
local model: Model? = nil
local key = ""
local bobT = 0

local UP = CFrame.Angles(0, 0, math.rad(90)) -- cylinder standing upright

local function piece(m: Model, size: Vector3, color: Color3, shape: Enum.PartType?, mat: Enum.Material?): Part
	local p = Build.part({ Name = "Held", Size = size, CFrame = CFrame.new(), Color = color, Material = mat, CanCollide = false, CastShadow = false, Parent = m })
	if shape then
		p.Shape = shape
	end
	return p
end

-- parts are placed every frame from these offsets (relative to the held model's origin)
type Bit = { part: Part, off: CFrame }
local bits: { Bit } = {}

local function add(m: Model, off: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?, mat: Enum.Material?)
	table.insert(bits, { part = piece(m, size, color, shape, mat), off = off })
end

local function treat(m: Model, i: number, at: CFrame)
	if i == 2 then -- takeaway coffee: cup, sleeve, lid
		add(m, at * CFrame.new(0, 0.35, 0) * UP, Vector3.new(0.7, 0.45, 0.45), Color3.new(1, 1, 1), Enum.PartType.Cylinder)
		add(m, at * CFrame.new(0, 0.3, 0) * UP, Vector3.new(0.25, 0.48, 0.48), Color3.fromHex("a0703c"), Enum.PartType.Cylinder)
		add(m, at * CFrame.new(0, 0.73, 0) * UP, Vector3.new(0.08, 0.5, 0.5), Color3.fromHex("2b2b2b"), Enum.PartType.Cylinder)
	else -- chocolate bar in a red wrapper
		add(m, at * CFrame.new(0, 0.07, 0), Vector3.new(0.55, 0.12, 0.28), Color3.fromHex("5a3220"))
		add(m, at * CFrame.new(0.12, 0.08, 0), Vector3.new(0.35, 0.14, 0.3), Color3.fromHex("d62828"))
	end
end

local function skin(): Color3
	local ch = player.Character
	local h = ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm")) :: BasePart?
	return if h then h.Color else Color3.fromHex("f1c27d")
end

local function rebuild(n1: number, n2: number)
	if model then
		model:Destroy()
		model = nil
	end
	table.clear(bits)
	local total = n1 + n2
	if total <= 0 then
		return
	end
	local m = Instance.new("Model")
	m.Name = "HeldView"
	local hand = skin()
	if total == 1 then
		-- one treat in your right hand
		add(m, CFrame.new(0.05, -0.15, 0.1), Vector3.new(0.55, 0.5, 0.55), hand)
		treat(m, if n2 > 0 then 2 else 1, CFrame.new(0, -0.05, 0))
	else
		-- a serving tray held with both hands
		add(m, CFrame.new(), Vector3.new(2.4, 0.12, 1.7), Color3.fromHex("c3c9d0"), nil, Enum.Material.Metal)
		add(m, CFrame.new(-1.25, -0.05, 0.2), Vector3.new(0.45, 0.4, 0.6), hand)
		add(m, CFrame.new(1.25, -0.05, 0.2), Vector3.new(0.45, 0.4, 0.6), hand)
		local k = 0
		for i = 2, 1, -1 do
			for _ = 1, (if i == 2 then n2 else n1) do
				local col, row = k % 4, k // 4
				treat(m, i, CFrame.new(-0.85 + col * 0.57, 0.06, -0.55 + row * 0.55))
				k += 1
			end
		end
	end
	m.Parent = workspace.CurrentCamera
	model = m
end

local function firstPerson(): boolean
	local cam = workspace.CurrentCamera
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head") :: BasePart?
	if not cam or not head then
		return false
	end
	return (cam.CFrame.Position - head.Position).Magnitude < 1.6
end

function Held.update(dt: number)
	local S = Store.S
	local n1 = if S then S.tray.n[1] else 0
	local n2 = if S then S.tray.n[2] else 0
	local fp = firstPerson()
	local want = if fp and n1 + n2 > 0 then string.format("%d,%d", n1, n2) else ""
	if want ~= key then
		key = want
		rebuild(if want == "" then 0 else n1, if want == "" then 0 else n2)
	end
	if not model then
		return
	end
	-- gentle bob while walking
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	local speed = if root then Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude else 0
	bobT += dt * (if speed > 1 then 9 else 2)
	local amp = if speed > 1 then 0.06 else 0.015
	local cam = workspace.CurrentCamera
	local single = n1 + n2 == 1
	local base = cam.CFrame
		* (if single then CFrame.new(0.85, -0.95, -1.9) * CFrame.Angles(0, math.rad(-12), 0) else CFrame.new(0, -1.25, -2.4) * CFrame.Angles(math.rad(18), 0, 0))
		* CFrame.new(math.sin(bobT) * amp, math.abs(math.cos(bobT)) * amp, 0)
	local parts, cfs = table.create(#bits), table.create(#bits)
	for i, b in ipairs(bits) do
		parts[i] = b.part
		cfs[i] = base * b.off
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

return Held
