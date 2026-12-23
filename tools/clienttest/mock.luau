-- Minimal Roblox API mock so client view code can actually run under the luau CLI.
local M = {}
local errors = {}
M.errors = errors

-- ===== Vector3 =====
local V3 = {}
V3.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
	if k == "Unit" then local m = math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z); if m == 0 then return v end return V3.new(v.X/m, v.Y/m, v.Z/m) end
	return V3[k]
end
function V3.new(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, __t = "Vector3" }, V3) end
V3.__add = function(a, b) return V3.new(a.X+b.X, a.Y+b.Y, a.Z+b.Z) end
V3.__sub = function(a, b) return V3.new(a.X-b.X, a.Y-b.Y, a.Z-b.Z) end
V3.__unm = function(a) return V3.new(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
	if type(a) == "number" then return V3.new(b.X*a, b.Y*a, b.Z*a) end
	if type(b) == "number" then return V3.new(a.X*b, a.Y*b, a.Z*b) end
	return V3.new(a.X*b.X, a.Y*b.Y, a.Z*b.Z)
end
V3.__div = function(a, b) if type(b) == "number" then return V3.new(a.X/b, a.Y/b, a.Z/b) end return V3.new(a.X/b.X, a.Y/b.Y, a.Z/b.Z) end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__tostring = function(a) return string.format("(%g,%g,%g)", a.X, a.Y, a.Z) end
function V3.Dot(a, b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
function V3.Cross(a, b) return V3.new(a.Y*b.Z-a.Z*b.Y, a.Z*b.X-a.X*b.Z, a.X*b.Y-a.Y*b.X) end
function V3.Lerp(a, b, t) return a + (b - a) * t end
function V3.Max(a, b) return V3.new(math.max(a.X,b.X), math.max(a.Y,b.Y), math.max(a.Z,b.Z)) end
function V3.Min(a, b) return V3.new(math.min(a.X,b.X), math.min(a.Y,b.Y), math.min(a.Z,b.Z)) end
function V3.Abs(a) return V3.new(math.abs(a.X), math.abs(a.Y), math.abs(a.Z)) end
function V3.FuzzyEq(a, b, e) return (a-b).Magnitude <= (e or 1e-5) end
V3.zero = V3.new(0,0,0); V3.one = V3.new(1,1,1)
V3.xAxis = V3.new(1,0,0); V3.yAxis = V3.new(0,1,0); V3.zAxis = V3.new(0,0,1)
M.Vector3 = V3

local V2 = {}
V2.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y) end return V2[k] end
function V2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0, __t = "Vector2" }, V2) end
V2.__add = function(a,b) return V2.new(a.X+b.X,a.Y+b.Y) end
V2.__sub = function(a,b) return V2.new(a.X-b.X,a.Y-b.Y) end
V2.__mul = function(a,b) if type(b)=="number" then return V2.new(a.X*b,a.Y*b) end if type(a)=="number" then return V2.new(b.X*a,b.Y*a) end return V2.new(a.X*b.X,a.Y*b.Y) end
V2.__div = function(a,b) if type(b)=="number" then return V2.new(a.X/b,a.Y/b) end return V2.new(a.X/b.X,a.Y/b.Y) end
V2.zero = V2.new(0,0)
M.Vector2 = V2

-- ===== CFrame (rotation matrix rows r00..r22 + position) =====
local CF = {}
local function mkcf(x,y,z, r00,r01,r02,r10,r11,r12,r20,r21,r22)
	return setmetatable({ x=x,y=y,z=z, r00=r00,r01=r01,r02=r02,r10=r10,r11=r11,r12=r12,r20=r20,r21=r21,r22=r22, __t="CFrame" }, CF)
end
CF.__index = function(c, k)
	if k == "Position" or k == "p" then return V3.new(c.x,c.y,c.z) end
	if k == "X" then return c.x end if k == "Y" then return c.y end if k == "Z" then return c.z end
	if k == "LookVector" then return V3.new(-c.r02,-c.r12,-c.r22) end
	if k == "RightVector" then return V3.new(c.r00,c.r10,c.r20) end
	if k == "UpVector" then return V3.new(c.r01,c.r11,c.r21) end
	if k == "Rotation" then return mkcf(0,0,0,c.r00,c.r01,c.r02,c.r10,c.r11,c.r12,c.r20,c.r21,c.r22) end
	return CF[k]
end
function CF.new(a, b, c, ...)
	if a == nil then return mkcf(0,0,0,1,0,0,0,1,0,0,0,1) end
	if type(a) == "table" then
		if b then -- new(pos, lookAt)
			return CF.lookAt(a, b)
		end
		return mkcf(a.X,a.Y,a.Z,1,0,0,0,1,0,0,0,1)
	end
	local r = {...}
	if #r == 9 then return mkcf(a,b,c,table.unpack(r)) end
	return mkcf(a,b,c,1,0,0,0,1,0,0,0,1)
end
function CF.fromMatrix(pos, rx, ry, rz)
	rz = rz or rx:Cross(ry)
	return mkcf(pos.X,pos.Y,pos.Z, rx.X,ry.X,rz.X, rx.Y,ry.Y,rz.Y, rx.Z,ry.Z,rz.Z)
end
function CF.lookAt(at, target, up)
	up = up or V3.new(0,1,0)
	local f = (target - at)
	if f.Magnitude < 1e-9 then return CF.new(at) end
	f = f.Unit
	local r = f:Cross(up)
	if r.Magnitude < 1e-6 then r = V3.new(1,0,0) end
	r = r.Unit
	local u = r:Cross(f)
	return CF.fromMatrix(at, r, u, -f)
end
local function rotX(a) local c,s=math.cos(a),math.sin(a) return mkcf(0,0,0,1,0,0,0,c,-s,0,s,c) end
local function rotY(a) local c,s=math.cos(a),math.sin(a) return mkcf(0,0,0,c,0,s,0,1,0,-s,0,c) end
local function rotZ(a) local c,s=math.cos(a),math.sin(a) return mkcf(0,0,0,c,-s,0,s,c,0,0,0,1) end
function CF.Angles(x, y, z) return rotX(x or 0) * rotY(y or 0) * rotZ(z or 0) end
CF.fromEulerAnglesXYZ = CF.Angles
function CF.fromEulerAnglesYXZ(x, y, z) return rotY(y) * rotX(x) * rotZ(z) end
function CF.fromAxisAngle(axis, a) return CF.Angles(0, a, 0) end
CF.__mul = function(a, b)
	if getmetatable(b) == V3 then
		return V3.new(a.r00*b.X+a.r01*b.Y+a.r02*b.Z+a.x, a.r10*b.X+a.r11*b.Y+a.r12*b.Z+a.y, a.r20*b.X+a.r21*b.Y+a.r22*b.Z+a.z)
	end
	return mkcf(
		a.r00*b.x+a.r01*b.y+a.r02*b.z+a.x, a.r10*b.x+a.r11*b.y+a.r12*b.z+a.y, a.r20*b.x+a.r21*b.y+a.r22*b.z+a.z,
		a.r00*b.r00+a.r01*b.r10+a.r02*b.r20, a.r00*b.r01+a.r01*b.r11+a.r02*b.r21, a.r00*b.r02+a.r01*b.r12+a.r02*b.r22,
		a.r10*b.r00+a.r11*b.r10+a.r12*b.r20, a.r10*b.r01+a.r11*b.r11+a.r12*b.r21, a.r10*b.r02+a.r11*b.r12+a.r12*b.r22,
		a.r20*b.r00+a.r21*b.r10+a.r22*b.r20, a.r20*b.r01+a.r21*b.r11+a.r22*b.r21, a.r20*b.r02+a.r21*b.r12+a.r22*b.r22)
end
CF.__add = function(a, v) return mkcf(a.x+v.X,a.y+v.Y,a.z+v.Z,a.r00,a.r01,a.r02,a.r10,a.r11,a.r12,a.r20,a.r21,a.r22) end
CF.__sub = function(a, v) return mkcf(a.x-v.X,a.y-v.Y,a.z-v.Z,a.r00,a.r01,a.r02,a.r10,a.r11,a.r12,a.r20,a.r21,a.r22) end
function CF.Inverse(a)
	local x,y,z = a.x,a.y,a.z
	return mkcf(-(a.r00*x+a.r10*y+a.r20*z), -(a.r01*x+a.r11*y+a.r21*z), -(a.r02*x+a.r12*y+a.r22*z),
		a.r00,a.r10,a.r20,a.r01,a.r11,a.r21,a.r02,a.r12,a.r22)
end
function CF.PointToWorldSpace(a, v) return a * v end
function CF.VectorToWorldSpace(a, v) return a.Rotation * v end
function CF.PointToObjectSpace(a, v) return a:Inverse() * v end
function CF.VectorToObjectSpace(a, v) return a:Inverse().Rotation * v end
function CF.ToWorldSpace(a, b) return a * b end
function CF.ToObjectSpace(a, b) return a:Inverse() * b end
function CF.Lerp(a, b, t) local p = a.Position:Lerp(b.Position, t); return (t < 0.5 and a or b).Rotation + p end
function CF.GetComponents(a) return a.x,a.y,a.z,a.r00,a.r01,a.r02,a.r10,a.r11,a.r12,a.r20,a.r21,a.r22 end
function CF.ToEulerAnglesYXZ(a) return 0, math.atan2(a.r02, a.r22), 0 end
function CF.ToOrientation(a) return 0, math.atan2(a.r02, a.r22), 0 end
CF.identity = CF.new()
M.CFrame = CF

-- ===== Color3, UDim, etc =====
local C3 = {}
C3.__index = C3
function C3.new(r,g,b) return setmetatable({ R=r or 0, G=g or 0, B=b or 0, __t="Color3" }, C3) end
function C3.fromRGB(r,g,b) return C3.new((r or 0)/255,(g or 0)/255,(b or 0)/255) end
function C3.fromHex(h)
	assert(type(h) == "string", "fromHex expects string")
	h = h:gsub("#","")
	assert(#h == 6, "bad hex " .. h)
	return C3.fromRGB(tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16))
end
function C3.fromHSV(h,s,v) return C3.new(v,v,v) end
function C3.Lerp(a,b,t) return C3.new(a.R+(b.R-a.R)*t, a.G+(b.G-a.G)*t, a.B+(b.B-a.B)*t) end
function C3.ToHSV(c) return 0,0,math.max(c.R,c.G,c.B) end
function C3.ToHex(c) return "ffffff" end
M.Color3 = C3

local UD = {}
UD.__index = UD
function UD.new(s,o) return setmetatable({ Scale=s or 0, Offset=o or 0, __t="UDim" }, UD) end
M.UDim = UD
local UD2 = {}
UD2.__index = UD2
function UD2.new(xs,xo,ys,yo) return setmetatable({ X=UD.new(xs,xo), Y=UD.new(ys,yo), __t="UDim2" }, UD2) end
function UD2.fromScale(x,y) return UD2.new(x,0,y,0) end
function UD2.fromOffset(x,y) return UD2.new(0,x,0,y) end
UD2.__add = function(a,b) return UD2.new(a.X.Scale+b.X.Scale,a.X.Offset+b.X.Offset,a.Y.Scale+b.Y.Scale,a.Y.Offset+b.Y.Offset) end
function UD2.Lerp(a,b,t) return b end
M.UDim2 = UD2

local function generic(name)
	return setmetatable({}, { __index = function(_, k) return function(...) return { __t = name } end end })
end
M.NumberSequence = { new = function(...) return { __t = "NumberSequence" } end }
M.ColorSequence = { new = function(...) return { __t = "ColorSequence" } end }
M.NumberRange = { new = function(a,b) return { Min = a, Max = b or a, __t = "NumberRange" } end }
M.TweenInfo = { new = function(...) return { __t = "TweenInfo" } end }
M.Rect = { new = function(...) return { __t = "Rect" } end }
M.PhysicalProperties = { new = function(...) return { __t = "PhysicalProperties" } end }
M.Random = { new = function(seed) local r = { s = (seed or 1) % 2147483647 }
	function r:NextInteger(a,b) self.s = (self.s*48271)%2147483647; return a + self.s % (b-a+1) end
	function r:NextNumber(a,b) self.s = (self.s*48271)%2147483647; local f = self.s/2147483647; if a then return a+(b-a)*f end return f end
	return r end }
M.NumberSequenceKeypoint = { new = function(...) return {} end }
M.ColorSequenceKeypoint = { new = function(...) return {} end }
M.DateTime = { now = function() return { UnixTimestamp = os.time() } end }

-- Enum: Enum.X.Y -> token. Known categories are checked against the real item names.
local VALID = {
	Material = "Plastic SmoothPlastic Neon Wood WoodPlanks Marble Slate Concrete Granite Brick Pebble Cobblestone CorrodedMetal DiamondPlate Foil Metal Grass Sand Fabric Ice Glass ForceField Air Water Rock Glacier Snow Sandstone Mud Basalt Ground CrackedLava Asphalt LeafyGrass Salt Limestone Pavement Cardboard Carpet CeramicTiles ClayRoofTiles RoofShingles Leather Plaster Rubber",
	Font = "Legacy Arial ArialBold SourceSans SourceSansBold SourceSansLight SourceSansItalic SourceSansSemibold Bodoni Garamond Cartoon Code Highway SciFi Arcade Fantasy Antique Gotham GothamMedium GothamBold GothamBlack GothamSemibold AmaticSC Bangers Creepster DenkOne Fondamento FredokaOne GrenzeGotisch IndieFlower JosefinSans Jura Kalam LuckiestGuy Merriweather Michroma Nunito Oswald PatrickHand PermanentMarker Roboto RobotoCondensed RobotoMono Sarpanch SpecialElite TitilliumWeb Ubuntu BuilderSans BuilderSansMedium BuilderSansBold BuilderSansExtraBold Montserrat",
	PartType = "Ball Block Cylinder Wedge CornerWedge",
	NormalId = "Top Bottom Back Front Right Left",
}
local validSets = {}
for k, v in pairs(VALID) do validSets[k] = {}; for w in v:gmatch("%S+") do validSets[k][w] = true end end
local enumCache = {}
M.Enum = setmetatable({}, { __index = function(_, cat)
	enumCache[cat] = enumCache[cat] or setmetatable({}, { __index = function(t, item)
		if validSets[cat] and not validSets[cat][item] then error(item .. " is not a valid member of Enum." .. cat, 2) end
		local tok = setmetatable({ Name = item, EnumType = cat, Value = 0, __t = "EnumItem" }, { __tostring = function() return "Enum." .. cat .. "." .. item end })
		rawset(t, item, tok)
		return tok
	end })
	return enumCache[cat]
end })

-- ===== signals =====
local Signal = {}
Signal.__index = Signal
function Signal.new() return setmetatable({ cbs = {} }, Signal) end
function Signal:Connect(fn) table.insert(self.cbs, fn); return { Disconnect = function() end, Connected = true } end
Signal.connect = Signal.Connect
function Signal:Once(fn) return self:Connect(fn) end
function Signal:Wait() return nil end
function Signal:Fire(...) for _, f in ipairs(self.cbs) do f(...) end end
M.Signal = Signal

-- ===== Instances =====
local EVENTS = { Triggered=1, Activated=1, MouseButton1Click=1, Changed=1, AncestryChanged=1, DescendantAdded=1, ChildAdded=1, ChildRemoved=1,
	Touched=1, TouchEnded=1, Heartbeat=1, RenderStepped=1, Stepped=1, InputBegan=1, InputEnded=1, InputChanged=1, OnClientEvent=1, OnServerEvent=1,
	PlayerAdded=1, PlayerRemoving=1, CharacterAdded=1, Died=1, Completed=1, FocusLost=1, MouseEnter=1, MouseLeave=1, PromptShown=1, PromptHidden=1,
	TouchTap=1, Event=1, DescendantRemoving=1, Destroying=1, PreRender=1, TextChanged=1, Ended=1, Played=1, Loaded=1, Equipped=1, Unequipped=1,
	PromptProductPurchaseFinished=1, PromptGamePassPurchaseFinished=1, LastInputTypeChanged=1, MouseButton1Down=1, MouseButton1Up=1, TouchLongPress=1,
	JumpRequest=1, StateChanged=1, Running=1, CameraTypeChanged=1 }

local Inst = {}
local allInstances = 0
local function isA(self, cls)
	local c = rawget(self, "ClassName")
	if c == cls or cls == "Instance" then return true end
	local parts = { Part=1, MeshPart=1, WedgePart=1, TrussPart=1, UnionOperation=1, CornerWedgePart=1, SpawnLocation=1, Seat=1 }
	if cls == "BasePart" and parts[c] then return true end
	if cls == "GuiObject" and (c:find("Frame") or c:find("Text") or c:find("Image") or c == "ViewportFrame") then return true end
	if cls == "GuiBase2d" and (c:find("Gui") or c:find("Frame") or c:find("Text") or c:find("Image")) then return true end
	if cls == "LayerCollector" and c:find("Gui") then return true end
	if cls == "Light" and c:find("Light") then return true end
	if cls == "PVInstance" and (parts[c] or c == "Model") then return true end
	if cls == "LuaSourceContainer" and c:find("Script") then return true end
	if cls == "ValueBase" and c:find("Value") then return true end
	if cls == "PostEffect" and c:find("Effect") then return true end
	return false
end

local function newInstance(cls, name)
	allInstances += 1
	local self = { ClassName = cls, Name = name or cls, __children = {}, __attrs = {}, __props = {}, __sigs = {}, __t = "Instance" }
	if cls == "Part" or cls == "MeshPart" or cls == "WedgePart" or cls == "SpawnLocation" or cls == "Seat" then
		self.__props.Size = V3.new(4,1,2); self.__props.CFrame = CF.new(); self.__props.Transparency = 0
		self.__props.Color = C3.new(0.6,0.6,0.6); self.__props.Anchored = false; self.__props.CanCollide = true; self.__props.AssemblyLinearVelocity = V3.new(0,0,0)
	end
	return setmetatable(self, Inst)
end

Inst.__index = function(self, k)
	local p = rawget(self, "__props")
	if p[k] ~= nil then return p[k] end
	if Inst[k] then return Inst[k] end
	if EVENTS[k] then
		local s = self.__sigs[k]; if not s then s = Signal.new(); self.__sigs[k] = s end
		return s
	end
	if k == "Parent" then return nil end
	if k == "Position" then local cf = p.CFrame; if cf then return cf.Position end end
	if k == "Orientation" then return V3.new(0,0,0) end
	if k == "AbsoluteSize" or k == "ViewportSize" or k == "AbsolutePosition" then return V2.new(1280, 720) end
	if k == "PrimaryPart" then return nil end
	-- child lookup by name
	for _, c in ipairs(rawget(self, "__children")) do
		if c.Name == k then return c end
	end
	return nil
end
Inst.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "__props").Parent
		if old == v then return end
		if old then
			local ch = old.__children
			for i, c in ipairs(ch) do if c == self then table.remove(ch, i) break end end
		end
		rawget(self, "__props").Parent = v
		if v then
			assert(type(v) == "table" and v.__children, "Parent must be an Instance, got " .. tostring(v))
			table.insert(v.__children, self)
			local s = rawget(v, "__sigs").ChildAdded; if s then s:Fire(self) end
			-- DescendantAdded up the tree
			local a = v
			while a do
				local d = rawget(a, "__sigs").DescendantAdded; if d then d:Fire(self) end
				a = rawget(a, "__props").Parent
			end
		end
		local s = rawget(self, "__sigs").AncestryChanged; if s then s:Fire(self, v) end
		return
	end
	if EVENTS[k] then error("cannot assign to event " .. k, 2) end
	-- light type checks for common mistakes
	if (k == "Size" and isA(self, "BasePart")) or k == "CFrame" or k == "Position" then
		if k == "CFrame" and type(v) == "table" and v.__t ~= "CFrame" then error("CFrame expected for " .. k, 2) end
		if k == "Size" and type(v) == "table" and v.__t ~= "Vector3" then error("Vector3 expected for Size", 2) end
		if k == "Position" and isA(self, "BasePart") then
			local cf = rawget(self, "__props").CFrame or CF.new()
			rawget(self, "__props").CFrame = cf.Rotation + v
			return
		end
	end
	if (k == "Color" or k == "Color3" or k == "TextColor3" or k == "BackgroundColor3") and isA(self, "BasePart") == false and type(v) ~= "table" then
		if k ~= "Color" then error("Color3 expected for " .. k, 2) end
	end
	if (k == "Text") and type(v) ~= "string" then error("Text must be a string, got " .. type(v), 2) end
	if k == "Material" and type(v) ~= "table" then error("Material must be an Enum", 2) end
	rawget(self, "__props")[k] = v
end
Inst.__tostring = function(self) return self.Name end

function Inst.IsA(self, cls) return isA(self, cls) end
function Inst.FindFirstChild(self, name, recursive)
	for _, c in ipairs(self.__children) do if c.Name == name then return c end end
	if recursive then for _, c in ipairs(self.__children) do local f = c:FindFirstChild(name, true); if f then return f end end end
	return nil
end
function Inst.WaitForChild(self, name)
	local c = self:FindFirstChild(name)
	if c then return c end
	c = newInstance("Folder", name); c.Parent = self
	return c
end
function Inst.FindFirstChildOfClass(self, cls) for _, c in ipairs(self.__children) do if c.ClassName == cls then return c end end return nil end
function Inst.FindFirstChildWhichIsA(self, cls) for _, c in ipairs(self.__children) do if isA(c, cls) then return c end end return nil end
function Inst.FindFirstAncestor(self, name) local p = self.Parent while p do if p.Name == name then return p end p = p.Parent end return nil end
function Inst.FindFirstAncestorOfClass(self, cls) local p = self.Parent while p do if p.ClassName == cls then return p end p = p.Parent end return nil end
function Inst.FindFirstAncestorWhichIsA(self, cls) local p = self.Parent while p do if isA(p, cls) then return p end p = p.Parent end return nil end
function Inst.IsDescendantOf(self, a) local p = self.Parent while p do if p == a then return true end p = p.Parent end return false end
function Inst.GetChildren(self) return table.clone(self.__children) end
function Inst.GetDescendants(self)
	local out = {}
	local function rec(x) for _, c in ipairs(x.__children) do table.insert(out, c); rec(c) end end
	rec(self)
	return out
end
function Inst.ClearAllChildren(self) for _, c in ipairs(self:GetChildren()) do c:Destroy() end end
function Inst.Destroy(self)
	self.Parent = nil
	for _, c in ipairs(self:GetChildren()) do c:Destroy() end
end
function Inst.Clone(self)
	local c = newInstance(self.ClassName, self.Name)
	for k, v in pairs(self.__props) do if k ~= "Parent" then c.__props[k] = v end end
	for k, v in pairs(self.__attrs) do c.__attrs[k] = v end
	for _, ch in ipairs(self.__children) do ch:Clone().Parent = c end
	return c
end
function Inst.GetAttribute(self, k) return self.__attrs[k] end
function Inst.SetAttribute(self, k, v) self.__attrs[k] = v end
function Inst.GetAttributes(self) return table.clone(self.__attrs) end
function Inst.GetAttributeChangedSignal(self, k) return Signal.new() end
function Inst.GetPropertyChangedSignal(self, k) return Signal.new() end
function Inst.GetFullName(self) return self.Name end
function Inst.PivotTo(self, cf)
	assert(cf.__t == "CFrame", "PivotTo needs CFrame")
	local old = self:GetPivot()
	local d = cf * old:Inverse()
	for _, x in ipairs(self:GetDescendants()) do
		if isA(x, "BasePart") then x.CFrame = d * x.CFrame end
	end
	self.__props.__pivot = cf
end
function Inst.GetPivot(self)
	if self.__props.__pivot then return self.__props.__pivot end
	if isA(self, "BasePart") then return self.CFrame end
	local pp = self.__props.PrimaryPart
	if pp then return pp.CFrame end
	for _, x in ipairs(self:GetDescendants()) do if isA(x, "BasePart") then return x.CFrame end end
	return CF.new()
end
function Inst.GetBoundingBox(self) return self:GetPivot(), V3.new(4,4,4) end
function Inst.GetExtentsSize(self) return V3.new(4,4,4) end
function Inst.ScaleTo(self, s) end
function Inst.TranslateBy(self, v) self:PivotTo(self:GetPivot() + v) end
function Inst.SetPrimaryPartCFrame(self, cf) self:PivotTo(cf) end
function Inst.GetMass(self) return 1 end
function Inst.ApplyImpulse(self) end
function Inst.Play(self) end
function Inst.Stop(self) end
function Inst.Pause(self) end
function Inst.Resume(self) end
function Inst.Cancel(self) end
function Inst.LoadAnimation(self) return newInstance("AnimationTrack") end
function Inst.Emit(self) end
function Inst.Clear(self) end
function Inst.MoveTo(self) end
function Inst.Move(self) end
function Inst.ChangeState(self) end
function Inst.GetState(self) return M.Enum.HumanoidStateType.Running end
function Inst.SetStateEnabled(self) end
function Inst.TakeDamage(self) end
function Inst.FireServer(self, ...) table.insert(M.fired, { self.Name, ... }) end
function Inst.FireClient(self) end
function Inst.FireAllClients(self) end
function Inst.InvokeServer(self, ...) table.insert(M.fired, { self.Name, ... }); return true, nil end
function Inst.Fire(self, ...) local s = self.Event; s:Fire(...) end
function Inst.Invoke(self) end
function Inst.CaptureFocus(self) end
function Inst.ReleaseFocus(self) end
function Inst.TweenSize(self) end
function Inst.TweenPosition(self) end
function Inst.TweenSizeAndPosition(self) end
function Inst.GetTouchingParts(self) return {} end
function Inst.Kick(self) end
function Inst.GetMouse(self) return newInstance("Mouse") end
function Inst.IsInGroup(self) return false end
function Inst.IsFriendsWith(self) return false end
function Inst.GetFriendsOnline(self) return {} end
function Inst.ViewportPointToRay(self) return { Origin = V3.new(), Direction = V3.new(0,0,-1) } end
function Inst.ScreenPointToRay(self) return { Origin = V3.new(), Direction = V3.new(0,0,-1) } end
function Inst.WorldToViewportPoint(self, p) return V3.new(0,0,1), true end
function Inst.WorldToScreenPoint(self, p) return V3.new(0,0,1), true end
function Inst.Raycast(self) return nil end
function Inst.GetPartBoundsInBox(self) return {} end
function Inst.GetPartBoundsInRadius(self) return {} end
function Inst.GetPartsInPart(self) return {} end
function Inst.GetServerTimeNow(self) return os.clock() + 1e9 end
function Inst.GetPlayers(self) return { M.LocalPlayer } end
function Inst.GetPlayerFromCharacter(self) return nil end
function Inst.GetPlayerByUserId(self) return nil end
function Inst.GetUserThumbnailAsync(self) return "rbxasset://x", true end
function Inst.GetNameFromUserIdAsync(self) return "Name" end
function Inst.GetService(self, name) return M.service(name) end
function Inst.Create(self, obj, info, goal)
	local t = newInstance("Tween")
	function t.Play() for k, v in pairs(goal) do obj[k] = v end end
	return t
end
function Inst.AddItem(self, x, t) end
function Inst.GetTagged(self) return {} end
function Inst.AddTag(self) end
function Inst.HasTag(self) return false end
function Inst.GetInstanceAddedSignal(self) return Signal.new() end
function Inst.GetInstanceRemovedSignal(self) return Signal.new() end
function Inst.BindToRenderStep(self, n, p, f) table.insert(M.renderSteps, f) end
function Inst.UnbindFromRenderStep(self) end
function Inst.IsStudio(self) return false end
function Inst.IsClient(self) return true end
function Inst.IsServer(self) return false end
function Inst.GetLastInputType(self) return M.Enum.UserInputType.Touch end
function Inst.IsKeyDown(self) return false end
function Inst.GetMouseLocation(self) return V2.new(0,0) end
function Inst.GetTextSize(self, t, size) return V2.new(#t * size * 0.5, size) end
function Inst.GetTextBoundsAsync(self) return V2.new(100, 20) end
function Inst.FilterStringAsync(self) return newInstance("TextFilterResult") end
function Inst.GetNonChatStringForBroadcastAsync(self) return "" end
function Inst.UserOwnsGamePassAsync(self) return false end
function Inst.PromptProductPurchase(self) end
function Inst.PromptGamePassPurchase(self) end
function Inst.GetProductInfo(self) return { PriceInRobux = 99, Name = "x" } end
function Inst.SetCore(self) end
function Inst.SetCoreGuiEnabled(self) end
function Inst.GetCore(self) return nil end
function Inst.GetGuiObjectsAtPosition(self) return {} end
function Inst.PromptGameInvite(self) end
function Inst.CanSendGameInviteAsync(self) return true end
function Inst.SetPartCollisionGroup(self) end
function Inst.GetUserSettings(self) return newInstance("UserGameSettings") end
function Inst.GetPlayingSounds(self) return {} end
function Inst.PreloadAsync(self) end
function Inst.EquipTool(self, t) end
function Inst.UnequipTools(self) end
function Inst.BulkMoveTo(self, parts, cfs) for i, p in ipairs(parts) do assert(cfs[i] and cfs[i].__t == "CFrame", "BulkMoveTo bad cframe " .. i); p.CFrame = cfs[i] end end

M.Instance = { new = function(cls, parent) local i = newInstance(cls); if parent then i.Parent = parent end return i end }
M.newInstance = newInstance
M.fired = {}
M.renderSteps = {}

-- services
local services = {}
local game = newInstance("DataModel", "game")
local workspace = newInstance("Workspace", "Workspace")
workspace.Parent = game
workspace.CurrentCamera = newInstance("Camera", "Camera")
workspace.CurrentCamera.CFrame = CF.new(0, 50, 0)
workspace.CurrentCamera.ViewportSize = V2.new(900, 420)
M.game = game
M.workspace = workspace
function M.service(name)
	if name == "Workspace" then return workspace end
	local s = services[name]
	if not s then
		s = newInstance(name, name)
		s.Parent = game
		services[name] = s
	end
	return s
end
local Players = M.service("Players")
local lp = newInstance("Player", "Tester")
lp.UserId = 777
lp.DisplayName = "Tester"
lp.Parent = Players
Players.LocalPlayer = lp
M.LocalPlayer = lp
local pg = newInstance("PlayerGui", "PlayerGui"); pg.Parent = lp
local ps = newInstance("PlayerScripts", "PlayerScripts"); ps.Parent = lp
local UIS = M.service("UserInputService")
UIS.TouchEnabled = true
UIS.KeyboardEnabled = false
M.service("Lighting").Technology = M.Enum.Technology.Future
local camera = workspace.CurrentCamera

function M.UserSettings() return { GetService = function() return newInstance("UserGameSettings") end } end

function M.typeof(v)
	if type(v) == "table" and v.__t then return v.__t end
	return type(v)
end

local waiting = {}
local function run(co, ...)
	local ok, e = coroutine.resume(co, ...)
	if not ok then table.insert(errors, "thread: " .. tostring(e) .. "\n" .. debug.traceback(co)) end
	if coroutine.status(co) == "suspended" then table.insert(waiting, co) end
end
function M.step()
	local w = waiting
	waiting = {}
	for _, co in ipairs(w) do run(co) end
end
M.task = {
	spawn = function(f, ...) if type(f) == "thread" then run(f, ...) return end run(coroutine.create(f), ...) end,
	defer = function(f, ...) local ok, e = pcall(f, ...); if not ok then table.insert(errors, "task.defer: " .. tostring(e)) end end,
	delay = function(t, f, ...) end,
	wait = function(t) if coroutine.isyieldable() then coroutine.yield() end return t or 0 end,
	cancel = function() end,
}
M.tick = os.clock
M.time = os.clock
M.wait = function(t) return t end
M.delay = function() end
M.spawn = function(f) f() end
M.warn = function(...) table.insert(errors, "warn: " .. table.concat({...}, " ")) end
M.settings = function() return { Rendering = {} } end

return M
