--!strict
-- Remote endpoints. The server creates them; clients wait for them.
--   Action   (RemoteFunction) client -> server: (name, ...) -> (ok, message)
--   Bonk     (RemoteEvent)    client -> server: (deskIndex)
--   State    (RemoteEvent)    server -> owner : full snapshot of their company
--   Notify   (RemoteEvent)    server -> client: (kind, payload) toasts, sounds, floating text, fades
--   FX       (RemoteEvent)    server -> all   : penthouse effects (piano notes, car rev, ...)
--   Ranks    (RemoteFunction) client -> server: () -> leaderboard lists

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

local EVENTS = { "Bonk", "State", "Notify", "FX" }
local FUNCTIONS = { "Action", "Ranks" }

local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, n in ipairs(EVENTS) do
		local e = Instance.new("RemoteEvent")
		e.Name = n
		e.Parent = folder
	end
	for _, n in ipairs(FUNCTIONS) do
		local f = Instance.new("RemoteFunction")
		f.Name = n
		f.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net
