--!strict
-- Look of the world through the day: blends lighting "keyframes" (night, dawn, morning, noon, golden
-- hour, dusk), adds atmosphere haze, colour grading, bloom and sun rays, and makes windows glow at night.
-- Purely visual and local; the server never sees any of this.

local Lighting = game:GetService("Lighting")

local Atmosphere = {}

local function C(h: string): Color3
	return Color3.fromHex(h)
end

type Key = {
	h: number,
	amb: Color3, out: Color3, bright: number, exp: number, shift: Color3,
	atm: Color3, decay: Color3, dens: number, haze: number, glare: number,
	tint: Color3, sat: number, con: number, bloom: number, env: number,
}

local NIGHT: Key = { h = 0, amb = C("3a4566"), out = C("5a6c98"), bright = 1.6, exp = 0.2, shift = C("9fb4ff"),
	atm = C("1b2340"), decay = C("10182c"), dens = 0.3, haze = 1.1, glare = 0,
	tint = C("dfe6ff"), sat = 0.12, con = 0.14, bloom = 0.55, env = 0.7 }

local KEYS: { Key } = {
	NIGHT,
	{ h = 5.6, amb = C("3c3a52"), out = C("5f5a78"), bright = 1.6, exp = 0.15, shift = C("ffb88a"),
		atm = C("6a5a7a"), decay = C("3a3150"), dens = 0.32, haze = 1.6, glare = 0.2,
		tint = C("f4e8ff"), sat = 0.12, con = 0.12, bloom = 0.5, env = 0.8 },
	{ h = 6.6, amb = C("6e5c58"), out = C("a3846e"), bright = 2.2, exp = 0.15, shift = C("ffc29a"),
		atm = C("ffc59a"), decay = C("b36b5a"), dens = 0.32, haze = 1.9, glare = 0.6,
		tint = C("fff0e0"), sat = 0.14, con = 0.1, bloom = 0.6, env = 0.9 },
	{ h = 8.5, amb = C("8a8f99"), out = C("a7b0bf"), bright = 2.7, exp = 0, shift = C("fff1dd"),
		atm = C("c7d8ea"), decay = C("6c87a8"), dens = 0.27, haze = 1.0, glare = 0.3,
		tint = C("ffffff"), sat = 0.16, con = 0.08, bloom = 0.35, env = 1 },
	{ h = 12.5, amb = C("8f949c"), out = C("b3bcc8"), bright = 3.0, exp = -0.05, shift = C("ffffff"),
		atm = C("d2e2f2"), decay = C("7792b5"), dens = 0.25, haze = 0.8, glare = 0.2,
		tint = C("ffffff"), sat = 0.18, con = 0.08, bloom = 0.3, env = 1 },
	{ h = 16.8, amb = C("8f8478"), out = C("b8a48c"), bright = 2.7, exp = 0.03, shift = C("ffd8a8"),
		atm = C("f6d2a6"), decay = C("b88462"), dens = 0.28, haze = 1.4, glare = 0.5,
		tint = C("fff3e4"), sat = 0.2, con = 0.1, bloom = 0.45, env = 1 },
	{ h = 18.3, amb = C("7a5e5a"), out = C("a8786a"), bright = 2.2, exp = 0.15, shift = C("ff9e6a"),
		atm = C("ffad7a"), decay = C("a8505a"), dens = 0.32, haze = 2.0, glare = 0.9,
		tint = C("ffe9de"), sat = 0.22, con = 0.12, bloom = 0.5, env = 0.9 },
	{ h = 19.6, amb = C("4c4660"), out = C("6e6488"), bright = 1.6, exp = 0.15, shift = C("c99aff"),
		atm = C("8a6a9a"), decay = C("3a2f5a"), dens = 0.33, haze = 1.8, glare = 0.3,
		tint = C("f0e6ff"), sat = 0.16, con = 0.12, bloom = 0.55, env = 0.8 },
	{ h = 21, amb = NIGHT.amb, out = NIGHT.out, bright = NIGHT.bright, exp = NIGHT.exp, shift = NIGHT.shift,
		atm = NIGHT.atm, decay = NIGHT.decay, dens = NIGHT.dens, haze = NIGHT.haze, glare = NIGHT.glare,
		tint = NIGHT.tint, sat = NIGHT.sat, con = NIGHT.con, bloom = NIGHT.bloom, env = NIGHT.env },
}
table.insert(KEYS, (table.clone(NIGHT) :: any))
KEYS[#KEYS].h = 24

local atm: Atmosphere
local cc: ColorCorrectionEffect
local bloom: BloomEffect
local rays: SunRaysEffect

local function ensure<T>(class: string, name: string): T
	local e = Lighting:FindFirstChild(name)
	if not e then
		e = Instance.new(class)
		e.Name = name
		e.Parent = Lighting
	end
	return e :: any
end

function Atmosphere.init()
	pcall(function()
		Lighting.Technology = Enum.Technology.Future
	end)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.EnvironmentSpecularScale = 1
	atm = ensure("Atmosphere", "OBT_Atmosphere")
	atm.Offset = 0.1
	cc = ensure("ColorCorrectionEffect", "OBT_Grade")
	bloom = ensure("BloomEffect", "OBT_Bloom")
	bloom.Threshold = 0.92
	bloom.Size = 30
	rays = ensure("SunRaysEffect", "OBT_Rays")
	rays.Intensity = 0.06
	rays.Spread = 0.6
end

-- [NEW] low graphics (phones by default): no glowing windows, no bloom or sun rays
local low = false

local function lerpKey(a: Key, b: Key, t: number)
	local function c(x: Color3, y: Color3): Color3
		return x:Lerp(y, t)
	end
	local function n(x: number, y: number): number
		return x + (y - x) * t
	end
	Lighting.Ambient = c(a.amb, b.amb)
	Lighting.OutdoorAmbient = c(a.out, b.out)
	Lighting.Brightness = n(a.bright, b.bright)
	Lighting.ExposureCompensation = n(a.exp, b.exp)
	Lighting.ColorShift_Top = c(a.shift, b.shift)
	Lighting.EnvironmentDiffuseScale = n(a.env, b.env)
	atm.Color = c(a.atm, b.atm)
	atm.Decay = c(a.decay, b.decay)
	atm.Density = n(a.dens, b.dens)
	atm.Haze = n(a.haze, b.haze)
	atm.Glare = n(a.glare, b.glare)
	cc.TintColor = c(a.tint, b.tint)
	cc.Saturation = n(a.sat, b.sat)
	cc.Contrast = n(a.con, b.con)
	bloom.Intensity = if low then 0 else n(a.bloom, b.bloom)
end

-- ===== glowing windows =====
-- The server tags window panes with the attribute Win=true and Lit=true/false. At night lit panes turn into
-- warm glowing panels (with bloom this reads as a city at night). Panes close to the camera stay glass,
-- so you can still look out of your own office.
type Saved = { color: Color3, mat: Enum.Material, tr: number }
local panes: { [BasePart]: Saved } = {}
local list: { BasePart } = {} -- same panes as an array, so we can work through them a few at a time
local glowing: { [BasePart]: boolean } = {}
local WARM = { C("ffd9a0"), C("ffe7c2"), C("fff3dc"), C("cfe3ff") }

local function track(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("Win") and not panes[d] then
		panes[d] = { color = d.Color, mat = d.Material, tr = d.Transparency }
		table.insert(list, d)
		d.AncestryChanged:Connect(function(_, parent)
			if not parent then
				panes[d] = nil
				glowing[d] = nil
			end
		end)
	end
end

local function watch(root: Instance)
	for _, d in ipairs(root:GetDescendants()) do
		track(d)
	end
	root.DescendantAdded:Connect(track)
end

function Atmosphere.watchWindows()
	for _, name in ipairs({ "Plots", "City" }) do
		task.spawn(function()
			watch(workspace:WaitForChild(name))
		end)
	end
end

-- Thousands of panes used to switch in one frame at every dusk and dawn, which caused a bright flash and a
-- stutter. Now only a small batch is checked each tick, so night fades in across the city over a few seconds.
local cursor = 0
local function updatePanes(night: boolean, budget: number)
	local cam = workspace.CurrentCamera
	local cpos = if cam then cam.CFrame.Position else Vector3.zero
	local n = #list
	for _ = 1, math.min(budget, n) do
		cursor += 1
		if cursor > n then
			cursor = 1
		end
		local p = list[cursor]
		local saved = panes[p]
		if not saved then
			-- destroyed: swap-remove
			list[cursor] = list[n]
			list[n] = nil
			n -= 1
			cursor -= 1
			if n == 0 then
				return
			end
			continue
		end
		local off = p.Position - cpos
		local sameFloor = math.abs(off.Y) < 9 and Vector3.new(off.X, 0, off.Z).Magnitude < 110
		local glow = not low and night and p:GetAttribute("Lit") == true and not (sameFloor and p:GetAttribute("GlowColor") == nil)
		if glowing[p] ~= glow then
			glowing[p] = glow
			if glow then
				local i = (math.floor(p.Position.X * 7 + p.Position.Y * 3 + p.Position.Z) % #WARM) + 1
				local gc = p:GetAttribute("GlowColor")
				p.Material = Enum.Material.Neon
				p.Color = if typeof(gc) == "Color3" then gc else WARM[i]
				p.Transparency = 0.25
			else
				p.Material = saved.mat
				p.Color = saved.color
				p.Transparency = saved.tr
			end
		end
	end
end

function Atmosphere.setLow(on: boolean)
	low = on
	if rays then
		rays.Enabled = not on
	end
	if bloom then
		bloom.Enabled = not on
	end
	-- shadows always stay on: without them Future lighting floods every indoor room with sunlight
	Lighting.GlobalShadows = true
end

local acc = 0
-- clock: hours 0..24
function Atmosphere.update(dt: number, clock: number)
	acc += dt
	if acc < 0.2 then
		return
	end
	acc = 0
	Lighting.ClockTime = clock
	for i = 1, #KEYS - 1 do
		local a, b = KEYS[i], KEYS[i + 1]
		if clock >= a.h and clock <= b.h then
			local t = (clock - a.h) / math.max(b.h - a.h, 0.001)
			t = t * t * (3 - 2 * t)
			lerpKey(a, b, t)
			break
		end
	end
	updatePanes(clock < 5.8 or clock > 19.2, if low then 150 else 90)
end

return Atmosphere
