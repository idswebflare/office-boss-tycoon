--!strict
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Sound = {}
Sound.muted = false

local cache: { [string]: Sound } = {}

function Sound.play(name: string, pitch: number?, volume: number?)
	if Sound.muted then
		return
	end
	local id = (Config.Sounds :: any)[name]
	if not id then
		return
	end
	local s = cache[name]
	if not s then
		s = Instance.new("Sound")
		s.SoundId = id
		s.Parent = SoundService
		cache[name] = s
	end
	local c = s:Clone()
	c.PlaybackSpeed = pitch or 1
	c.Volume = volume or 0.5
	c.Parent = SoundService
	c:Play()
	c.Ended:Once(function()
		c:Destroy()
	end)
	task.delay(4, function()
		if c.Parent then
			c:Destroy()
		end
	end)
end

-- 3D sound at a world position (penthouse piano, car)
function Sound.at(pos: Vector3, name: string, pitch: number?, volume: number?)
	if Sound.muted then
		return
	end
	local id = (Config.Sounds :: any)[name]
	if not id then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = id
	s.PlaybackSpeed = pitch or 1
	s.Volume = volume or 0.7
	s.RollOffMaxDistance = 120
	s.Parent = a
	s:Play()
	task.delay(4, function()
		a:Destroy()
	end)
end

return Sound
