--!strict
-- Game passes. IDs come from Config.GamePasses (0 = not set up yet, the pass is simply off).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local MonetizationService = {}

local owned: { [number]: { [string]: boolean } } = {}
local changed = Instance.new("BindableEvent")
MonetizationService.Changed = changed.Event -- (player, passName)

local function check(player: Player, name: string): boolean
	local id = (Config.GamePasses :: any)[name] :: number
	if not id or id == 0 then
		return false
	end
	local ok, res = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	return ok and res == true
end

function MonetizationService.load(player: Player)
	local t = {}
	for name in pairs(Config.GamePasses) do
		t[name] = check(player, name)
	end
	owned[player.UserId] = t
end

function MonetizationService.has(player: Player, name: string): boolean
	local t = owned[player.UserId]
	return t ~= nil and t[name] == true
end

function MonetizationService.forget(player: Player)
	owned[player.UserId] = nil
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
	if not purchased then
		return
	end
	for name, id in pairs(Config.GamePasses) do
		if id == passId then
			owned[player.UserId] = owned[player.UserId] or {}
			owned[player.UserId][name] = true
			changed:Fire(player, name)
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	MonetizationService.forget(p)
end)

return MonetizationService
