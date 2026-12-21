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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local owned: { [number]: { [string]: boolean } } = {}
local ids: { [string]: number } = {} -- resolved shop key -> Roblox ID
local kinds: { [string]: string } = {}
local changed = Instance.new("BindableEvent")
MonetizationService.Changed = changed.Event -- (player, passName)

type GrantFn = (Player, string, string) -> boolean
local grantFn: GrantFn? = nil

local function norm(s: string): string
	return (string.gsub(string.lower(s), "[^%w]", ""))
end

local function keyForName(name: string, kind: string): string?
	local n = norm(name)
	local fuzzy: string? = nil
	for _, item in ipairs(Config.Shop) do
		if item.kind == kind then
			local m = norm(item.name)
			if m == n then
				return item.key
			elseif string.find(n, m, 1, true) or string.find(m, n, 1, true) then
				fuzzy = fuzzy or item.key
			end
		end
	end
	return fuzzy
end

-- Work out which Roblox ID belongs to which shop item, and share the result with clients
-- (ReplicatedStorage.ShopIds attributes). Call once at server start; it waits on Roblox.
function MonetizationService.resolve()
	for key, id in pairs(Config.GamePasses) do
		kinds[key] = "pass"
		if id ~= 0 then
			ids[key] = id
		end
	end
	for key, id in pairs(Config.Products) do
		kinds[key] = "product"
		if id ~= 0 then
			ids[key] = id
		end
	end
	local function lookup(list: { number }, infoType: Enum.InfoType, kind: string)
		for _, id in ipairs(list) do
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(id, infoType)
			end)
			local key = if ok and info and info.Name then keyForName(info.Name, kind) else nil
			if key then
				if not ids[key] then
					ids[key] = id
				end
				print(string.format("[Shop] %s %d %q -> %s", kind, id, info.Name, key))
			else
				warn(string.format("[Shop] could not match %s %d (%s) to a shop item name", kind, id, if ok and info then tostring(info.Name) else "lookup failed"))
			end
		end
	end
	lookup(Config.PassIdList, Enum.InfoType.GamePass, "pass")
	lookup(Config.ProductIdList, Enum.InfoType.Product, "product")
	local folder = ReplicatedStorage:FindFirstChild("ShopIds") or Instance.new("Folder")
	folder.Name = "ShopIds"
	for key, id in pairs(ids) do
		folder:SetAttribute(key, id)
	end
	folder.Parent = ReplicatedStorage
end

function MonetizationService.idOf(key: string): number
	return ids[key] or 0
end

local function check(player: Player, name: string): boolean
	local id = ids[name]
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
	for name, id in pairs(ids) do
		if id == passId and kinds[name] == "pass" then
			owned[player.UserId] = owned[player.UserId] or {}
			owned[player.UserId][name] = true
			changed:Fire(player, name)
		end
	end
end)

local function productKey(id: number): string?
	for key, pid in pairs(ids) do
		if pid == id and kinds[key] == "product" then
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
			warn("[Monetization] unknown product id", info.ProductId, "- add it to Config.ProductIdList")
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
