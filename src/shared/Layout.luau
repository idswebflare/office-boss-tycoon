--!strict
-- Where everything sits. Office layout is in metres (same numbers as the original game),
-- converted to studs with Layout.M. Floor-local space: origin = centre of the floor at
-- carpet height, +x = east, +z = south (towards the tower entrance / city hub).

local Config = require(script.Parent.Config)

local Layout = {}

Layout.M = 3 -- studs per metre
local M = Layout.M

-- ===== tower =====
Layout.HALF_W = 12 -- metres, office x extent
Layout.HALF_D = 9.5 -- metres, office z extent
Layout.FLOOR_H = 15 -- studs between storeys (slab to slab)
Layout.CEIL = 11 -- studs, office ceiling height
Layout.PLOT_RADIUS = 210 -- studs from the hub centre
Layout.MAX_PLOTS = 8

function Layout.plotCFrame(index: number): CFrame
	local a = (index - 1) / Layout.MAX_PLOTS * math.pi * 2
	local pos = Vector3.new(math.sin(a) * Layout.PLOT_RADIUS, 0, math.cos(a) * Layout.PLOT_RADIUS)
	-- local +z faces the hub (entrance side)
	return CFrame.lookAt(pos, pos * 2)
end

-- level 0 = lobby, 1..10 = office floors, 11 = penthouse
function Layout.levelCFrame(plotCF: CFrame, level: number): CFrame
	return plotCF * CFrame.new(0, level * Layout.FLOOR_H, 0)
end

function Layout.toWorld(levelCF: CFrame, x: number, y: number, z: number): Vector3
	return levelCF:PointToWorldSpace(Vector3.new(x * M, y, z * M))
end

-- ===== desks: 4 columns x 3 rows, index 1..12 (j-1 = row*4 + col) =====
Layout.COLX = { -6.6, -2.2, 2.2, 6.6 }
Layout.ROWZ = { -5, -1.5, 2 }

function Layout.deskPos(j: number): Vector3 -- metres, desk centre
	local col = (j - 1) % 4 + 1
	local row = (j - 1) // 4 + 1
	return Vector3.new(Layout.COLX[col], 0, Layout.ROWZ[row])
end
function Layout.seatPos(j: number): Vector3 -- worker sits on +z side, facing -z
	return Layout.deskPos(j) + Vector3.new(0, 0, 0.8)
end
function Layout.standPos(j: number): Vector3
	return Layout.deskPos(j) + Vector3.new(0, 0, 1.45)
end
function Layout.neighbours(j: number): { number }
	local out = {}
	local col = (j - 1) % 4
	for _, n in ipairs({ j - 1, j + 1, j - 4, j + 4 }) do
		if n >= 1 and n <= Config.DESKS and math.abs((n - 1) % 4 - col) <= 1 then
			table.insert(out, n)
		end
	end
	return out
end

-- ===== stations (metres) =====
Layout.ELEVATOR = Vector3.new(-11.6, 0, 0) -- doors in the west wall
Layout.ARRIVE = Vector3.new(-10.3, 0, 0) -- where you step out, facing east
Layout.ARMORY = Vector3.new(11.7, 0, 0) -- bat rack, east wall
Layout.PAY = Vector3.new(0, 0, 8.9) -- payroll terminal, south wall
Layout.COFFEE = Vector3.new(11.32, 0, 7.05) -- coffee-bar counter along the east wall (breaks gather here)
-- [NEW] buyable machines (centre of the machine on the floor / counter) and the way each one faces.
-- 1 = vending machine on the elevator wall, to your right as you step out
-- 2 = espresso machine on the coffee-bar counter in the far right corner
Layout.MACHINES = { Vector3.new(-11.25, 0, 3.4), Vector3.new(11.4, 0, 7.75) }
Layout.MACHINE_FACE = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0) }
Layout.COUNTER_TOP = 3.1 -- studs
-- [NEW] bins, on your left as you face each machine: 1 = beside the vending machine, 2 = beside the coffee bar
Layout.BINS = { Vector3.new(-11.3, 0, 4.75), Vector3.new(11.35, 0, 4.95) }
Layout.BREAK_SPOTS = {
	Vector3.new(7.4, 0, 6.6), Vector3.new(8.6, 0, 6.5), Vector3.new(9.8, 0, 6.6), Vector3.new(10.1, 0, 5.6),
	Vector3.new(10.4, 0, 4.0), Vector3.new(9.0, 0, 5.3), Vector3.new(7.6, 0, 5.4), Vector3.new(9.9, 0, 3.6),
}
Layout.AISLE_Z = 4.6 -- open aisle south of the last desk row

-- ===== security cameras: wall mount + sweep line (metres), as CAMDEF in the original =====
Layout.Cams = {
	{ m = Vector3.new(-11.7, 2.95, -8.7), a = Vector3.new(-8, 0, -7.3), b = Vector3.new(8, 0, -7.3) },
	{ m = Vector3.new(11.7, 2.95, -3.4), a = Vector3.new(9.6, 0, -2.9), b = Vector3.new(-9.6, 0, -2.9) },
	{ m = Vector3.new(-11.7, 2.95, 4.4), a = Vector3.new(-9.6, 0, 4.6), b = Vector3.new(9.6, 0, 4.6) },
	{ m = Vector3.new(11.7, 2.95, 8.7), a = Vector3.new(9.5, 0, 6), b = Vector3.new(9.5, 0, -7) },
}

-- Deterministic sweep so server and client agree without replication.
function Layout.camSpot(i: number, t: number): Vector3
	local c = Layout.Cams[i]
	local k = 0.5 + 0.5 * math.sin(t * 0.32 + i * 1.7)
	return c.a:Lerp(c.b, k)
end

-- ===== HR patrol: a loop around the aisles with pauses at the corners =====
Layout.HR_LOOP = {
	Vector3.new(-10, 0, 5.2), Vector3.new(4.4, 0, 5.2), Vector3.new(4.4, 0, -7.4), Vector3.new(-10, 0, -7.4),
}
Layout.HR_SPEED = 1.45
Layout.HR_PAUSE = 2.5
Layout.HR_SIGHT = 6
local hrLegs: { { a: Vector3, b: Vector3, len: number } } = {}
local hrPeriod = 0
for i, p in ipairs(Layout.HR_LOOP) do
	local q = Layout.HR_LOOP[i % #Layout.HR_LOOP + 1]
	local len = (q - p).Magnitude
	table.insert(hrLegs, { a = p, b = q, len = len })
	hrPeriod += len / Layout.HR_SPEED + Layout.HR_PAUSE
end

-- returns position (metres) and facing direction (unit, xz)
function Layout.hrAt(t: number): (Vector3, Vector3, boolean)
	local u = t % hrPeriod
	for _, leg in ipairs(hrLegs) do
		local walk = leg.len / Layout.HR_SPEED
		local dir = (leg.b - leg.a).Unit
		if u < Layout.HR_PAUSE then
			return leg.a, dir, false
		end
		u -= Layout.HR_PAUSE
		if u < walk then
			return leg.a:Lerp(leg.b, u / walk), dir, true
		end
		u -= walk
	end
	return Layout.HR_LOOP[1], Vector3.new(1, 0, 0), false
end

-- open floor spots for gifts (metres)
Layout.FREE = {
	Vector3.new(-9, 0, 5), Vector3.new(-5, 0, 5.4), Vector3.new(-1, 0, 5.4), Vector3.new(3, 0, 6.5),
	Vector3.new(-9, 0, -7.6), Vector3.new(-4.4, 0, -7.6), Vector3.new(0, 0, -7.6), Vector3.new(4.4, 0, -7.6),
	Vector3.new(-9.6, 0, -1.5), Vector3.new(0, 0, -3.25), Vector3.new(4.4, 0, 0.25), Vector3.new(-4.4, 0, 0.25),
}

-- ===== hub =====
Layout.HUB = Vector3.new(0, 0, 0)
Layout.BOARD_MONEY = CFrame.new(-44, 10, 0) * CFrame.Angles(0, math.rad(-90), 0) -- front faces the hub
Layout.BOARD_F10 = CFrame.new(44, 10, 0) * CFrame.Angles(0, math.rad(90), 0)

return Layout
