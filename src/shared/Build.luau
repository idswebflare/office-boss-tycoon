--!strict
-- Tiny helpers for building placeholder geometry from Parts, plus the asset swap:
-- if ReplicatedStorage.Assets has a Model with the requested name (an imported Blender mesh),
-- it is used instead of the primitive version, scaled to fit the same box.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(script.Parent.Config)

local Build = {}

export type PartProps = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	Reflectance: number?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	CastShadow: boolean?,
	Parent: Instance?,
}

function Build.part(p: PartProps): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Name = p.Name or "Part"
	if p.Shape then
		part.Shape = p.Shape
	end
	part.Size = p.Size
	part.CFrame = p.CFrame
	part.Color = p.Color or Color3.new(0.8, 0.8, 0.8)
	part.Material = p.Material or Enum.Material.SmoothPlastic
	part.Transparency = p.Transparency or 0
	part.Reflectance = p.Reflectance or 0
	part.CanCollide = if p.CanCollide == nil then true else p.CanCollide
	part.CastShadow = if p.CastShadow == nil then true else p.CastShadow
	if not part.CanCollide then
		part.CanQuery = false
		part.CanTouch = false
	end
	part.Parent = p.Parent
	return part
end

function Build.model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function Build.hex(h: string): Color3
	return Color3.fromHex(h)
end

-- Imported meshes live in ReplicatedStorage.Assets (see README: "Importing the Blender models").
function Build.asset(name: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("Assets")
	if not folder then
		return nil
	end
	local src = folder:FindFirstChild(name)
	if src and src:IsA("Model") then
		return src:Clone()
	end
	return nil
end

-- Clone an asset, scale it to fit inside `box` (studs) and stand it on `cf` (bottom centre).
-- Returns nil if the asset is not in the place yet, so callers can fall back to primitives.
function Build.placeAsset(name: string, cf: CFrame, box: Vector3, parent: Instance): Model?
	local m = Build.asset(name)
	if not m then
		return nil
	end
	local _, size = m:GetBoundingBox()
	local k = math.min(box.X / math.max(size.X, 0.01), box.Y / math.max(size.Y, 0.01), box.Z / math.max(size.Z, 0.01))
	if k > 0 and math.abs(k - 1) > 0.01 then
		m:ScaleTo(m:GetScale() * k)
	end
	m:PivotTo(cf)
	local bbCF, bbSize = m:GetBoundingBox()
	local target = cf:PointToWorldSpace(Vector3.new(0, bbSize.Y / 2, 0))
	m:PivotTo(CFrame.new(target - bbCF.Position) * m:GetPivot())
	local spinner: Model? = nil
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			-- names look like "gold", "gold.001" or "spin_gold": strip prefix/suffix to find the colour
			local motion, rest = string.match(d.Name, "^(%a+)_(.+)$")
			local key = string.gsub(if motion == "spin" or motion == "bob" or motion == "swim" then rest else d.Name, "%.%d+$", "")
			local spec = Config.MeshMaterials[key]
			if spec then
				for _, c in ipairs(d:GetChildren()) do
					if c:IsA("SurfaceAppearance") then
						c:Destroy()
					end
				end
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
				d.Color = Color3.fromHex(spec[1])
				d.Material = (Enum.Material :: any)[spec[2]]
				d.Transparency = spec[3]
			end
			if motion == "spin" then
				if not spinner then
					spinner = Instance.new("Model")
					spinner.Name = "Spinner"
					spinner.Parent = m
				end
				d.Parent = spinner
			end
		end
	end
	m.Parent = parent
	return m
end

function Build.label(parent: BasePart, face: Enum.NormalId, text: string, color: Color3?, bg: Color3?, ppu: number?): TextLabel
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppu or 40
	g.LightInfluence = 0
	g.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	t.BackgroundTransparency = if bg then 0 else 1
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.Text = text
	t.Parent = g
	return t
end

return Build
