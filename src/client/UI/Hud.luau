--!strict
-- Always-on HUD: coins, income, day/clock, current floor + stress, overtime, and the menu buttons.

local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Format = require(Shared.Format)
local DayCycle = require(Shared.DayCycle)

local Players = game:GetService("Players")
local Store = require(script.Parent.Parent.Store)
local Kit = require(script.Parent.Kit)
local Sound = require(script.Parent.Parent.Sound)

local C = Kit.C
local Hud = {}
local StarterGui = game:GetService("StarterGui")

-- Photo mode: hide our UI and Roblox's own buttons until the next tap
function Hud.photoMode()
	Kit.gui.Enabled = false
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	task.wait(0.6)
	local conn: RBXScriptConnection? = nil
	conn = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.Escape then
			Kit.gui.Enabled = true
			pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true)
			end)
			if conn then
				conn:Disconnect()
			end
		end
	end)
end

local coinsL: TextLabel
local cpsL: TextLabel
local dayL: TextLabel
local floorL: TextLabel
local boostL: TextLabel
local badge: Frame
local missB: TextButton
local cityState = game:GetService("ReplicatedStorage"):WaitForChild("CityState", 30)
local otL: TextLabel
local dailyB: TextButton

function Hud.build(openPanel: (string) -> ())
	local gui = Kit.gui
	local card = Instance.new("Frame")
	card.Name = "Stats"
	card.BackgroundColor3 = C.bg
	card.BackgroundTransparency = 0.15
	card.Position = UDim2.fromOffset(12, 12)
	card.Size = UDim2.fromOffset(250, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Parent = gui
	Kit.corner(card, 12)
	Kit.pad(card, 10)
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 2)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = card
	coinsL = Kit.text(card, "💰 0", 26, C.gold, true)
	-- tapping your coins opens the shop
	local tap = Instance.new("TextButton")
	tap.Name = "OpenShop"
	tap.Text = ""
	tap.BackgroundTransparency = 1
	tap.Size = UDim2.fromScale(1, 1)
	tap.ZIndex = 5
	tap.Parent = coinsL
	tap.Activated:Connect(function()
		openPanel("shop")
	end)
	coinsL.Font = Enum.Font.GothamBlack
	coinsL.LayoutOrder = 1
	cpsL = Kit.text(card, "+0/s", 15, C.good, true)
	cpsL.LayoutOrder = 2
	dayL = Kit.text(card, "Day 1 · 07:12", 14, C.muted, false)
	dayL.LayoutOrder = 3
	floorL = Kit.text(card, "", 14, C.text, false)
	floorL.LayoutOrder = 4
	otL = Kit.text(card, "", 14, Color3.fromHex("ffd84d"), true)
	otL.LayoutOrder = 5
	dailyB = Kit.button(card, "🎁 Daily reward ready!", C.gold, function()
		openPanel("daily")
	end)
	dailyB.LayoutOrder = 6
	dailyB.Size = UDim2.new(1, 0, 0, 36)
	dailyB.TextSize = 15
	dailyB.Visible = false
	boostL = Kit.text(card, "", 14, Color3.fromHex("ffd84d"), true)
	boostL.LayoutOrder = 5
	missB = Kit.button(card, "🎯 Mission reward ready!", C.gold, function()
		openPanel("missions")
	end)
	missB.LayoutOrder = 7
	missB.Size = UDim2.new(1, 0, 0, 36)
	missB.TextSize = 15
	missB.Visible = false

	-- [CHANGED] the menu tucks away behind one button. Tap it to pop the grid out to its left;
	-- it tucks itself away again after you pick something (or tap it again).
	-- The icon is drawn with frames: symbol characters like the "hamburger" don't exist in phone fonts.
	local TweenService = game:GetService("TweenService")
	local toggle = Kit.button(gui, "", C.bg, nil)
	toggle.Name = "MenuToggle"
	toggle.AnchorPoint = Vector2.new(1, 0)
	toggle.Position = UDim2.new(1, -12, 0, 12)
	toggle.Size = UDim2.fromOffset(62, 62)
	toggle.TextSize = 28
	toggle.BackgroundTransparency = 0.15
	local bars: { Frame } = {}
	for i = 1, 3 do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. i
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.fromOffset(26, 4)
		bar.Position = UDim2.new(0.5, 0, 0, 13 + (i - 1) * 8)
		bar.BackgroundColor3 = C.text
		bar.BorderSizePixel = 0
		bar.Parent = toggle
		Kit.corner(bar, 2)
		bars[i] = bar
	end
	do
		local cap = Instance.new("TextLabel")
		cap.Name = "Cap"
		cap.BackgroundTransparency = 1
		cap.AnchorPoint = Vector2.new(0.5, 1)
		cap.Position = UDim2.new(0.5, 0, 1, -2)
		cap.Size = UDim2.new(1, 0, 0, 13)
		cap.Font = Enum.Font.GothamBold
		cap.TextSize = 11
		cap.TextColor3 = C.muted
		cap.Text = "Menu"
		cap.Parent = toggle
		local pad = Instance.new("UIPadding")
		pad.PaddingBottom = UDim.new(0, 14)
		pad.Parent = toggle
	end
	-- little red dot when something is waiting (daily reward, mission reward)
	badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(1, -6, 0, 6)
	badge.Size = UDim2.fromOffset(16, 16)
	badge.BackgroundColor3 = Color3.fromHex("ef4444")
	badge.Visible = false
	badge.ZIndex = 3
	badge.Parent = toggle
	Kit.corner(badge, 8)

	local menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.BackgroundTransparency = 1
	menu.AnchorPoint = Vector2.new(1, 0)
	local OPEN_POS = UDim2.new(1, -12 - 70, 0, 12)
	menu.Position = OPEN_POS + UDim2.fromOffset(24, 0)
	menu.Visible = false
	menu.Parent = gui
	-- a grid that becomes 2 columns on short screens, so it never reaches the jump button
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(62, 62)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.FillDirection = Enum.FillDirection.Vertical
	grid.StartCorner = Enum.StartCorner.TopRight
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = menu
	local function layoutMenu()
		local n = 8
		local size = Kit.logical()
		local reserve = if UserInputService.TouchEnabled then 175 else 30
		local rows = math.clamp(math.floor((size.Y - 12 - reserve + 8) / 70), 2, n)
		local cols = math.ceil(n / rows)
		grid.FillDirectionMaxCells = rows
		menu.Size = UDim2.fromOffset(cols * 70, math.min(rows, n) * 70)
	end
	layoutMenu()
	Kit.Rescaled:Connect(layoutMenu)

	local open = false
	local function setMenu(on: boolean)
		open = on
		-- hamburger <-> X
		bars[2].Visible = not on
		bars[1].Rotation = if on then 45 else 0
		bars[3].Rotation = if on then -45 else 0
		bars[1].Position = UDim2.new(0.5, 0, 0, if on then 21 else 13)
		bars[3].Position = UDim2.new(0.5, 0, 0, if on then 21 else 29)
		local cap = toggle:FindFirstChild("Cap") :: TextLabel?
		if cap then
			cap.Text = if on then "Close" else "Menu"
		end
		if on then
			menu.Visible = true
			menu.Position = OPEN_POS + UDim2.fromOffset(24, 0)
			TweenService:Create(menu, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = OPEN_POS }):Play()
		else
			menu.Visible = false
		end
	end
	toggle.Activated:Connect(function()
		Sound.play("click", 1, 0.3)
		setMenu(not open)
	end)

	for _, b in ipairs({
		{ "💎", "Shop", "shop" },
		{ "🧾", "Payroll", "payroll" },
		{ "💵", "Upgrades", "upgrades" },
		{ "🏢", "Floors", "floors" },
		{ "👑", "Penthouse", "penthouse" },
		{ "🎯", "Missions", "missions" },
		{ "🏆", "Ranks", "ranks" },
		{ "⚙️", "Settings", "settings" },
	}) do
		local bt = Kit.button(menu, b[1], C.bg, function()
			setMenu(false)
			openPanel(b[3])
		end)
		bt.LayoutOrder = #menu:GetChildren()
		bt.TextSize = 26
		bt.BackgroundTransparency = 0.15
		local cap = Instance.new("TextLabel")
		cap.BackgroundTransparency = 1
		cap.AnchorPoint = Vector2.new(0.5, 1)
		cap.Position = UDim2.new(0.5, 0, 1, -2)
		cap.Size = UDim2.new(1, 0, 0, 13)
		cap.Font = Enum.Font.GothamBold
		cap.TextSize = 11
		cap.TextColor3 = C.muted
		cap.Text = b[2]
		cap.Parent = bt
		local pad = Instance.new("UIPadding")
		pad.PaddingBottom = UDim.new(0, 14)
		pad.Parent = bt
	end

	-- keyboard shortcuts (in first-person the mouse is locked, so menus need keys on PC)
	local keys = {
		[Enum.KeyCode.P] = "payroll",
		[Enum.KeyCode.U] = "upgrades",
		[Enum.KeyCode.L] = "floors",
		[Enum.KeyCode.H] = "penthouse",
		[Enum.KeyCode.K] = "ranks",
		[Enum.KeyCode.M] = "settings",
		[Enum.KeyCode.B] = "shop",
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local name = keys[input.KeyCode]
		if name then
			if Kit.isOpen() and Kit.openName == name then
				Kit.close()
			else
				openPanel(name)
			end
		end
	end)
	if UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled then
		local hint = Kit.text(card, "E use · Click bonk · B shop · P payroll · U upgrades · L lift · H penthouse · M menu", 12, C.muted, false)
		hint.LayoutOrder = 9
	end

	local fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.Size = UDim2.new(1, 0, 1, 80)
	fade.Position = UDim2.fromOffset(0, -60)
	fade.ZIndex = 60
	fade.Visible = false
	fade.Parent = gui
	return fade
end

function Hud.update()
	local S = Store.S
	local x = Store.x
	if not S or not x then
		return
	end
	coinsL.Text = "💰 " .. Format.num(Store.coins())
	cpsL.Text = "+" .. Format.num(x.cps or 0) .. "/s" .. (if x.passes and x.passes.double then "  💎x2" else "")
		.. (if (x.friends or 0) > 0 then string.format("  👥+%d%%", math.floor(x.friends * Config.FRIEND_BONUS * 100)) else "")
	dailyB.Visible = x.daily ~= nil and x.daily.can == true
	local tm = (S.tm + math.min(os.clock() - Store.recvAt, 1) / Config.DAY) % 1
	local night = DayCycle.isNight(tm)
	dayL.Text = string.format("Day %d · %s %s", S.day, Format.clock(DayCycle.clock(tm) / 24), if night then "🌙" else "☀️")
	local loc = x.loc
	if loc.kind == "floor" and loc.host ~= Players.LocalPlayer.UserId then
		floorL.Text = string.format("👀 Visiting %s · Floor %d (view only)", (Store.vx and Store.vx.name) or "a friend", loc.level)
		floorL.TextColor3 = C.gold
	elseif loc.kind == "floor" then
		floorL.Text = string.format("Floor %d · %s · stress %d%%", loc.level, Config.Floors[loc.level].name, math.floor(S.fl[loc.level].st))
		floorL.TextColor3 = if S.fl[loc.level].st >= 86 then C.bad else C.text
	elseif loc.kind == "ph" then
		floorL.Text = "👑 Penthouse"
		floorL.TextColor3 = C.gold
	else
		floorL.Text = "👉 Follow the gold arrows to the ⬆️ elevator"
		floorL.TextColor3 = C.gold
	end
	otL.Text = if S.ot > 0 then string.format("⚡ Overtime x2 · %ds", math.ceil(S.ot)) else ""
	otL.Visible = S.ot > 0
	-- [NEW] fountain boost banner + missions ready
	local bu = if cityState then (cityState:GetAttribute("BoostUntil") or 0) :: number else 0
	local left = bu - workspace:GetServerTimeNow()
	boostL.Visible = left > 0
	if left > 0 then
		boostL.Text = string.format("⛲ Fountain boost x%d · %d:%02d", Config.Fountain.boost, math.ceil(left) // 60, math.ceil(left) % 60)
	end
	local ready = false
	if S.mis and S.mis.day > 0 then
		for k, idx in ipairs(Economy.missionsFor(Players.LocalPlayer.UserId, S.mis.day)) do
			if not S.mis.c[k] and S.mis.p[k] >= Config.Missions[idx].n then
				ready = true
			end
		end
	end
	missB.Visible = ready
	badge.Visible = ready or (x.daily ~= nil and x.daily.can == true)
end

return Hud
