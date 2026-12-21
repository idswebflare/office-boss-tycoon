--!strict
-- Always-on HUD: coins, income, day/clock, current floor + stress, overtime, and the menu buttons.

local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local DayCycle = require(Shared.DayCycle)

local Store = require(script.Parent.Parent.Store)
local Kit = require(script.Parent.Kit)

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
local otL: TextLabel
local dailyB: TextButton

function Hud.build(openPanel: (string) -> ())
	local gui = Kit.gui
	local card = Instance.new("Frame")
	card.Name = "Stats"
	card.BackgroundColor3 = C.bg
	card.BackgroundTransparency = 0.15
	card.Position = UDim2.fromOffset(12, 12)
	card.Size = UDim2.fromOffset(260, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Parent = gui
	Kit.corner(card, 12)
	Kit.pad(card, 10)
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 2)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = card
	coinsL = Kit.text(card, "🪙 0", 26, C.gold, true)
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
	dailyB.Size = UDim2.new(1, 0, 0, 30)
	dailyB.TextSize = 14
	dailyB.Visible = false

	local menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.BackgroundTransparency = 1
	menu.AnchorPoint = Vector2.new(1, 0)
	menu.Position = UDim2.new(1, -12, 0, 12)
	menu.Size = UDim2.fromOffset(64, 480)
	menu.Parent = gui
	local ml = Instance.new("UIListLayout")
	ml.Padding = UDim.new(0, 8)
	ml.HorizontalAlignment = Enum.HorizontalAlignment.Right
	ml.Parent = menu
	for _, b in ipairs({
		{ "💎", "Shop", "shop" },
		{ "🧾", "Payroll", "payroll" },
		{ "💵", "Upgrades", "upgrades" },
		{ "🛗", "Floors", "floors" },
		{ "👑", "Penthouse", "penthouse" },
		{ "🏆", "Ranks", "ranks" },
		{ "⚙️", "Settings", "settings" },
	}) do
		local bt = Kit.button(menu, b[1], C.bg, function()
			openPanel(b[3])
		end)
		bt.Size = UDim2.fromOffset(60, 54)
		bt.TextSize = 24
		bt.BackgroundTransparency = 0.15
		local cap = Instance.new("TextLabel")
		cap.BackgroundTransparency = 1
		cap.AnchorPoint = Vector2.new(0.5, 1)
		cap.Position = UDim2.new(0.5, 0, 1, -2)
		cap.Size = UDim2.new(1, 0, 0, 12)
		cap.Font = Enum.Font.GothamBold
		cap.TextSize = 10
		cap.TextColor3 = C.muted
		cap.Text = b[2]
		cap.Parent = bt
		local pad = Instance.new("UIPadding")
		pad.PaddingBottom = UDim.new(0, 12)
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
	coinsL.Text = "🪙 " .. Format.num(Store.coins())
	cpsL.Text = "+" .. Format.num(x.cps or 0) .. "/s" .. (if x.passes and x.passes.double then "  💎x2" else "")
		.. (if (x.friends or 0) > 0 then string.format("  👥+%d%%", math.floor(x.friends * Config.FRIEND_BONUS * 100)) else "")
	dailyB.Visible = x.daily ~= nil and x.daily.can == true
	local tm = (S.tm + math.min(os.clock() - Store.recvAt, 1) / Config.DAY) % 1
	local night = DayCycle.isNight(tm)
	dayL.Text = string.format("Day %d · %s %s", S.day, Format.clock(DayCycle.clock(tm) / 24), if night then "🌙" else "☀️")
	local loc = x.loc
	if loc.kind == "floor" then
		floorL.Text = string.format("Floor %d · %s · stress %d%%", loc.level, Config.Floors[loc.level].name, math.floor(S.fl[loc.level].st))
		floorL.TextColor3 = if S.fl[loc.level].st >= 86 then C.bad else C.text
	elseif loc.kind == "ph" then
		floorL.Text = "👑 Penthouse"
		floorL.TextColor3 = C.gold
	else
		floorL.Text = "Lobby · take the elevator 🛗"
		floorL.TextColor3 = C.muted
	end
	otL.Text = if S.ot > 0 then string.format("⚡ Overtime x2 · %ds", math.ceil(S.ot)) else ""
	otL.Visible = S.ot > 0
end

return Hud
