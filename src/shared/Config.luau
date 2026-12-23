--!strict
-- Office Boss Tycoon: every tuning number lives here.
-- Ported 1:1 from The Sweatshop 3D (dev/game_source.html, "DATA" section) unless marked [NEW].
-- Indexes are 1-based in Luau (floor 1..10, salary tier 1..6, bat 1..6).

local Config = {}

Config.GameName = "Office Boss Tycoon"
Config.SaveVersion = 2

-- ===== core timing =====
Config.DAY = 90 -- seconds per in-game day
Config.STRIKE = 7 -- days unpaid before a worker strikes
Config.QUIT = 14 -- days unpaid before a worker quits
Config.PACE = 0.35 -- global output multiplier
Config.HR_COST = 20000
Config.DESKS = 12
Config.START_COINS = 150
Config.START_TIME = 0.3 -- time of day at a fresh start (0..1)
-- [CHANGED] the company is paused while you're away: no offline progress, no wages piling up, no quits.
-- Set to a number of seconds (the original game used 7200) to bring offline progress back.
Config.OFFLINE_CAP = 0
Config.SIM_STEP = 0.25 -- server simulation tick (seconds)
Config.SYNC_RATE = 0.5 -- seconds between state snapshots sent to the owner

-- ===== roles =====
export type Role = {
	key: string,
	name: string,
	cost: number,
	out: number,
	limit: number,
	desc: string,
	shirt: Color3,
	acc: string,
}

Config.RoleOrder = { "analyst", "pioneer", "leader", "it" }
Config.Roles = {
	analyst = {
		key = "analyst",
		name = "Service Desk Analyst",
		cost = 150,
		out = 3,
		limit = 12,
		desc = "Baseline ticket cruncher.",
		shirt = Color3.fromHex("3b6fd8"),
		acc = "headset",
	},
	pioneer = {
		key = "pioneer",
		name = "Pioneer",
		cost = 3000,
		out = 35,
		limit = 3,
		desc = "High-output specialist.",
		shirt = Color3.fromHex("e0702a"),
		acc = "lanyard",
	},
	leader = {
		key = "leader",
		name = "Team Leader",
		cost = 30000,
		out = 120,
		limit = 1,
		desc = "+20% output for floor mates. Bonks cause less stress.",
		shirt = Color3.fromHex("7449d6"),
		acc = "tie",
	},
	it = {
		key = "it",
		name = "IT Support",
		cost = 15000,
		out = 0,
		limit = 1,
		desc = "Auto-reboots crashed PCs in 3-5s and halves crash chance.",
		shirt = Color3.fromHex("139a72"),
		acc = "glasses",
	},
} :: { [string]: Role }

-- ===== floors: {name, unlock cost, output multiplier} =====
Config.Floors = {
	{ name = "Basement Helpdesk", cost = 0, mult = 1 },
	{ name = "Tier 1 Operations", cost = 4e4, mult = 3.5 },
	{ name = "Technical Support", cost = 3e5, mult = 12 },
	{ name = "Escalations & QA", cost = 2e6, mult = 45 },
	{ name = "Systems Engineering", cost = 1.5e7, mult = 160 },
	{ name = "Cloud Architecture", cost = 1e8, mult = 600 },
	{ name = "Cyber Defense Hub", cost = 7e8, mult = 2200 },
	{ name = "AI Integration Wing", cost = 5e9, mult = 8000 },
	{ name = "Strategic Operations", cost = 3.5e10, mult = 3e4 },
	{ name = "Executive Suite", cost = 2.5e11, mult = 1.2e5 },
}

-- per-floor theme: carpet, wall, accent, partition
Config.Themes = {
	{ c = "6a6e74", w = "c9c3b6", a = "7d7466", p = "6c7480" },
	{ c = "47556a", w = "d3d6db", a = "2e74d6", p = "5b6c84" },
	{ c = "3f5d54", w = "dcdad2", a = "11935f", p = "58756a" },
	{ c = "6a4646", w = "dcd3c9", a = "c0392b", p = "7a5a5a" },
	{ c = "37435f", w = "d4dbe6", a = "5b8def", p = "4e5d7e" },
	{ c = "40465f", w = "e7eaf0", a = "0fb5d4", p = "55607a" },
	{ c = "253236", w = "a7b1b6", a = "00c08a", p = "34464b" },
	{ c = "3a3150", w = "dfd9ec", a = "9b5cf0", p = "574a72" },
	{ c = "4a3f2e", w = "e8e1d4", a = "d97706", p = "6b5c46" },
	{ c = "2e2216", w = "f1ead8", a = "f6c343", p = "5a4630" },
}

-- ===== salary tiers: {name, cost, output multiplier}; WAGE_SHARE = share of output paid as wages =====
Config.Salaries = {
	{ name = "Minimum Wage", cost = 0, mult = 1 },
	{ name = "Living Wage", cost = 8e3, mult = 1.6 },
	{ name = "Above Market", cost = 6e4, mult = 2.5 },
	{ name = "Golden Handcuffs", cost = 6e5, mult = 4 },
	{ name = "Executive Equity", cost = 1e7, mult = 7 },
	{ name = "Infinite Stock Options", cost = 3e8, mult = 12 },
}
Config.WAGE_SHARE = { 0.15, 0.20, 0.26, 0.33, 0.40, 0.48 }

-- ===== bonk tools [NEW names: kid-friendly, all clearly toys].
-- slack = share of the floor's income per second paid for bonking a slacker. Prices are set below (Pricing).
Config.Bats = {
	{ name = "Foam Bat", cost = 0, slack = 0.5, color = Color3.fromHex("9a6436"), metal = 0 },
	{ name = "Pool Noodle", cost = 5e3, slack = 1, color = Color3.fromHex("ff7ac8"), metal = 0 },
	{ name = "Squeaky Hammer", cost = 1.5e5, slack = 1.5, color = Color3.fromHex("e23b3b"), metal = 0 },
	{ name = "Rubber Chicken", cost = 6e6, slack = 2, color = Color3.fromHex("f2d04e"), metal = 0 },
	{ name = "Golden Gavel", cost = 4e8, slack = 2.5, color = Color3.fromHex("f2c14e"), metal = 1 },
	{ name = "Quantum Boinger", cost = 4e10, slack = 3, color = Color3.fromHex("22d3ee"), metal = 0.3, glow = true },
}
Config.SWING_TIME = 0.34
Config.BONK_RANGE = 12 -- studs, server-side check from character to the worker's seat
Config.FIX_HITS = 3

-- security cameras per floor (index = floor)
Config.CamCount = { 0, 1, 2, 3, 3, 3, 4, 4, 4, 4 }
Config.CAM_RADIUS = 2.1 -- metres
-- [CHANGED for younger players] fines are small, slower to repeat, and bonking a slacker is never fined.
-- Original: 20% of coins (min 120 x 4^floor) every 8 s.
Config.FINE_BASE = 15 -- coins, x4 per floor
Config.FINE_SECONDS = 4 -- plus this many seconds of income
Config.FINE_MAX_SHARE = 0.05 -- never more than 5% of your coins
Config.FINE_COOLDOWN = 20
Config.FINE_SLACKERS = false -- false = bonking a slacker is always allowed

-- [CHANGED] every company starts with HR, who pays wages automatically and never quits
Config.HR_AT_START = true
Config.HR_CAN_QUIT = false
Config.HR_WAGE_SHARE = 0.08 -- HR earns this share of the daily wage bill, no minimum (original: min 60/day)

-- [NEW] with nobody working anywhere, the first Service Desk Analyst on Floor 1 is free (always a way back)
Config.FIRST_WORKER_FREE = true

-- ===== bonk payout =====
Config.BONK_WORKER = 0.10 -- bonking someone who is working: 10% of the floor's income per second (and adds stress)
Config.BONK_MIN_SLACK = 5 -- minimum coins per slacker bonk, x bat tier (so Floor 1 always feels good)
Config.BONK_MIN_WORK = 1

-- ===== treats [CHANGED]: fixed price, taken from a machine you own on that floor, carried on a tray.
-- t = seconds, m = output multiplier, price = coins each. Chocolate and coffee stack (1.1 x 1.2 = +32%).
-- One of each per worker at a time; giving another refills the timer.
Config.Treats = {
	{ key = "choc", name = "Chocolate Bar", emoji = "🍫", machine = "Vending Machine", t = 120, m = 1.10, price = 25 },
	{ key = "coffee", name = "Coffee", emoji = "☕", machine = "Coffee Machine", t = 180, m = 1.20, price = 50 },
}
Config.Trays = { 3, 6, 12 } -- tray size by level (upgrade at any machine)

-- ===== gifts =====
Config.GIFT_CHECK = 45 -- seconds between gift rolls
Config.GIFT_CHANCE = 0.2
Config.GIFT_LIFETIME = 15
Config.GIFT_GAP = 100

-- ===== penthouse =====
Config.PH_COST = 5e11
Config.PH_BONUS = { 0.02, 0.05, 0.10, 0.20 } -- permanent income bonus per owned item, by tier

-- ===== leaderboards =====
Config.Stores = {
	Player = "OBT_Player_v1",
	BestMoney = "OBT_BestMoney_v1",
	Floor10Time = "OBT_Floor10Time_v1",
}
Config.LEADERBOARD_REFRESH = 90
Config.LEADERBOARD_SIZE = 25

-- ===== monetisation [NEW] =====
-- Create these on the Creator Dashboard (your game > Monetization) and paste the IDs here. 0 = not on sale yet.
-- Game passes are bought once and last forever; developer products can be bought again and again.
Config.GamePasses = {
	DoubleIncome = 0, -- x2 passive income
	DoubleBonk = 0, -- x2 coins from every bonk
	AutoBonker = 0, -- a robot bonks slackers for you, on every floor, even while you're away
	VIP = 0, -- +25% income, never fined, gold VIP tag
	VipDecor = 0, -- unlocks the "Golden Statue of You" penthouse spot
}
Config.Products = {
	CoinsSmall = 0, -- 10 minutes of income (at least 5K)
	CoinsMedium = 0, -- 1 hour of income (at least 50K)
	CoinsLarge = 0, -- 6 hours of income (at least 400K)
	Overtime = 0, -- x2 output for 10 minutes (stacks up to 1 hour)
	SkipFloor = 0, -- unlock your next floor (or the penthouse) instantly
	CoinsMega = 0, -- 24 hours of income (at least 2M)
}
-- Easiest way: just list the IDs here in any order. When the server starts it asks Roblox for each
-- item's name and matches it to the shop item with that name (see Config.Shop below).
-- An ID typed directly into Config.GamePasses / Config.Products above always wins.
Config.PassIdList = { 2128938028, 2130438112, 2130450562, 2129078043, 2128882115 }
Config.ProductIdList = { 3749499050, 3749498628, 3749498221, 3749497790, 3749497322, 3749496493 }

Config.VIP_INCOME = 0.25
Config.AUTO_BONK_DELAY = 3 -- average seconds before the robot bonks a slacker
Config.ProductCoins = {
	CoinsSmall = { seconds = 600, min = 5000 },
	CoinsMedium = { seconds = 3600, min = 50000 },
	CoinsLarge = { seconds = 21600, min = 400000 },
	CoinsMega = { seconds = 86400, min = 2000000 },
}
Config.OVERTIME_PRODUCT = 600
Config.OVERTIME_MAX = 3600

-- What the shop shows, in order. `price` is only the suggested Robux price for when you create it.
Config.Shop = {
	{ key = "DoubleIncome", kind = "pass", emoji = "💰", name = "2x Income", desc = "Double the coins from every worker, forever.", price = 399 },
	{ key = "AutoBonker", kind = "pass", emoji = "🤖", name = "Auto Bonker", desc = "A robot bonks slackers on every floor for you, automatically.", price = 299 },
	{ key = "DoubleBonk", kind = "pass", emoji = "🏏", name = "2x Bonk Coins", desc = "Every bonk pays double.", price = 149 },
	{ key = "VIP", kind = "pass", emoji = "👑", name = "VIP Boss", desc = "+25% income, never fined, gold VIP tag over your head.", price = 499 },
	{ key = "VipDecor", kind = "pass", emoji = "🏆", name = "Golden Statue", desc = "A solid gold statue of your avatar in your penthouse (+5% income).", price = 99 },
	{ key = "SkipFloor", kind = "product", emoji = "⬆️", name = "Skip a Floor", desc = "Unlock your next floor right now (or the penthouse).", price = 99 },
	{ key = "Overtime", kind = "product", emoji = "⚡", name = "Overtime Rush", desc = "x2 output for 10 minutes. Stacks up to 1 hour.", price = 49 },
	{ key = "CoinsSmall", kind = "product", emoji = "💰", name = "Coin Bag", desc = "10 minutes of income (at least 5K).", price = 25 },
	{ key = "CoinsMedium", kind = "product", emoji = "💼", name = "Coin Briefcase", desc = "1 hour of income (at least 50K).", price = 99 },
	{ key = "CoinsLarge", kind = "product", emoji = "🏦", name = "Coin Vault", desc = "6 hours of income (at least 400K).", price = 399 },
	{ key = "CoinsMega", kind = "product", emoji = "👑", name = "Mega Vault", desc = "A whole DAY of income at once (at least 2M). The ultimate boss move.", price = 999 },
}

-- ===== daily login rewards [NEW] =====
-- Claim once per day (UTC). Coming back the next day grows your streak; missing a day starts again at day 1.
-- Reward = the larger of `min` coins or `seconds` of your current income. Day 7 also gives Overtime.
Config.Daily = {
	{ min = 2500, seconds = 900 }, -- 15 min of income
	{ min = 6000, seconds = 1800 }, -- 30 min
	{ min = 12000, seconds = 3600 }, -- 1 hour
	{ min = 25000, seconds = 5400, overtime = 300 }, -- 1.5 hours + 5 min Overtime
	{ min = 50000, seconds = 7200 }, -- 2 hours
	{ min = 100000, seconds = 10800, overtime = 600 }, -- 3 hours + 10 min Overtime
	{ min = 250000, seconds = 21600, overtime = 900 }, -- 6 hours + 15 min Overtime
}

-- ===== playing with friends [NEW] =====
Config.FRIEND_BONUS = 0.10 -- +10% income per friend in the same server
Config.FRIEND_BONUS_MAX = 3 -- counted up to 3 friends (+30%)

-- ===== sounds [NEW]. Swap for Creator Store audio IDs ("rbxassetid://123") when you pick your own =====
Config.Sounds = {
	bonk = "rbxasset://sounds/swordslash.wav",
	coin = "rbxasset://sounds/electronicpingshort.wav",
	whoosh = "rbxasset://sounds/swordlunge.wav",
	click = "rbxasset://sounds/button.wav",
	ding = "rbxasset://sounds/electronicpingshort.wav",
	error = "rbxasset://sounds/clickfast.wav",
	build = "rbxasset://sounds/snap.mp3",
	cash = "rbxasset://sounds/electronicpingshort.wav",
	alarm = "rbxasset://sounds/clickfast.wav",
	gift = "rbxasset://sounds/electronicpingshort.wav",
}

-- ===== imported mesh colours [NEW] =====
-- Imported Blender meshes arrive as MeshParts named after their Blender material (see tools/blender).
-- These are the original game's material colours; Build.placeAsset applies them on import.
Config.MeshMaterials = {
	leather = { "8a4a24", "Leather", 0 },
	velvet = { "1f5f48", "Fabric", 0 },
	boucle = { "ece7df", "Fabric", 0 },
	blackleather = { "141416", "Leather", 0 },
	gold = { "f2c25a", "Foil", 0 },
	brass = { "c9a15a", "Metal", 0 },
	chrome = { "eef1f4", "Metal", 0 },
	walnut = { "5a3822", "Wood", 0 },
	oak = { "a77b52", "Wood", 0 },
	marble = { "f2f0eb", "Marble", 0 },
	blackmarble = { "141416", "Marble", 0 },
	lacquer = { "07070a", "SmoothPlastic", 0 },
	whitelacquer = { "f6f5f1", "SmoothPlastic", 0 },
	fabric = { "5a5e66", "Fabric", 0 },
	paintmint = { "8fd8c0", "SmoothPlastic", 0 },
	paintred = { "a00c14", "SmoothPlastic", 0 },
	paintblue = { "0e1a36", "SmoothPlastic", 0 },
	rubber = { "141414", "Rubber", 0 },
	tint = { "0b0e13", "Glass", 0.2 },
	rock = { "4d4a47", "Slate", 0 },
	sand = { "d8c49a", "Sand", 0 },
	coral = { "f26a5a", "SmoothPlastic", 0 },
	coral2 = { "f2b632", "SmoothPlastic", 0 },
	fish = { "ff8a1c", "SmoothPlastic", 0 },
	fish2 = { "2f9bff", "SmoothPlastic", 0 },
	shark = { "76808a", "SmoothPlastic", 0 },
	keys = { "f5f3ea", "SmoothPlastic", 0 },
	keysblack = { "0a0a0a", "SmoothPlastic", 0 },
	bottle = { "1d5a30", "Glass", 0.3 },
	bottle2 = { "8a4512", "Glass", 0.3 },
	bottle3 = { "d8d8cc", "Glass", 0.3 },
	champagne = { "f2d77a", "Glass", 0.2 },
	stoneplinth = { "232427", "Slate", 0 },
	white = { "f4f4f2", "SmoothPlastic", 0 },
	velvetred = { "6a0a14", "Fabric", 0 },
	wood = { "6e4a2c", "Wood", 0 },
	darkmetal = { "1c1d20", "Metal", 0 },
	led = { "ffe2b8", "Neon", 0 },
	onyx = { "ffa850", "Neon", 0.25 },
	globe = { "fff1d8", "Neon", 0 },
	screen = { "3d7dff", "Neon", 0 },
	amethyst = { "7a3bd0", "Neon", 0.2 },
	glass = { "cfe3ee", "Glass", 0.74 },
	water = { "2f8fc4", "Glass", 0.58 },
	crystal = { "eef5ff", "Glass", 0.62 },
	diamond = { "f6faff", "Glass", 0.28 },
	rug0 = { "8c8c8c", "Fabric", 0 },
	rug1 = { "7a2b1b", "Fabric", 0 },
	rug2 = { "3a2f6b", "Fabric", 0 },
	rug3 = { "c9a15a", "Fabric", 0 },
	d_wood = { "9a6a45", "Wood", 0 },
	d_metal = { "c3cad2", "Metal", 0 },
	d_dark = { "1d2025", "SmoothPlastic", 0 },
	d_partition = { "6c7480", "Fabric", 0 },
	d_light = { "f1f1ee", "SmoothPlastic", 0 },
	d_paper = { "f8fafc", "SmoothPlastic", 0 },
	d_keys = { "3b4049", "SmoothPlastic", 0 },
	d_pad = { "1e293b", "SmoothPlastic", 0 },
	d_plant = { "4a9f52", "Grass", 0 },
	d_pot = { "b4532a", "Slate", 0 },
	d_chrome = { "cfd4da", "Metal", 0 },
	d_seat = { "25292f", "Fabric", 0 },
} :: { [string]: { any } }

-- ===== [NEW] city events =====
-- Fountain: stand on the gold ring to donate 1 coin every 3 s (same for everyone, rich or not).
-- At 100 donations the whole server gets x2 income for 2 minutes plus a coin shower, then it refills for 10 minutes.
Config.Fountain = {
	goal = 100,
	every = 3, -- seconds between donations per player
	price = 1, -- coins per donation
	boost = 2, -- income multiplier
	boostTime = 120,
	recharge = 600, -- seconds after it fills before donations open again
	coinsPerPlayer = 10, -- coin shower size = this x players online
	coinSeconds = 1, -- each caught coin = 1 second of the catcher's own income
	coinMin = 10,
	ringInner = 17, -- studs from the fountain centre
	ringOuter = 24,
}
-- Runaway intern: every 8-12 min one worker in the server wanders off into the city.
Config.Intern = {
	gapMin = 480,
	gapMax = 720,
	away = 180, -- comes back on their own after 3 minutes
	rewardSeconds = 60, -- finder gets 1 minute of their own income...
	rewardMin = 500, -- ...and never less than this
	speed = 9, -- studs/s (players walk 18)
}
-- Daily missions: 3 a day, the same for the whole day. Reward = seconds of income (with a minimum).
Config.Missions = {
	{ key = "bonk", text = "Bonk %d slackers", n = 15, seconds = 600, min = 2000 },
	{ key = "coffee", text = "Give %d coffees", n = 8, seconds = 600, min = 2000 },
	{ key = "choc", text = "Give %d chocolate bars", n = 10, seconds = 600, min = 2000 },
	{ key = "donate", text = "Donate to the fountain %d times", n = 5, seconds = 480, min = 1500 },
	{ key = "intern", text = "Catch a runaway intern", n = 1, seconds = 900, min = 3000 },
	{ key = "hire", text = "Hire %d workers", n = 4, seconds = 600, min = 2000 },
	{ key = "desk", text = "Build %d desks", n = 3, seconds = 480, min = 1500 },
	{ key = "coins", text = "Catch %d coins in a coin shower", n = 5, seconds = 600, min = 2000 },
	{ key = "treat", text = "Give %d treats", n = 15, seconds = 720, min = 2500 },
}
Config.MISSIONS_PER_DAY = 3

-- ===== [NEW] time-based pricing (tuned by simulation, see docs/DESIGN.md) =====
-- unit(f) = coins per second one analyst makes on floor f at the starting salary.
-- Desks and hires cost a number of seconds of that, rising within each floor, so a fresh floor
-- always has something to buy every 30-90 seconds. Floor unlocks cost a bit less than finishing a floor.
Config.Pricing = {
	desk = 80, -- seconds of unit for the 2nd desk on a floor
	deskGrow = 0.175, -- each extra desk costs this much more (grows slightly on higher floors)
	deskGrowFloor = 1.033,
	analyst = 62,
	pioneer = 14700,
	pioneerGrow = 1.35,
	leader = 25000,
	it = 935,
	floor = 155, -- floor f costs unit(f-1) x floor x floorGrow^(f-1)
	floorGrow = 1.558,
	floor2 = 1.43,
	salary = 8.4, -- salary upgrade prices x this
	batFloor = { 0, 2, 4, 6, 8, 10 }, -- each bat costs half the unlock price of this floor
	batShare = 0.5,
	vending = 120, -- seconds of unit for a floor's vending machine
	coffee = 200,
	trayFloor = { 0, 3, 6 }, -- tray upgrades cost the unlock price of this floor
	itCallout = 20,
}
function Config.unit(f: number): number
	return Config.Roles.analyst.out * Config.Floors[f].mult * Config.PACE
end
function Config.deskGrowth(f: number): number
	local P = Config.Pricing
	return 1 + P.deskGrow * P.deskGrowFloor ^ (f - 1)
end
do
	local P = Config.Pricing
	for f = 2, #Config.Floors do
		Config.Floors[f].cost = math.ceil(Config.unit(f - 1) * P.floor * P.floorGrow ^ (f - 2) * (if f == 2 then P.floor2 else 1))
	end
	for i = 2, #Config.Salaries do
		Config.Salaries[i].cost = math.ceil(Config.Salaries[i].cost * P.salary)
	end
	for i, b in ipairs(Config.Bats) do
		local fl = P.batFloor[i]
		b.cost = if fl and fl > 1 then math.ceil(Config.Floors[fl].cost * P.batShare) else 0
	end
end

return Config
