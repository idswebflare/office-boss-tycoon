local _M = require("./mock")
local Vector3 = _M.Vector3
local Instance, workspace, CFrame = _M.Instance, _M.workspace, _M.CFrame
local Layout = require("./Layout")
local Penthouse = require("./Penthouse")
local Catalog = require("./PenthouseCatalog")
local folder = Instance.new("Folder"); folder.Parent = workspace
local ok, e = pcall(function()
	local shell = Penthouse.buildShell(Layout.plotCFrame(1), folder)
	assert(shell.shopPrompt, "no shop prompt")
	for i, spot in ipairs(Catalog.Spots) do
		for tier = 0, #spot.items do Penthouse.buildSpot(shell, i, tier, 777) end
	end
	-- does the lounge (local -z side, where the arrival and sofa are) now face the hub?
	local lounge = shell.cf * Vector3.new(0, 0, -20)
	local mezz = shell.cf * Vector3.new(0, 0, 20)
	print("lounge dist to fountain", math.floor(Vector3.new(lounge.X, 0, lounge.Z).Magnitude), "mezzanine side", math.floor(Vector3.new(mezz.X, 0, mezz.Z).Magnitude))
	local n = 0 for _, d in ipairs(folder:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
	print("penthouse parts", n)
end)
print(ok and "OK   penthouse build + all decor tiers" or ("FAIL " .. tostring(e)))
for _, e2 in ipairs(_M.errors) do print("  async:", e2) end
