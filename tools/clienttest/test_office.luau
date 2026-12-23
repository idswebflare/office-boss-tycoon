local _M = require("./mock")
local Vector3, CFrame = _M.Vector3, _M.CFrame
local Config = require("./Config")
local Economy = require("./Economy")
local Store = require("./Store")
local Office = require("./Office")

local function try(label, f, ...)
	local ok, e = pcall(f, ...)
	print((ok and "OK   " or "FAIL ") .. label .. (ok and "" or ("\n     " .. tostring(e))))
	return ok, e
end

local S = Economy.fresh()
for j = 1, 6 do
	S.fl[1].d[j].o = true
	S.fl[1].d[j].w = if j == 6 then "it" else "analyst"
	S.fl[1].d[j].nm = "W" .. j
end
S.fl[1].mc = 0
Store.S = S
Store.x = { loc = { kind = "floor", level = 1, host = 777 }, hrPhase = 0, cps = 10, passes = {}, gift = nil, daily = { can = false } }
Store.recvAt = os.clock()

local plotCF = CFrame.new(0, 0, 210) * CFrame.Angles(0, math.pi, 0)
local v
try("build floor 1", function()
	v = Office.build(plotCF, 1, function() end, { host = 777 })
end)
local t = 0
try("update 600 frames", function()
	for i = 1, 600 do
		t += 1 / 60
		if i == 200 then S.fl[1].mc = 3; S.fl[1].d[2].slk = 5; S.fl[1].d[3].aw = 30; S.fl[1].d[3].ab = true end
		if i == 300 then S.fl[1].d[1].ms = 1; S.fl[1].d[4].bt = 100; S.fl[1].d[4].ct = 100; S.tray.n = { 2, 1 } end
		if i == 400 then S.fl[1].d[1].ms = 0; S.fl[1].d[5].br = true; S.fl[1].d[2].up = 8 end
		Office.update(v, 1 / 60, t)
	end
end)
print("bins:", #v.bins, "bins enabled while carrying:", v.bins[1] and v.bins[1].Enabled, "desk1 manage enabled:", v.desks and v.desks[1] and v.desks[1].prompt.Enabled)
print("instances in office folder:", v and v.folder and #v.folder:GetDescendants())
try("destroy", function() Office.destroy(v) end)
-- higher floor, view only
try("build floor 3 view-only", function()
	S.fl[3].u = true
	v = Office.build(plotCF, 3, function() end, { host = 5, viewOnly = true, getS = function() return S end, getX = function() return Store.x end })
	for i = 1, 120 do t += 1/60; Office.update(v, 1/60, t) end
end)
for _, e in ipairs(_M.errors) do print("  async error:", e) end
