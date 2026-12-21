--!strict
-- Builds the city and all tower shells at server start, hands one tower to each player.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Layout = require(Shared.Layout)
local Builders = script.Parent.Parent.Builders
local Tower = require(Builders.Tower)

local PlotService = {}

local towers: { Tower.TowerHandles } = {}
local owners: { [number]: number } = {} -- plot index -> userId
local elevatorCb: ((Player, number?) -> ())? = nil

function PlotService.init()
	Tower.buildCity()
	local folder = Instance.new("Folder")
	folder.Name = "Plots"
	folder.Parent = workspace
	for i = 1, Layout.MAX_PLOTS do
		local t = Tower.build(i, folder)
		towers[i] = t
		t.elevatorPrompt.Triggered:Connect(function(player: Player)
			if elevatorCb then
				elevatorCb(player, owners[i])
			end
		end)
	end
end

function PlotService.claim(player: Player): number?
	for i = 1, Layout.MAX_PLOTS do
		if not owners[i] then
			owners[i] = player.UserId
			local t = towers[i]
			t.model:SetAttribute("OwnerUserId", player.UserId)
			t.sign.Text = player.DisplayName .. "'s Tower"
			return i
		end
	end
	return nil
end

function PlotService.release(i: number)
	owners[i] = nil
	local t = towers[i]
	if not t then
		return
	end
	t.model:SetAttribute("OwnerUserId", nil)
	t.sign.Text = "Tower available"
	t.stats.Text = ""
	for level in pairs(t.windows) do
		Tower.setFloorLit(t, level, false)
	end
	t.roof.Parent = t.model
end

function PlotService.setStats(i: number, text: string)
	local t = towers[i]
	if t and t.stats.Text ~= text then
		t.stats.Text = text
	end
end

function PlotService.plotCFrame(i: number): CFrame
	return towers[i].plotCF
end

function PlotService.tower(i: number): Tower.TowerHandles
	return towers[i]
end

function PlotService.ownerOf(i: number): Player?
	local id = owners[i]
	return if id then Players:GetPlayerByUserId(id) else nil
end

function PlotService.setFloorLit(i: number, level: number, lit: boolean)
	local t = towers[i]
	if t then
		Tower.setFloorLit(t, level, lit)
	end
end

function PlotService.setRoofVisible(i: number, visible: boolean)
	local t = towers[i]
	if t then
		t.roof.Parent = if visible then t.model else nil
	end
end

function PlotService.onElevator(cb: (Player, number?) -> ())
	elevatorCb = cb
end

return PlotService
