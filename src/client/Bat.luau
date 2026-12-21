--!strict
-- The bonk tool. Only exists while you stand on one of your own office floors.
-- Click / tap swings; the server decides what the swing hit and pays out.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Layout = require(Shared.Layout)
local Net = require(Shared.Net)

local Store = require(script.Parent.Store)
local Sound = require(script.Parent.Sound)

local Bat = {}

local player = Players.LocalPlayer
local BonkEv = Net.event("Bonk")
local tool: Tool? = nil
local handle: Part? = nil
local lastSwing = 0
local getView: (() -> any)? = nil

local REST = CFrame.new(0, -1.3, 0) * CFrame.Angles(math.rad(-25), 0, 0)
local WIND = CFrame.new(0, -1.3, 0) * CFrame.Angles(math.rad(-70), 0, 0)
local HIT = CFrame.new(0, -1.3, 0) * CFrame.Angles(math.rad(80), 0, 0)

local function style(i: number)
	local h = handle
	if not h then
		return
	end
	local b = Config.Bats[i]
	h.Color = b.color
	h.Material = if b.glow then Enum.Material.Neon elseif b.metal >= 1 then Enum.Material.Foil else Enum.Material.SmoothPlastic
	h.Size = if i == 2 then Vector3.new(0.6, 4.4, 0.6) else Vector3.new(0.55, 3.6, 0.55)
	if tool then
		tool.ToolTip = b.name
		tool.Name = b.name
	end
end

-- choose the desk the player is facing, within reach
local function pickDesk(): number?
	local view = getView and getView()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	if not view or not root or not cam then
		return nil
	end
	local look = cam.CFrame.LookVector
	local fwd = Vector3.new(look.X, 0, look.Z)
	if fwd.Magnitude < 0.01 then
		return nil
	end
	fwd = fwd.Unit
	local S = Store.S
	local f = S.fl[view.fi]
	local best, bestScore = nil, math.huge
	for j = 1, Config.DESKS do
		local d = f.d[j]
		if d.o and (d.w or d.br) then
			local sp = Layout.seatPos(j)
			local wpos = Layout.toWorld(view.lcf, sp.X, 2.5, sp.Z)
			local off = Vector3.new(wpos.X - root.Position.X, 0, wpos.Z - root.Position.Z)
			local dist = off.Magnitude
			if dist < Config.BONK_RANGE - 1 then
				local ang = if dist < 1 then 0 else math.acos(math.clamp(off.Unit:Dot(fwd), -1, 1))
				if ang < math.rad(75) then
					local score = ang * 6 + dist
					if score < bestScore then
						bestScore = score
						best = j
					end
				end
			end
		end
	end
	return best
end

local function swing()
	local t = tool
	if not t then
		return
	end
	local now = os.clock()
	if now - lastSwing < Config.SWING_TIME then
		return
	end
	lastSwing = now
	Sound.play("whoosh", 1 + math.random() * 0.2, 0.35)
	local v = Instance.new("CFrameValue")
	v.Value = WIND
	v.Changed:Connect(function(cf)
		t.Grip = cf
	end)
	local a = TweenService:Create(v, TweenInfo.new(0.08, Enum.EasingStyle.Quad), { Value = HIT })
	a:Play()
	a.Completed:Once(function()
		local j = pickDesk()
		if j then
			BonkEv:FireServer(j)
		end
		local b = TweenService:Create(v, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Value = REST })
		b:Play()
		b.Completed:Once(function()
			v:Destroy()
		end)
	end)
end

function Bat.init(viewGetter: () -> any)
	getView = viewGetter
end

function Bat.give()
	if tool and tool.Parent then
		return
	end
	local t = Instance.new("Tool")
	t.Name = "Bat"
	t.CanBeDropped = false
	t.RequiresHandle = true
	t.Grip = REST
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = Vector3.new(0.55, 3.6, 0.55)
	h.CanCollide = false
	h.Massless = true
	h.Parent = t
	tool = t
	handle = h
	style(Store.S and Store.S.eq or 1)
	t.Activated:Connect(swing)
	t.Parent = player:FindFirstChildOfClass("Backpack")
	-- auto-equip so a phone player can swing straight away
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:EquipTool(t)
	end
end

function Bat.take()
	if tool then
		tool:Destroy()
		tool = nil
		handle = nil
	end
end

function Bat.restyle(i: number)
	style(i)
end

function Bat.has(): boolean
	return tool ~= nil and tool.Parent ~= nil
end

return Bat
