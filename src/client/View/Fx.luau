--!strict
-- Floating text, coin bursts, camera kick, fade, telescope view and penthouse effects.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Build = require(Shared.Build)

local Sound = require(script.Parent.Parent.Sound)

local Fx = {}

local folder = Instance.new("Folder")
folder.Name = "LocalFx"
folder.Parent = workspace

function Fx.float(pos: Vector3, text: string, color: Color3?)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromOffset(200, 50)
	g.AlwaysOnTop = true
	g.LightInfluence = 0
	g.Adornee = a
	g.Parent = a
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = color or Color3.fromHex("ffd84d")
	t.TextStrokeTransparency = 0.2
	t.Text = text
	t.Parent = g
	TweenService:Create(a, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { WorldPosition = pos + Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.2, function()
		a:Destroy()
	end)
end

function Fx.burst(pos: Vector3, n: number, color: Color3?)
	for _ = 1, n do
		local p = Build.part({
			Name = "Coin",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.12, 0.5, 0.5),
			CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Color = color or Color3.fromHex("f6c343"),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.4, math.random() - 0.5).Unit * (2 + math.random() * 2.5)
		TweenService:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(pos + dir) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Transparency = 1,
		}):Play()
		task.delay(0.65, function()
			p:Destroy()
		end)
	end
end

-- short camera kick (bonk feedback)
local kick = 0
RunService:BindToRenderStep("OBT_Kick", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if kick > 0 then
		local cam = workspace.CurrentCamera
		cam.CFrame *= CFrame.Angles(math.rad(kick * 25) * (math.random() - 0.5), math.rad(kick * 25) * (math.random() - 0.5), 0)
		kick = math.max(0, kick - dt)
	end
end)
function Fx.kick(amount: number)
	kick = math.max(kick, amount)
end

-- fade overlay (elevator)
local fadeFrame: Frame? = nil
function Fx.bindFade(f: Frame)
	fadeFrame = f
end
function Fx.fade()
	local f = fadeFrame
	if not f then
		return
	end
	f.Visible = true
	f.BackgroundTransparency = 1
	TweenService:Create(f, TweenInfo.new(0.3), { BackgroundTransparency = 0 }):Play()
	task.delay(0.75, function()
		local tw = TweenService:Create(f, TweenInfo.new(0.35), { BackgroundTransparency = 1 })
		tw:Play()
		tw.Completed:Once(function()
			f.Visible = false
		end)
	end)
end

-- telescope: zoomed view across the city for a few seconds
local scoping = false
function Fx.scope(pos: Vector3, dir: Vector3)
	if scoping then
		return
	end
	scoping = true
	local cam = workspace.CurrentCamera
	local oldType, oldFov = cam.CameraType, cam.FieldOfView
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(pos, pos + dir)
	TweenService:Create(cam, TweenInfo.new(1.2, Enum.EasingStyle.Sine), { FieldOfView = 14 }):Play()
	task.delay(5, function()
		cam.FieldOfView = oldFov
		cam.CameraType = oldType
		scoping = false
	end)
end

-- penthouse effects from the server (seen by everyone nearby)
local MELODIES = {
	{ 1, 1.26, 1.5, 2, 1.5, 1.26 },
	{ 0.84, 1, 1.26, 1.68, 1.26, 1 },
	{ 0.67, 0.84, 1, 1.33, 1, 0.84 },
	{ 0.75, 0.94, 1.12, 1.5, 1.12, 0.94 },
}
function Fx.penthouse(kind: string, pos: Vector3, extra: any)
	if kind == "piano" then
		local mel = MELODIES[(tonumber(extra) or 1)] or MELODIES[1]
		for i, p in ipairs(mel) do
			task.delay((i - 1) * 0.28, function()
				Sound.at(pos, "ding", p, 0.6)
				Fx.float(pos + Vector3.new(math.random() * 2 - 1, 1, 0), "🎵", Color3.new(1, 1, 1))
			end)
		end
	elseif kind == "rev" then
		for i = 0, 3 do
			task.delay(i * 0.18, function()
				Sound.at(pos, "build", 0.5 + i * 0.12, 0.9)
			end)
		end
		local me = Players.LocalPlayer.Character
		local r = me and me:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (r.Position - pos).Magnitude < 40 then
			Fx.kick(0.6)
		end
		Fx.float(pos + Vector3.new(0, 2, 0), "VROOM!", Color3.fromHex("ff6b3d"))
	elseif kind == "feed" then
		Fx.burst(pos + Vector3.new(0, 2, 0), 14, Color3.fromHex("d9a066"))
		Fx.float(pos + Vector3.new(0, 3, 0), "🐟 nom nom", Color3.fromHex("9fd0f2"))
	elseif kind == "spin" then
		Fx.burst(pos + Vector3.new(0, 1, 0), 18, Color3.fromHex("fff1d8"))
		Sound.at(pos, "gift", 1.2, 0.5)
	end
end

return Fx
