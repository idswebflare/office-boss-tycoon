local _M = require("./mock")
local game, workspace = _M.game, _M.workspace
local rs = game:GetService("RunService")
rs.IsServer = function() return true end
rs.IsClient = function() return false end
local PlotService = require("./PlotService")
local ok, e = pcall(PlotService.init)
print("init", ok, e)
local counts = {}
local total = 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") then
		total += 1
		local top = d
		while top.Parent and top.Parent ~= workspace do top = top.Parent end
		counts[top.Name] = (counts[top.Name] or 0) + 1
	end
end
print("total parts", total)
for k, v in pairs(counts) do print(k, v) end
local plots = workspace:FindFirstChild("Plots")
if plots then
	local p = plots:GetChildren()[1]
	local n = 0
	for _, d in ipairs(p:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
	print("one tower parts", n, "children", #plots:GetChildren())
	local wins = 0
	for _, d in ipairs(workspace:GetDescendants()) do if d:GetAttribute("Win") then wins += 1 end end
	print("window panes", wins)
end
for _, e in ipairs(_M.errors) do print("async:", e) end
