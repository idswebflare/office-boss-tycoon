--!strict
-- Shows the way to the elevator while you're in your own lobby: a pulsing trail of glowing arrows on the
-- floor, a light beam from you to the doors, and a bouncing "ELEVATOR" sign. Local only.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Layout = require(Shared.Layout)
local Build = require(Shared.Build)

local Store = require(script.Parent.Parent.Store)

local Guide = {}

local player = Players.LocalPlayer
local GOLD = Color3.fromHex("ffd24a")

type Kit = { folder: Folder, arrows: { Part }, beam: Beam, a0: Attachment, sign: BillboardGui, signPart: Part, base: CFrame }
local kit: Kit? = nil

local function myLobby(): (CFrame?, BasePart?)
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil, nil
	end
	for _, m in ipairs(plots:GetChildren()) do
		if m:GetAttribute("OwnerUserId") == player.UserId then
			local idx = m:GetAttribute("PlotIndex")
			local shell = m:FindFirstChild("Shell")
			local lobby = shell and shell:FindFirstChild("Lobby")
			local doors = lobby and lobby:FindFirstChild("ElevatorDoors")
			if typeof(idx) == "number" and doors and doors:IsA("BasePart") then
				return Layout.levelCFrame(Layout.plotCFrame(idx), 0), doors
			end
		end
	end
	return nil, nil
end

local function build(lcf: CFrame, doors: BasePart): Kit
	local folder = Instance.new("Folder")
	folder.Name = "LocalGuide"
	folder.Parent = workspace
	-- arrows from the lobby entrance area to just in front of the elevator
	local from = Vector3.new(0, 0.18, 18)
	local to = Vector3.new(Layout.ARRIVE.X * Layout.M + 4, 0.18, 0)
	local arrows: { Part } = {}
	local n = 9
	local dir = (to - from).Unit
	local yaw = math.atan2(-dir.X, -dir.Z)
	for i = 0, n - 1 do
		local p = from:Lerp(to, i / (n - 1))
		local cf = lcf * CFrame.new(p) * CFrame.Angles(0, yaw, 0)
		-- a chevron: two thin bars in a V, pointing along the path
		for _, side in ipairs({ -1, 1 }) do
			local bar = Build.part({
				Name = "Arrow",
				Size = Vector3.new(0.5, 0.06, 2.6),
				CFrame = cf * CFrame.Angles(0, side * math.rad(40), 0) * CFrame.new(0, 0, 1.0),
				Color = GOLD,
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = folder,
			})
			table.insert(arrows, bar)
		end
	end
	-- beam from the player to the doors
	local a1 = Instance.new("Attachment")
	a1.Name = "GuideTarget"
	a1.WorldPosition = doors.Position + lcf.RightVector * 3
	a1.Parent = workspace.Terrain
	local a0 = Instance.new("Attachment")
	a0.Name = "GuideFrom"
	a0.Parent = workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(GOLD)
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Width0 = 0.5
	beam.Width1 = 1.4
	beam.Segments = 12
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 0.2) })
	beam.Parent = folder
	-- floating sign above the doors
	local signPart = Build.part({ Name = "SignAnchor", Size = Vector3.new(1, 1, 1), CFrame = doors.CFrame * CFrame.new(0, 6.2, 0), Transparency = 1, CanCollide = false, Parent = folder })
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromScale(5.5, 1.4) -- sized in studs: it shrinks with distance like a real sign
	sign.AlwaysOnTop = false
	sign.LightInfluence = 0
	sign.MaxDistance = 80
	sign.Adornee = signPart
	sign.Parent = signPart
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromHex("12151b")
	bg.BackgroundTransparency = 0.1
	bg.Parent = sign
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = bg
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = bg
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = GOLD
	t.Text = "⬆️ Elevator"
	t.Parent = bg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = bg
	folder.Destroying:Connect(function()
		a1:Destroy()
		a0:Destroy()
	end)
	return { folder = folder, arrows = arrows, beam = beam, a0 = a0, sign = sign, signPart = signPart, base = doors.CFrame * CFrame.new(0, 6.2, 0) }
end

function Guide.update(t: number)
	local x = Store.x
	local inLobby = x ~= nil and x.loc.kind == "lobby" and x.loc.host == player.UserId
	if not inLobby then
		if kit then
			kit.folder:Destroy()
			kit = nil
		end
		return
	end
	if not kit then
		local lcf, doors = myLobby()
		if not lcf or not doors then
			return
		end
		kit = build(lcf, doors)
	end
	local k = kit :: Kit
	-- arrows light up in a wave towards the elevator
	local n = #k.arrows // 2
	for i, a in ipairs(k.arrows) do
		local idx = (i - 1) // 2
		local wave = (t * 2.2 - idx / n * 3) % 3
		a.Transparency = if wave < 1 then 0.05 else 0.6
	end
	-- beam starts at the player
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		k.a0.WorldPosition = root.Position - Vector3.new(0, 2.2, 0)
		local near = (root.Position - k.signPart.Position).Magnitude < 16
		k.beam.Enabled = not near
	end
	k.signPart.CFrame = k.base * CFrame.new(0, math.sin(t * 2) * 0.15, 0)
end

return Guide
