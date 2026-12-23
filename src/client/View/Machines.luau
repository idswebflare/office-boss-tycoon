--!strict
-- [NEW] Detailed snack vending machine and espresso machine (+ grinder), built from Parts.
-- Every builder takes a base CFrame at the bottom-centre of the machine with its front facing -Z
-- (the Roblox "Front" face), so the office can stand them anywhere and turn them to face the room.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Build = require(Shared.Build)

local Machines = {}

local CHROME = Color3.fromHex("c9ced4")
local DARK = Color3.fromHex("1d2126")

-- footprint of each machine (studs), used for the "for sale" outline
Machines.VENDING_SIZE = Vector3.new(4.2, 7.4, 2.8)
Machines.COFFEE_SIZE = Vector3.new(5.4, 2.7, 1.9) -- espresso machine + grinder side by side
Machines.COFFEE_CENTER_X = 0.75 -- outline centre, relative to the espresso machine

local function mk(parent: Instance, base: CFrame)
	return function(name: string, size: Vector3, off: CFrame, color: Color3, mat: Enum.Material?, extra: { [string]: any }?): Part
		local p = Build.part({
			Name = name,
			Size = size,
			CFrame = base * off,
			Color = color,
			Material = mat or Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = parent,
		})
		if extra then
			for k, v in pairs(extra) do
				(p :: any)[k] = v
			end
		end
		return p
	end
end

local function text(part: BasePart, face: Enum.NormalId, s: string, color: Color3, font: Enum.Font?, ppu: number?): TextLabel
	local t = Build.label(part, face, s, color, nil, ppu or 60)
	if font then
		t.Font = font
	end
	return t
end

local CYL_Y = CFrame.Angles(0, 0, math.rad(90)) -- cylinder standing upright
local CYL_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinder facing forward

-- ===== snack vending machine =====
function Machines.vending(parent: Instance, base: CFrame): Model
	local m = Build.model("VendingMachine", parent)
	local P = mk(m, base)
	local W, H, D = Machines.VENDING_SIZE.X, Machines.VENDING_SIZE.Y, Machines.VENDING_SIZE.Z
	local front = -D / 2

	-- cabinet + feet (the cabinet itself blocks players)
	local body = P("Cabinet", Vector3.new(W, H - 0.3, D - 0.1), CFrame.new(0, 0.3 + (H - 0.3) / 2, 0.05), Color3.fromHex("23282e"), Enum.Material.Metal)
	body.CanCollide = true
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P("Foot", Vector3.new(0.4, 0.3, 0.4), CFrame.new(sx * (W / 2 - 0.35), 0.15, sz * (D / 2 - 0.35)), DARK, Enum.Material.Metal)
		end
	end
	-- side trim in brand red
	for _, sx in ipairs({ -1, 1 }) do
		P("Trim", Vector3.new(0.06, H - 0.6, 0.5), CFrame.new(sx * (W / 2 + 0.02), H / 2 + 0.1, front + 0.3), Color3.fromHex("d62828"))
	end

	-- lit header
	local header = P("Header", Vector3.new(W - 0.2, 0.85, 0.12), CFrame.new(0, H - 0.6, front - 0.02), Color3.fromHex("d62828"))
	text(header, Enum.NormalId.Front, "SNACKS", Color3.new(1, 1, 1), Enum.Font.GothamBlack, 80)
	local hl = Instance.new("SurfaceLight")
	hl.Face = Enum.NormalId.Front
	hl.Range = 6
	hl.Brightness = 0.8
	hl.Color = Color3.fromHex("ffd0d0")
	hl.Parent = header

	-- display window: lit back wall, wire shelves, snacks, glass
	local wx, wy, ww, wh = -0.55, 3.85, 2.9, 4.8
	local back = P("Backlight", Vector3.new(ww, wh, 0.1), CFrame.new(wx, wy, D / 2 - 0.45), Color3.fromHex("eef3f7"))
	local pl = Instance.new("PointLight")
	pl.Range = 7
	pl.Brightness = 0.9
	pl.Color = Color3.fromHex("eaf4ff")
	pl.Shadows = false
	pl.Parent = back
	P("LightStrip", Vector3.new(ww - 0.1, 0.08, 0.08), CFrame.new(wx, wy + wh / 2 - 0.12, front + 0.25), Color3.fromHex("f4fbff"), Enum.Material.Neon)
	P("Divider", Vector3.new(0.1, wh, D - 0.4), CFrame.new(wx + ww / 2 + 0.05, wy, 0), DARK, Enum.Material.Metal)

	local snackColors = { "f2b705", "e63946", "2a9d8f", "3a86ff", "8338ec", "fb8500", "6a994e", "ff006e" }
	local rows = { "A", "B", "C", "D", "E" }
	for k = 0, 4 do
		local y = wy - wh / 2 + 0.35 + k * 0.96
		P("Shelf", Vector3.new(ww - 0.05, 0.05, D - 0.65), CFrame.new(wx, y, -0.05), Color3.fromHex("9aa1a8"), Enum.Material.Metal)
		local tag = P("PriceTags", Vector3.new(ww - 0.05, 0.13, 0.03), CFrame.new(wx, y - 0.05, front + 0.33), Color3.fromHex("f5f5f5"))
		local r = rows[5 - k]
		text(tag, Enum.NormalId.Front, string.format("%s1      %s2      %s3      %s4", r, r, r, r), Color3.fromHex("222222"), Enum.Font.GothamBold, 120)
		for c = 0, 3 do
			local x = wx - 1.05 + c * 0.7
			local col = Color3.fromHex(snackColors[(k * 3 + c) % #snackColors + 1])
			local kind = (k + c) % 3
			-- two in a row on the spiral, front one slightly forward
			for depth = 0, 1 do
				local z = front + 0.6 + depth * 0.55
				if kind == 0 then -- crisp packet
					P("Snack", Vector3.new(0.52, 0.72, 0.2), CFrame.new(x, y + 0.4, z) * CFrame.Angles(math.rad(-6), 0, 0), col)
				elseif kind == 1 then -- chocolate bar
					local bar = P("Snack", Vector3.new(0.5, 0.3, 0.14), CFrame.new(x, y + 0.18, z), Color3.fromHex("5a3220"))
					local _ = bar
					P("Wrapper", Vector3.new(0.52, 0.12, 0.15), CFrame.new(x, y + 0.2, z - 0.005), col)
				else -- drink can
					P("Can", Vector3.new(0.55, 0.3, 0.3), CFrame.new(x, y + 0.3, z) * CYL_Y, col, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
				end
			end
			-- spiral coil hint
			P("Coil", Vector3.new(0.9, 0.06, 0.06), CFrame.new(x, y + 0.06, front + 0.85) * CFrame.Angles(0, math.rad(90), 0), Color3.fromHex("b8bec4"), Enum.Material.Metal)
		end
	end
	P("Glass", Vector3.new(ww, wh, 0.06), CFrame.new(wx, wy, front - 0.01), Color3.fromHex("d6ecff"), Enum.Material.Glass,
		{ Transparency = 0.6, Reflectance = 0.15, CastShadow = false })

	-- control column: screen, keypad, coin slot, card reader, coin return
	local cx = wx + ww / 2 + 0.55
	P("Panel", Vector3.new(1.0, wh, 0.1), CFrame.new(cx, wy, front - 0.005), Color3.fromHex("2e343b"), Enum.Material.Metal)
	local scr = P("Screen", Vector3.new(0.8, 0.38, 0.04), CFrame.new(cx, wy + 1.7, front - 0.07), Color3.fromHex("07130b"))
	text(scr, Enum.NormalId.Front, "SELECT ITEM", Color3.fromHex("39ff7a"), Enum.Font.Code, 120)
	local pad = P("Keypad", Vector3.new(0.78, 1.05, 0.04), CFrame.new(cx, wy + 0.85, front - 0.07), Color3.fromHex("cfd4d9"), Enum.Material.Metal)
	local kt = text(pad, Enum.NormalId.Front, "A  B  C\nD  E  1\n2  3  4\n✓  0  ✕", Color3.fromHex("1d2126"), Enum.Font.GothamBold, 120)
	kt.TextScaled = true
	P("CoinSlot", Vector3.new(0.1, 0.32, 0.04), CFrame.new(cx - 0.2, wy - 0.05, front - 0.07), Color3.fromHex("9aa1a8"), Enum.Material.Metal)
	local card = P("CardReader", Vector3.new(0.42, 0.32, 0.08), CFrame.new(cx + 0.15, wy - 0.55, front - 0.09), DARK)
	text(card, Enum.NormalId.Front, "💳 TAP", Color3.fromHex("9fd3ff"), Enum.Font.GothamBold, 120)
	P("CoinReturn", Vector3.new(0.45, 0.32, 0.1), CFrame.new(cx, wy - 1.4, front - 0.06), Color3.fromHex("111316"), Enum.Material.Metal)

	-- pickup bin
	local flap = P("PickupFlap", Vector3.new(ww, 0.7, 0.08), CFrame.new(wx, 0.85, front - 0.02), Color3.fromHex("14171b"), Enum.Material.Metal)
	text(flap, Enum.NormalId.Front, "PUSH", Color3.fromHex("8a929b"), Enum.Font.GothamBold, 40)
	return m
end

-- ===== espresso machine + grinder (stands on a counter) =====
function Machines.coffee(parent: Instance, base: CFrame): Model
	local m = Build.model("CoffeeMachine", parent)
	local P = mk(m, base)
	local W, D = 3.2, Machines.COFFEE_SIZE.Z
	local front = -D / 2
	local steel = Enum.Material.Metal

	-- stainless body: top block, side legs and back plate, open in the middle for cups
	P("Top", Vector3.new(W, 1.2, D), CFrame.new(0, 1.6, 0), CHROME, steel, { Reflectance = 0.25 })
	for _, sx in ipairs({ -1, 1 }) do
		P("Side", Vector3.new(0.25, 1.0, D), CFrame.new(sx * (W / 2 - 0.125), 0.5, 0), CHROME, steel, { Reflectance = 0.25 })
	end
	P("BackPlate", Vector3.new(W - 0.5, 1.0, 0.2), CFrame.new(0, 0.5, D / 2 - 0.1), Color3.fromHex("8f969d"), steel)

	-- front control band with screen, buttons and a pressure gauge
	local band = P("Band", Vector3.new(W - 0.2, 0.55, 0.05), CFrame.new(-0.25, 1.85, front - 0.02), Color3.fromHex("1b1e22"))
	text(band, Enum.NormalId.Front, "☕ READY · 93°C", Color3.fromHex("9fd3ff"), Enum.Font.Code, 90)
	for i = 0, 2 do
		P("Button", Vector3.new(0.14, 0.14, 0.05), CFrame.new(-1.1 + i * 0.25, 1.4, front - 0.03), Color3.fromHex(if i == 0 then "22c55e" else "e5e7eb"), Enum.Material.Neon)
	end
	P("Gauge", Vector3.new(0.06, 0.48, 0.48), CFrame.new(W / 2 - 0.42, 1.85, front - 0.05) * CYL_Z, Color3.fromHex("f4f4f4"), Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder })
	P("GaugeRim", Vector3.new(0.05, 0.54, 0.54), CFrame.new(W / 2 - 0.42, 1.85, front - 0.03) * CYL_Z, CHROME, steel, { Shape = Enum.PartType.Cylinder })
	P("Needle", Vector3.new(0.03, 0.18, 0.02), CFrame.new(W / 2 - 0.42, 1.88, front - 0.09) * CFrame.Angles(0, 0, math.rad(-35)), Color3.fromHex("e11d48"))

	-- two group heads with portafilters
	for _, gx in ipairs({ -0.65, 0.65 }) do
		P("GroupHead", Vector3.new(0.3, 0.6, 0.6), CFrame.new(gx, 0.88, front + 0.5) * CYL_Y, CHROME, steel, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 })
		P("Basket", Vector3.new(0.22, 0.52, 0.52), CFrame.new(gx, 0.65, front + 0.5) * CYL_Y, Color3.fromHex("a7adb3"), steel, { Shape = Enum.PartType.Cylinder })
		P("Handle", Vector3.new(0.16, 0.16, 0.85), CFrame.new(gx, 0.62, front - 0.12) * CFrame.Angles(math.rad(-8), 0, 0), Color3.fromHex("111111"))
	end
	-- drip tray with a cup and saucer under the left group
	P("DripTray", Vector3.new(W - 0.5, 0.14, 1.0), CFrame.new(0, 0.07, front + 0.5), Color3.fromHex("2a2d31"), steel)
	P("Saucer", Vector3.new(0.04, 0.6, 0.6), CFrame.new(-0.65, 0.16, front + 0.5) * CYL_Y, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	P("Cup", Vector3.new(0.36, 0.36, 0.36), CFrame.new(-0.65, 0.36, front + 0.5) * CYL_Y, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	P("Coffee", Vector3.new(0.02, 0.3, 0.3), CFrame.new(-0.65, 0.53, front + 0.5) * CYL_Y, Color3.fromHex("3b2414"), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })

	-- steam wand
	P("SteamWand", Vector3.new(0.06, 0.9, 0.06), CFrame.new(W / 2 + 0.08, 0.75, front + 0.35) * CFrame.Angles(0, 0, math.rad(12)), CHROME, steel)
	P("SteamKnob", Vector3.new(0.22, 0.22, 0.22), CFrame.new(W / 2 - 0.05, 1.35, front - 0.02), Color3.fromHex("111111"), Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Ball })

	-- cup warmer on top
	P("Rail", Vector3.new(W - 0.3, 0.08, D - 0.3), CFrame.new(0, 2.24, 0), CHROME, steel)
	for i = 0, 3 do
		P("WarmCup", Vector3.new(0.3, 0.32, 0.32), CFrame.new(-0.9 + i * 0.6, 2.43, 0.1) * CYL_Y, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic,
			{ Shape = Enum.PartType.Cylinder })
	end

	-- grinder with a bean hopper
	local gx = W / 2 + 0.85
	P("GrinderBase", Vector3.new(0.9, 1.05, 1.0), CFrame.new(gx, 0.52, 0.2), DARK, steel)
	P("GrinderSpout", Vector3.new(0.3, 0.2, 0.3), CFrame.new(gx, 0.75, -0.4), Color3.fromHex("444a51"), steel)
	P("Hopper", Vector3.new(0.95, 0.75, 0.75), CFrame.new(gx, 1.55, 0.2) * CYL_Y, Color3.fromHex("6b4226"), Enum.Material.Glass,
		{ Shape = Enum.PartType.Cylinder, Transparency = 0.25 })
	P("HopperLid", Vector3.new(0.12, 0.8, 0.8), CFrame.new(gx, 2.08, 0.2) * CYL_Y, Color3.fromHex("111111"), Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder })
	return m
end

return Machines
