--!strict
-- Small UI kit built from code: one ScreenGui, a modal panel with keyed rows (rows update in place
-- so buttons don't jump under your finger), toasts, confirm/text prompts and an info box.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Sound = require(script.Parent.Parent.Sound)

local Kit = {}

Kit.C = {
	bg = Color3.fromHex("12151b"),
	panel = Color3.fromHex("1b1f27"),
	row = Color3.fromHex("242a34"),
	rowHi = Color3.fromHex("2e3644"),
	text = Color3.fromHex("f3f4f6"),
	muted = Color3.fromHex("9aa3ad"),
	gold = Color3.fromHex("f6c343"),
	good = Color3.fromHex("22c55e"),
	bad = Color3.fromHex("ef4444"),
	blue = Color3.fromHex("3b82f6"),
	off = Color3.fromHex("3a414d"),
}
local C = Kit.C

local gui = Instance.new("ScreenGui")
gui.Name = "OfficeBossUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
Kit.gui = gui

local scale = Instance.new("UIScale")
scale.Parent = gui
local rescaled = Instance.new("BindableEvent")
Kit.Rescaled = rescaled.Event
-- Phones in landscape are short (about 360-430 px), so scale by height but never below 0.8:
-- text stays readable everywhere, and the HUD re-flows itself to fit (see Kit.logical()).
local function rescale()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	scale.Scale = math.clamp(math.min(vp.X / 950, vp.Y / 560), 0.8, 1.3)
	rescaled:Fire()
end

-- screen size in UI units (after scaling)
function Kit.logical(): Vector2
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	return vp / scale.Scale
end
rescale()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

function Kit.corner(p: GuiObject, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = p
end

function Kit.pad(p: GuiObject, n: number)
	local u = Instance.new("UIPadding")
	u.PaddingLeft = UDim.new(0, n)
	u.PaddingRight = UDim.new(0, n)
	u.PaddingTop = UDim.new(0, n)
	u.PaddingBottom = UDim.new(0, n)
	u.Parent = p
end

function Kit.text(parent: Instance, text: string, size: number, color: Color3?, bold: boolean?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	t.TextSize = size
	t.TextColor3 = color or C.text
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextWrapped = true
	t.RichText = false
	t.Text = text
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.Size = UDim2.new(1, 0, 0, size + 4)
	t.Parent = parent
	return t
end

function Kit.button(parent: Instance, text: string, color: Color3?, onClick: (() -> ())?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color or C.gold
	b.Font = Enum.Font.GothamBold
	b.TextSize = 16
	b.TextColor3 = if color == C.gold or color == nil then Color3.fromHex("1b1f27") else C.text
	b.Text = text
	b.Size = UDim2.fromOffset(120, 38)
	b.Parent = parent
	Kit.corner(b, 8)
	if onClick then
		b.Activated:Connect(function()
			Sound.play("click", 1, 0.3)
			onClick()
		end)
	end
	return b
end

-- ===== modal panel =====
export type Row = {
	key: string,
	title: string,
	sub: string?,
	order: number?,
	active: boolean?, -- highlight
	buttons: { { text: string, enabled: boolean, color: Color3?, onClick: () -> () } }?,
	header: boolean?,
}

local panelFrame: Frame
local panelTitle: TextLabel
local panelList: ScrollingFrame
local panelFooter: Frame
local rowCache: { [string]: Frame } = {}
local callbacks: { [TextButton]: () -> () } = setmetatable({}, { __mode = "k" }) :: any
local onClose: (() -> ())? = nil
Kit.openName = nil :: string?

do
	local shade = Instance.new("TextButton")
	shade.Name = "Shade"
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.Size = UDim2.fromScale(1, 1)
	shade.Visible = false
	shade.ZIndex = 20
	shade.Modal = true -- frees the mouse in first-person while a menu is open
	shade.Parent = gui

	panelFrame = Instance.new("Frame")
	panelFrame.Name = "Panel"
	panelFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	panelFrame.Position = UDim2.fromScale(0.5, 0.5)
	panelFrame.Size = UDim2.new(0.92, 0, 0.86, 0)
	panelFrame.BackgroundColor3 = C.panel
	panelFrame.ZIndex = 21
	panelFrame.Visible = false
	panelFrame.Parent = gui
	Kit.corner(panelFrame, 14)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(620, 680)
	lim.Parent = panelFrame
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.gold
	stroke.Transparency = 0.6
	stroke.Thickness = 1.5
	stroke.Parent = panelFrame

	panelTitle = Instance.new("TextLabel")
	panelTitle.BackgroundTransparency = 1
	panelTitle.Font = Enum.Font.GothamBlack
	panelTitle.TextSize = 24
	panelTitle.TextColor3 = C.gold
	panelTitle.TextXAlignment = Enum.TextXAlignment.Left
	panelTitle.Position = UDim2.fromOffset(18, 10)
	panelTitle.Size = UDim2.new(1, -80, 0, 36)
	panelTitle.ZIndex = 22
	panelTitle.Parent = panelFrame

	local close = Kit.button(panelFrame, "✕", C.off, function()
		Kit.close()
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(48, 42)
	close.ZIndex = 22

	panelList = Instance.new("ScrollingFrame")
	panelList.BackgroundTransparency = 1
	panelList.BorderSizePixel = 0
	panelList.Position = UDim2.fromOffset(12, 60)
	panelList.Size = UDim2.new(1, -24, 1, -126)
	panelList.CanvasSize = UDim2.new()
	panelList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panelList.ScrollBarThickness = 6
	panelList.ScrollBarImageColor3 = C.muted
	panelList.ZIndex = 22
	panelList.Parent = panelFrame
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 6)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = panelList

	panelFooter = Instance.new("Frame")
	panelFooter.BackgroundTransparency = 1
	panelFooter.AnchorPoint = Vector2.new(0, 1)
	panelFooter.Position = UDim2.new(0, 12, 1, -10)
	panelFooter.Size = UDim2.new(1, -24, 0, 52)
	panelFooter.ZIndex = 22
	panelFooter.Parent = panelFrame
	local fl = Instance.new("UIListLayout")
	fl.FillDirection = Enum.FillDirection.Horizontal
	fl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	fl.VerticalAlignment = Enum.VerticalAlignment.Center
	fl.Padding = UDim.new(0, 8)
	fl.Parent = panelFooter

	shade.Activated:Connect(function()
		Kit.close()
	end)
	panelFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		shade.Visible = panelFrame.Visible
	end)
end

local function setZ(root: Instance, z: number)
	if root:IsA("GuiObject") then
		root.ZIndex = z
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.ZIndex = z
		end
	end
end

function Kit.open(name: string, title: string, closeCb: (() -> ())?)
	if Kit.openName ~= name then
		for _, r in pairs(rowCache) do
			r:Destroy()
		end
		rowCache = {}
		panelList.CanvasPosition = Vector2.zero
	end
	Kit.openName = name
	panelTitle.Text = title
	panelFrame.Visible = true
	onClose = closeCb
	GuiService.SelectedObject = nil
end

function Kit.close()
	panelFrame.Visible = false
	Kit.openName = nil
	for _, r in pairs(rowCache) do
		r:Destroy()
	end
	rowCache = {}
	for _, c in ipairs(panelFooter:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if onClose then
		local cb = onClose
		onClose = nil
		cb()
	end
end

function Kit.isOpen(): boolean
	return panelFrame.Visible
end

function Kit.footer(buttons: { { text: string, enabled: boolean, color: Color3?, onClick: () -> () } })
	for _, c in ipairs(panelFooter:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for _, b in ipairs(buttons) do
		local btn = Kit.button(panelFooter, b.text, if b.enabled then b.color else C.off, if b.enabled then b.onClick else nil)
		btn.AutomaticSize = Enum.AutomaticSize.X
		btn.Size = UDim2.fromOffset(120, 46)
		btn.TextSize = 17
		local p = Instance.new("UIPadding")
		p.PaddingLeft = UDim.new(0, 12)
		p.PaddingRight = UDim.new(0, 12)
		p.Parent = btn
		setZ(btn, 23)
	end
end

local function buildRow(r: Row): Frame
	local f = Instance.new("Frame")
	f.Name = r.key
	f.BackgroundColor3 = C.row
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.Size = UDim2.new(1, -8, 0, 62)
	Kit.corner(f, 10)
	Kit.pad(f, 10)
	local texts = Instance.new("Frame")
	texts.Name = "Texts"
	texts.BackgroundTransparency = 1
	texts.AutomaticSize = Enum.AutomaticSize.Y
	texts.Size = UDim2.new(1, -170, 0, 20)
	texts.Parent = f
	local tl = Instance.new("UIListLayout")
	tl.Padding = UDim.new(0, 2)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = texts
	local t = Kit.text(texts, "", 19, C.text, true)
	t.Name = "Title"
	t.LayoutOrder = 1
	local s = Kit.text(texts, "", 15, C.muted, false)
	s.Name = "Sub"
	s.LayoutOrder = 2
	local btns = Instance.new("Frame")
	btns.Name = "Buttons"
	btns.BackgroundTransparency = 1
	btns.AnchorPoint = Vector2.new(1, 0.5)
	btns.Position = UDim2.new(1, 0, 0.5, 0)
	btns.Size = UDim2.new(0, 160, 1, 0)
	btns.Parent = f
	local bl = Instance.new("UIListLayout")
	bl.FillDirection = Enum.FillDirection.Vertical
	bl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	bl.VerticalAlignment = Enum.VerticalAlignment.Center
	bl.Padding = UDim.new(0, 6)
	bl.Parent = btns
	f.Parent = panelList
	return f
end

-- Update the panel's rows in place: rows with new keys are created, missing keys removed.
function Kit.rows(rows: { Row })
	local seen: { [string]: boolean } = {}
	for i, r in ipairs(rows) do
		seen[r.key] = true
		local f = rowCache[r.key]
		if not f then
			f = buildRow(r)
			rowCache[r.key] = f
		end
		local frame = f :: Frame
		frame.LayoutOrder = r.order or i
		frame.BackgroundColor3 = if r.header then C.panel elseif r.active then C.rowHi else C.row
		local texts = frame:FindFirstChild("Texts") :: Frame
		local title = texts:FindFirstChild("Title") :: TextLabel
		local sub = texts:FindFirstChild("Sub") :: TextLabel
		title.Text = r.title
		title.TextColor3 = if r.header then C.gold else C.text
		title.TextSize = if r.header then 20 else 19
		sub.Text = r.sub or ""
		sub.Visible = r.sub ~= nil and r.sub ~= ""
		local holder = frame:FindFirstChild("Buttons") :: Frame
		local specs = r.buttons or {}
		local existing = {}
		for _, c in ipairs(holder:GetChildren()) do
			if c:IsA("TextButton") then
				table.insert(existing, c)
			end
		end
		table.sort(existing, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		texts.Size = UDim2.new(1, if #specs > 0 then -170 else 0, 0, 20)
		for bi, spec in ipairs(specs) do
			local b = existing[bi]
			if not b then
				b = Kit.button(holder, "", C.gold, nil)
				b.Size = UDim2.fromOffset(156, 42)
				b.TextSize = 17
				b.TextWrapped = true
				b.TextScaled = false
				b.LayoutOrder = bi
				b.Activated:Connect(function()
					local cb = callbacks[b :: TextButton]
					if cb and (b :: TextButton):GetAttribute("Enabled") then
						Sound.play("click", 1, 0.3)
						cb()
					end
				end)
			end
			local btn = b :: TextButton
			btn.Text = spec.text
			btn:SetAttribute("Enabled", spec.enabled)
			btn.BackgroundColor3 = if spec.enabled then (spec.color or C.gold) else C.off
			btn.TextColor3 = if spec.enabled and (spec.color == nil or spec.color == C.gold) then Color3.fromHex("1b1f27") else C.text
			btn.AutoButtonColor = spec.enabled
			callbacks[btn] = spec.onClick
		end
		for bi = #specs + 1, #existing do
			existing[bi]:Destroy()
		end
		setZ(frame, 23)
	end
	for k, f in pairs(rowCache) do
		if not seen[k] then
			f:Destroy()
			rowCache[k] = nil
		end
	end
end

-- ===== toasts =====
local toastHolder = Instance.new("Frame")
toastHolder.BackgroundTransparency = 1
toastHolder.AnchorPoint = Vector2.new(0.5, 0)
toastHolder.Position = UDim2.new(0.5, 0, 0, 10)
toastHolder.Size = UDim2.new(0.46, 0, 0, 200)
toastHolder.ZIndex = 40
toastHolder.Parent = gui
local tlay = Instance.new("UIListLayout")
tlay.HorizontalAlignment = Enum.HorizontalAlignment.Center
tlay.Padding = UDim.new(0, 6)
tlay.SortOrder = Enum.SortOrder.LayoutOrder
tlay.Parent = toastHolder
local toastN = 0

function Kit.toast(text: string, bad: boolean?)
	toastN += 1
	local f = Instance.new("TextLabel")
	f.LayoutOrder = toastN
	f.AutomaticSize = Enum.AutomaticSize.XY
	f.Size = UDim2.fromOffset(0, 0)
	f.BackgroundColor3 = if bad then Color3.fromHex("3b1418") else C.bg
	f.BackgroundTransparency = 0.08
	f.Font = Enum.Font.GothamBold
	f.TextSize = 17
	f.TextColor3 = if bad then Color3.fromHex("ffb4b4") else C.text
	f.Text = text
	f.TextWrapped = true
	f.ZIndex = 41
	Kit.corner(f, 10)
	Kit.pad(f, 10)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(460, 200)
	lim.Parent = f
	f.Parent = toastHolder
	if bad then
		Sound.play("error", 1, 0.3)
	end
	local kids = {}
	for _, c in ipairs(toastHolder:GetChildren()) do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	if #kids > 3 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end
	task.delay(3.2, function()
		if f.Parent then
			TweenService:Create(f, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.wait(0.45)
			f:Destroy()
		end
	end)
end

-- ===== confirm / input / info dialogs =====
local dialog: Frame? = nil

local function closeDialog()
	if dialog then
		dialog:Destroy()
		dialog = nil
	end
end

function Kit.ask(text: string, okText: string, onOk: (string?) -> (), input: string?, placeholder: string?)
	closeDialog()
	local shade = Instance.new("Frame")
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.4
	shade.Size = UDim2.fromScale(1, 1)
	shade.ZIndex = 50
	shade.Active = true
	shade.Parent = gui
	dialog = shade
	local modal = Instance.new("TextButton")
	modal.Text = ""
	modal.BackgroundTransparency = 1
	modal.Size = UDim2.fromScale(1, 1)
	modal.Modal = true -- frees the mouse in first-person
	modal.AutoButtonColor = false
	modal.Parent = shade
	local box = Instance.new("Frame")
	box.Name = "Box"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.new(0.86, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = C.panel
	box.Parent = shade
	Kit.corner(box, 14)
	Kit.pad(box, 18)
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(440, 600)
	lim.Parent = box
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 12)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = box
	local t = Kit.text(box, text, 18, C.text, false)
	t.LayoutOrder = 1
	local tb: TextBox? = nil
	if input ~= nil then
		local b = Instance.new("TextBox")
		b.LayoutOrder = 2
		b.Size = UDim2.new(1, 0, 0, 40)
		b.BackgroundColor3 = C.row
		b.TextColor3 = C.text
		b.PlaceholderText = placeholder or ""
		b.Font = Enum.Font.Gotham
		b.TextSize = 17
		b.Text = input
		b.ClearTextOnFocus = false
		b.Parent = box
		Kit.corner(b, 8)
		tb = b
	end
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.LayoutOrder = 3
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 46)
	row.Parent = box
	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Horizontal
	rl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rl.Padding = UDim.new(0, 8)
	rl.Parent = row
	local cancel = Kit.button(row, "Cancel", C.off, closeDialog)
	cancel.Size = UDim2.fromOffset(130, 46)
	if okText ~= "" then
		local ok = Kit.button(row, okText, C.gold, function()
			local v = if tb then tb.Text else nil
			closeDialog()
			onOk(v)
		end)
		ok.AutomaticSize = Enum.AutomaticSize.X
		ok.Size = UDim2.fromOffset(130, 46)
		local p = Instance.new("UIPadding")
		p.PaddingLeft = UDim.new(0, 14)
		p.PaddingRight = UDim.new(0, 14)
		p.Parent = ok
	end
	setZ(shade, 51)
end

function Kit.info(text: string, okText: string?)
	Kit.ask(text, "", function() end)
	if dialog then
		local box = dialog:FindFirstChild("Box")
		local row = box and box:FindFirstChild("Row")
		local cancel = row and row:FindFirstChildWhichIsA("TextButton")
		if cancel then
			cancel.Text = okText or "Got it"
			cancel.BackgroundColor3 = C.gold
			cancel.TextColor3 = Color3.fromHex("1b1f27")
		end
	end
end

return Kit
