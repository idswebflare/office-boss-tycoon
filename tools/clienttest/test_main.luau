local _M = require("./mock")
local Vector3, CFrame, Instance, game, workspace = _M.Vector3, _M.CFrame, _M.Instance, _M.game, _M.workspace
local Economy = require("./Economy")
local Snapshot = require("./Snapshot")
local Layout = require("./Layout")

-- world the server would have made
local RS = game:GetService("ReplicatedStorage")
local remotes = Instance.new("Folder"); remotes.Name = "Remotes"; remotes.Parent = RS
for _, n in ipairs({ "Bonk", "State", "Notify", "FX" }) do local e = Instance.new("RemoteEvent"); e.Name = n; e.Parent = remotes end
for _, n in ipairs({ "Action", "Ranks" }) do local e = Instance.new("RemoteFunction"); e.Name = n; e.Parent = remotes end
local cs = Instance.new("Folder"); cs.Name = "CityState"; cs.Parent = RS
local shop = Instance.new("Folder"); shop.Name = "ShopIds"; shop.Parent = RS
local plots = Instance.new("Folder"); plots.Name = "Plots"; plots.Parent = workspace
local plot = Instance.new("Model"); plot.Name = "Plot2"; plot:SetAttribute("OwnerUserId", 777); plot:SetAttribute("PlotIndex", 2); plot.Parent = plots
local city = Instance.new("Folder"); city.Name = "City"; city.Parent = workspace
-- character
local lp = _M.LocalPlayer
local ch = Instance.new("Model"); ch.Name = "Tester"
local hrp = Instance.new("Part"); hrp.Name = "HumanoidRootPart"; hrp.Parent = ch
local head = Instance.new("Part"); head.Name = "Head"; head.Parent = ch
local hum = Instance.new("Humanoid"); hum.Name = "Humanoid"; hum.Parent = ch
ch.Parent = workspace
lp.Character = ch

local function try(label, f, ...)
	local ok, e = pcall(f, ...)
	print((ok and "OK   " or "FAIL ") .. label .. (ok and "" or ("\n     " .. tostring(e))))
	return ok
end

try("require MainClient", function() require("./MainClient") end)

-- brand-new player, as the server sends it
local S = Economy.fresh()
S.fl[1].d[1].w = "analyst"; S.fl[1].d[1].nm = "Sam"
local function snap(loc, full)
	return Snapshot.encode(S, if loc.kind == "floor" then loc.level else nil, {
		cps = 3, phB = 0, loc = loc, gift = nil, hrPhase = 0.3,
		passes = { double = false, vipDecor = false, bonk2 = false, auto = false, vip = false },
		full = full, daily = { can = true, streak = 0, day = 1 }, friends = 0,
	})
end
local State = remotes.State
local RunService = game:GetService("RunService")
local t = 0
local function frames(n)
	for _ = 1, n do
		t += 1 / 30
		RunService.RenderStepped:Fire(1 / 30)
		RunService.Heartbeat:Fire(1 / 30)
		for _, f in ipairs(_M.renderSteps) do f(1 / 30) end
		_M.step()
	end
end
try("lobby snapshot", function() State.OnClientEvent:Fire(snap({ kind = "lobby", level = 0, host = 777 }, true)); frames(60) end)
local lcf = Layout.levelCFrame(Layout.plotCFrame(2), 1)
hrp.CFrame = lcf * CFrame.new(-30, 3, 0)
try("go to floor 1", function()
	for i = 1, 8 do State.OnClientEvent:Fire(snap({ kind = "floor", level = 1, host = 777 }, i == 1)); frames(15) end
end)
local office
for _, d in ipairs(workspace:GetDescendants()) do if d.Name:find("Desk") then office = true break end end
print("office desks exist in workspace:", office == true, "workspace parts:", #workspace:GetDescendants())
try("carry tray in first person", function()
	head.CFrame = hrp.CFrame * CFrame.new(0, 1.5, 0)
	workspace.CurrentCamera.CFrame = head.CFrame
	for _, n in ipairs({ { 0, 1 }, { 2, 1 }, { 1, 0 }, { 0, 0 } }) do
		S.tray.n = n
		State.OnClientEvent:Fire(snap({ kind = "floor", level = 1, host = 777 }, false)); frames(10)
		local hv = workspace.CurrentCamera:FindFirstChild("HeldView")
		print("   tray", n[1], n[2], "-> held view parts:", hv and #hv:GetChildren() or 0)
	end
end)
for _, e in ipairs(_M.errors) do print("  async:", e) end
