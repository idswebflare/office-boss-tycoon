--!strict
-- Two global leaderboards in OrderedDataStores:
--   BestMoney   : peak coins, stored as round(log10(coins) * 1e13) so it never overflows int64
--   Floor10Time : seconds of play it took to buy Floor 10 (lower is better, written once)
-- Results are cached and refreshed every Config.LEADERBOARD_REFRESH seconds; hub boards show them.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Layout = require(Shared.Layout)
local Format = require(Shared.Format)
local Build = require(Shared.Build)

local LeaderboardService = {}

type Row = { name: string, userId: number, value: number }
local cache: { money: { Row }, f10: { Row }, at: number } = { money = {}, f10 = {}, at = 0 }

local moneyStore: OrderedDataStore?
local f10Store: OrderedDataStore?
pcall(function()
	moneyStore = DataStoreService:GetOrderedDataStore(Config.Stores.BestMoney)
	f10Store = DataStoreService:GetOrderedDataStore(Config.Stores.Floor10Time)
end)

local lastWrite: { [number]: number } = {}
local names: { [number]: string } = {}

local function encodeMoney(c: number): number
	return math.floor(math.log10(math.max(c, 1)) * 1e13)
end
local function decodeMoney(v: number): number
	return 10 ^ (v / 1e13)
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		names[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if ok then n else "Player"
	return names[userId]
end

-- Call often; writes are throttled to one per player per 3 minutes (plus forced ones).
function LeaderboardService.submit(userId: number, best: number, f10: number?, force: boolean?)
	local now = os.clock()
	if not force and lastWrite[userId] and now - lastWrite[userId] < 180 then
		return
	end
	lastWrite[userId] = now
	local ms, fs = moneyStore, f10Store
	task.spawn(function()
		if ms then
			pcall(function()
				ms:UpdateAsync("u_" .. userId, function(old: number?)
					local v = encodeMoney(best)
					if old and old >= v then
						return nil
					end
					return v
				end)
			end)
		end
		if fs and f10 then
			pcall(function()
				fs:UpdateAsync("u_" .. userId, function(old: number?)
					local v = math.max(1, math.floor(f10))
					if old and old <= v then
						return nil
					end
					return v
				end)
			end)
		end
	end)
end

local function fetch(store: OrderedDataStore?, ascending: boolean, decode: (number) -> number): { Row }
	if not store then
		return {}
	end
	local ok, pages = pcall(function()
		return store:GetSortedAsync(ascending, Config.LEADERBOARD_SIZE)
	end)
	if not ok then
		return {}
	end
	local out = {}
	for _, e in ipairs((pages :: DataStorePages):GetCurrentPage()) do
		local id = tonumber(string.sub(e.key, 3)) or 0
		table.insert(out, { name = nameOf(id), userId = id, value = decode(e.value) })
	end
	return out
end

local boards: { [string]: ScrollingFrame } = {}

local function makeBoard(key: string, title: string, cf: CFrame)
	local city = workspace:FindFirstChild("City")
	local part = Build.part({
		Name = "Board_" .. key,
		Size = Vector3.new(22, 16, 1),
		CFrame = cf,
		Color = Color3.fromHex("14171c"),
		Parent = city or workspace,
	})
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.LightInfluence = 0
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0.12, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromHex("f6c343")
	t.Text = title
	t.Parent = g
	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(0.94, 0, 0.84, 0)
	list.Position = UDim2.new(0.03, 0, 0.14, 0)
	list.BackgroundTransparency = 1
	list.ScrollBarThickness = 0
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = g
	local lay = Instance.new("UIListLayout")
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = list
	boards[key] = list
end

local function fillBoard(key: string, rows: { Row }, fmt: (number) -> string)
	local list = boards[key]
	if not list then
		return
	end
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	for i, r in ipairs(rows) do
		if i > 10 then
			break
		end
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, 40)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextScaled = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = if i == 1 then Color3.fromHex("f6c343") else Color3.new(1, 1, 1)
		l.Text = string.format("%d. %s  -  %s", i, r.name, fmt(r.value))
		l.LayoutOrder = i
		l.Parent = list
	end
	if #rows == 0 then
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, 40)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham
		l.TextScaled = true
		l.TextColor3 = Color3.fromHex("9aa3ad")
		l.Text = "Be the first!"
		l.Parent = list
	end
end

function LeaderboardService.refresh()
	cache.money = fetch(moneyStore, false, decodeMoney)
	cache.f10 = fetch(f10Store, true, function(v)
		return v
	end)
	cache.at = os.time()
	fillBoard("money", cache.money, function(v)
		return Format.num(v) .. " 🪙"
	end)
	fillBoard("f10", cache.f10, Format.time)
end

function LeaderboardService.get()
	return { money = cache.money, f10 = cache.f10, at = cache.at }
end

function LeaderboardService.start()
	makeBoard("money", "🏆 Richest Bosses", Layout.BOARD_MONEY)
	makeBoard("f10", "⏱️ Fastest to Floor 10", Layout.BOARD_F10)
	task.spawn(function()
		while true do
			LeaderboardService.refresh()
			task.wait(Config.LEADERBOARD_REFRESH)
		end
	end)
end

return LeaderboardService
