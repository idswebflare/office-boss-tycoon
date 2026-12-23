--!strict
-- Builds each owner's penthouse on top of their tower, keeps decor in sync with their save,
-- and runs the interactions (sit, play piano, rev the car, feed fish, ...) for owner and visitors.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Layout = require(Shared.Layout)
local Net = require(Shared.Net)
local Catalog = require(Shared.PenthouseCatalog)
local Economy = require(Shared.Economy)

local Services = script.Parent
local PlotService = require(Services.PlotService)
local Penthouse = require(Services.Parent.Builders.Penthouse)

local PenthouseService = {}

local FX = Net.event("FX")
local shells: { [number]: Penthouse.Shell } = {} -- plot index -> shell
local elevatorCb: ((Player, number) -> ())? = nil
local notifyCb: ((Player, string, any) -> ())? = nil

function PenthouseService.arrivalCFrame(plotCF: CFrame): CFrame
	local cf = Penthouse.levelCFrame(plotCF)
	local p = cf:PointToWorldSpace(Catalog.ARRIVE * Layout.M)
	return CFrame.lookAt(p, p + cf.RightVector)
end

local function ownerIdOf(plot: number): number
	local p = PlotService.ownerOf(plot)
	return if p then p.UserId else 0
end

function PenthouseService.ensure(player: Player, plot: number, S: Economy.State)
	if shells[plot] then
		return
	end
	PlotService.setRoofVisible(plot, false)
	local tower = PlotService.tower(plot)
	local shell = Penthouse.buildShell(tower.plotCF, tower.model)
	shells[plot] = shell
	shell.elevatorPrompt.Triggered:Connect(function(who: Player)
		if elevatorCb then
			elevatorCb(who, ownerIdOf(plot))
		end
	end)
	shell.liftUp.Triggered:Connect(function(who: Player)
		local ch = who.Character
		if ch then
			local pad = shell.model:FindFirstChild("LiftPadUp") :: BasePart
			ch:PivotTo(pad.CFrame * CFrame.new(0, 3.5, 0))
		end
	end)
	shell.liftDown.Triggered:Connect(function(who: Player)
		local ch = who.Character
		if ch then
			local pad = shell.model:FindFirstChild("LiftPadDown") :: BasePart
			ch:PivotTo(pad.CFrame * CFrame.new(0, 3.5, 3.5))
		end
	end)
	-- [NEW] concierge desk: the owner opens the decor shop, visitors just get a friendly note
	shell.shopPrompt.Triggered:Connect(function(who: Player)
		if not notifyCb then
			return
		end
		if who == player then
			notifyCb(who, "panel", { name = "penthouse" })
		else
			notifyCb(who, "toast", { text = "👑 Only " .. player.DisplayName .. " can shop for this penthouse.", bad = false })
		end
	end)
	for i, spot in ipairs(Catalog.Spots) do
		Penthouse.buildSpot(shell, i, S.ph.e[spot.key] or 0, player.UserId)
	end
end

function PenthouseService.refreshSpot(player: Player, plot: number, S: Economy.State, index: number)
	local shell = shells[plot]
	if not shell then
		return
	end
	local spot = Catalog.Spots[index]
	Penthouse.buildSpot(shell, index, S.ph.e[spot.key] or 0, player.UserId)
end

function PenthouseService.remove(plot: number)
	local shell = shells[plot]
	if shell then
		shell.model:Destroy()
		shells[plot] = nil
	end
	PlotService.setRoofVisible(plot, true)
end

function PenthouseService.onElevator(cb: (Player, number) -> ())
	elevatorCb = cb
end
function PenthouseService.setNotify(cb: (Player, string, any) -> ())
	notifyCb = cb
end

-- ===== decor interactions =====
local busy: { [Instance]: boolean } = {}

local function playersNear(pos: Vector3, range: number): { Player }
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (r.Position - pos).Magnitude < range then
			table.insert(out, p)
		end
	end
	return out
end

local function fxNear(model: Model, kind: string, extra: any?)
	local anchor = model.PrimaryPart
	if not anchor then
		return
	end
	for _, p in ipairs(playersNear(anchor.Position, 120)) do
		FX:FireClient(p, kind, anchor.Position, extra)
	end
end

local function sitIn(model: Model, player: Player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best: Seat? = nil
	local bd = math.huge
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Seat") and not d.Occupant then
			local dist = if root then (d.Position - root.Position).Magnitude else 0
			if dist < bd then
				bd = dist
				best = d
			end
		end
	end
	if best then
		best:Sit(hum)
	end
end

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= "UsePrompt" then
		return
	end
	local key = prompt:GetAttribute("Spot")
	local model = prompt.Parent and prompt.Parent.Parent
	if typeof(key) ~= "string" or not model or not model:IsA("Model") then
		return
	end
	local spot = Catalog.byKey(key)
	if not spot then
		return
	end
	if spot.use == "sit" then
		sitIn(model, player)
	elseif spot.use == "play" then
		sitIn(model, player)
		fxNear(model, "piano", math.random(1, 4))
	elseif spot.use == "rev" then
		fxNear(model, "rev")
	elseif spot.use == "feed" then
		fxNear(model, "feed")
	elseif spot.use == "drink" then
		sitIn(model, player)
		if notifyCb then
			notifyCb(player, "toast", { text = "🥤 Refreshing! Back to running an empire." })
		end
	elseif spot.use == "look" then
		if notifyCb then
			-- look out across the city towards the hub, slightly upwards
			local anchor = model.PrimaryPart :: BasePart
			local flat = Vector3.new(-anchor.Position.X, 0, -anchor.Position.Z).Unit
			notifyCb(player, "scope", { pos = anchor.Position + Vector3.new(0, 1.5, 0), dir = (flat + Vector3.new(0, 0.12, 0)).Unit })
		end
	elseif spot.use == "spin" then
		local spinner = model:FindFirstChild("Spinner") :: Model?
		if spinner and not busy[spinner] then
			busy[spinner] = true
			local start = spinner:GetPivot()
			local v = Instance.new("NumberValue")
			v.Changed:Connect(function(a)
				spinner:PivotTo(start * CFrame.Angles(0, a, 0))
			end)
			local tw = TweenService:Create(v, TweenInfo.new(2.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Value = math.pi * 4 })
			tw:Play()
			tw.Completed:Connect(function()
				v:Destroy()
				busy[spinner] = nil
			end)
		end
		fxNear(model, "spin")
	elseif spot.use == "dim" then
		local on = not (model:GetAttribute("Dim") == true)
		model:SetAttribute("Dim", on)
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("PointLight") then
				d.Brightness = if on then 0.4 else 1.6
				d.Color = if on then Color3.fromHex("ff9a5a") else Color3.fromHex("fff1d8")
			end
		end
	end
end)

return PenthouseService
