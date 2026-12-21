--!strict
-- Game passes (owned forever) and developer products (bought again and again).
-- IDs come from Config.GamePasses / Config.Products; 0 = not on sale yet.
-- Products are granted through ProcessReceipt: GameService applies the reward, remembers the
-- PurchaseId (so a retry never pays twice) and saves before we tell Roblox the purchase is done.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local MonetizationService = {}

local owned: { [number]: { [string]: boolean } } = {}
local changed = Instance.new("BindableEvent")
MonetizationService.Changed = changed.Event -- (player, passName)

type GrantFn = (Player, string, string) -> boolean
local grantFn: GrantFn? = nil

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

function MonetizationService.setGrant(fn: GrantFn)
	grantFn = fn
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
	if not purchased then
		return
	end
	for name, id in pairs(Config.GamePasses) do
		if id == passId and id ~= 0 then
			owned[player.UserId] = owned[player.UserId] or {}
			owned[player.UserId][name] = true
			changed:Fire(player, name)
		end
	end
end)

local function productKey(id: number): string?
	for key, pid in pairs(Config.Products) do
		if pid ~= 0 and pid == id then
			return key
		end
	end
	return nil
end

MarketplaceService.ProcessReceipt = function(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local key = productKey(info.ProductId)
	if not player or not key or not grantFn then
		if not key then
			warn("[Monetization] unknown product id", info.ProductId, "- add it to Config.Products")
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok, granted = pcall(grantFn :: GrantFn, player, key, tostring(info.PurchaseId))
	if ok and granted then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if not ok then
		warn("[Monetization] grant failed", key, granted)
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

Players.PlayerRemoving:Connect(function(p)
	MonetizationService.forget(p)
end)

return MonetizationService
