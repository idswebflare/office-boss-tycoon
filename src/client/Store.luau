--!strict
-- Client mirror of the player's company (decoded snapshots) + helpers to call server actions.

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local Snapshot = require(Shared.Snapshot)

local Store = {}

Store.S = nil :: any -- State-shaped mirror, nil until the first snapshot
Store.x = nil :: any -- extra: cps, loc, gift, passes, hrPhase, phB
Store.recvAt = 0
Store.V = nil :: any -- [NEW] view-only copy of the floor you're visiting in someone else's tower
Store.vx = nil :: any -- its extras (host name, HR phase)
local vHost = 0

local changed = Instance.new("BindableEvent")
Store.Changed = changed.Event

local ActionFn = Net.func("Action")
local toastFn: ((string, boolean?) -> ())? = nil
local askFn: ((string, string, () -> ()) -> ())? = nil

Net.event("State").OnClientEvent:Connect(function(snap)
	Store.S = Snapshot.apply(Store.S, snap)
	Store.x = snap.x
	local loc = snap.x and snap.x.loc
	if snap.visit and loc then
		if vHost ~= loc.host then
			Store.V = nil
			vHost = loc.host
		end
		Store.V = Snapshot.apply(Store.V, snap.visit)
		Store.vx = snap.visit.x
	else
		Store.V, Store.vx, vHost = nil, nil, 0
	end
	Store.recvAt = os.clock()
	changed:Fire()
end)

function Store.ready(): boolean
	return Store.S ~= nil
end

-- smooth coin counter between snapshots
function Store.coins(): number
	if not Store.S then
		return 0
	end
	return Store.S.coins + (Store.x.cps or 0) * math.min(os.clock() - Store.recvAt, 1)
end

-- the office floor the player is standing on (their own), or nil
function Store.floor(): number?
	local x = Store.x
	if x and x.loc.kind == "floor" and x.loc.host == Players.LocalPlayer.UserId then
		return x.loc.level
	end
	return nil
end

-- touch screen with no keyboard = phone/tablet
function Store.isPhone(): boolean
	local UIS = game:GetService("UserInputService")
	return UIS.TouchEnabled and not UIS.KeyboardEnabled
end

-- visiting someone's office floor: returns (floor, hostUserId)
function Store.visitFloor(): (number?, number?)
	local x = Store.x
	if x and Store.V and x.loc.kind == "floor" and x.loc.host ~= Players.LocalPlayer.UserId then
		return x.loc.level, x.loc.host
	end
	return nil, nil
end

function Store.bindUI(toast: (string, boolean?) -> (), ask: (string, string, () -> ()) -> ())
	toastFn = toast
	askFn = ask
end

function Store.toast(text: string, bad: boolean?)
	if toastFn then
		toastFn(text, bad)
	end
end

function Store.action(name: string, ...: any): boolean
	local ok, res, msg = pcall(ActionFn.InvokeServer, ActionFn, name, ...)
	if not ok then
		Store.toast("Connection hiccup, try again", true)
		return false
	end
	if typeof(msg) == "string" then
		local pass = string.match(msg, "^needpass:(%w+)$")
		if pass then
			Store.buy(pass)
		else
			Store.toast(msg, not res)
		end
	end
	return res == true
end

-- Robux purchases. key = a Config.GamePasses or Config.Products key.
local priceCache: { [string]: number | false } = {}
function Store.idFor(key: string): (number, string)
	local kind = if (Config.GamePasses :: any)[key] ~= nil then "pass" else "product"
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("ShopIds")
	local resolved = folder and folder:GetAttribute(key)
	if typeof(resolved) == "number" and resolved ~= 0 then
		return resolved, kind
	end
	local fixed = if kind == "pass" then (Config.GamePasses :: any)[key] else (Config.Products :: any)[key]
	return fixed or 0, kind
end

-- Robux price from Roblox (cached); nil while loading or if not on sale
function Store.price(key: string, onLoaded: () -> ()): number?
	local id, kind = Store.idFor(key)
	if id == 0 then
		return nil
	end
	local cached = priceCache[key]
	if cached ~= nil then
		return if cached then cached else nil
	end
	priceCache[key] = false
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, if kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			priceCache[key] = info.PriceInRobux
			onLoaded()
		end
	end)
	return nil
end

function Store.buy(key: string)
	local id, kind = Store.idFor(key)
	if id == 0 then
		Store.toast("Coming soon! This item isn't on sale yet.", true)
		return
	end
	if kind == "pass" then
		MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, id)
	else
		MarketplaceService:PromptProductPurchase(Players.LocalPlayer, id)
	end
end

function Store.owns(key: string): boolean
	local x = Store.x
	local map = { DoubleIncome = "double", VipDecor = "vipDecor", DoubleBonk = "bonk2", AutoBonker = "auto", VIP = "vip" }
	return x ~= nil and x.passes ~= nil and map[key] ~= nil and x.passes[map[key]] == true
end

-- Same "Payroll warning" as the original okSpend(): warn if a purchase eats the wage reserve.
function Store.spend(cost: number, fn: () -> ())
	local S = Store.S
	if not S then
		return
	end
	local r = Economy.reserve(S)
	if S.coins - cost >= r or not askFn then
		fn()
		return
	end
	askFn(
		string.format(
			"⚠️ Payroll warning\n\nAfter this you'd have %s 🪙, but workers close to striking are owed about %s 🪙. Unpaid workers strike and eventually quit.\n\nBuy anyway?",
			require(Shared.Format).num(S.coins - cost),
			require(Shared.Format).num(r)
		),
		"Buy anyway",
		fn
	)
end

return Store
