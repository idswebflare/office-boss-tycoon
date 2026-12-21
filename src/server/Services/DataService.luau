--!strict
-- Player saves in a DataStore, with a simple session lock so two servers never overwrite
-- each other (e.g. a player rejoins quickly into a different server).
-- If DataStores are unavailable (Studio without API access), saves stay in memory and a warning is printed.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local DataService = {}

local LOCK_STALE = 120 -- seconds after which a lock from another server is ignored
local store: DataStore? = nil
local memory: { [number]: any } = {}

do
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(Config.Stores.Player)
	end)
	if ok then
		store = res
	else
		warn("[DataService] DataStores unavailable, progress will not be saved:", res)
	end
end

local function key(userId: number): string
	return "u_" .. userId
end

local function retry<T>(fn: () -> T, tries: number?): (boolean, T | string)
	local n = tries or (if RunService:IsStudio() then 1 else 4)
	local lastErr: any
	for i = 1, n do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		task.wait(1.5 * i)
	end
	return false, tostring(lastErr)
end

-- Returns the player's state (fresh if new). Second value false = could not load, do not save over it.
function DataService.load(userId: number): (Economy.State, boolean)
	local ds = store
	if not ds then
		return Economy.migrate(memory[userId]), true
	end
	for attempt = 1, 6 do
		local blocked = false
		local ok, data = retry(function()
			return ds:UpdateAsync(key(userId), function(old: any)
				old = old or {}
				local lock = old._lock
				if lock and lock.job ~= game.JobId and os.time() - (lock.t or 0) < LOCK_STALE and attempt < 6 then
					blocked = true
					return nil -- cancel, another server still owns this session
				end
				old._lock = { job = game.JobId, t = os.time() }
				return old
			end)
		end)
		if not ok then
			warn("[DataService] load failed for", userId, data)
			if RunService:IsStudio() then
				-- usually "Enable Studio Access to API Services" is off: play on with memory-only saves
				warn("[DataService] Studio: switching to memory-only saves for this session")
				store = nil
				return Economy.fresh(), true
			end
			return Economy.fresh(), false
		end
		if not blocked then
			local raw: any = data
			local st = if raw and raw.S then raw.S else nil
			return Economy.migrate(st), true
		end
		task.wait(5)
	end
	return Economy.fresh(), false
end

-- release = true when the player is leaving (frees the session lock)
function DataService.save(userId: number, S: Economy.State, release: boolean?): boolean
	S.last = os.time()
	local ds = store
	if not ds then
		memory[userId] = S
		return true
	end
	local ok, err = retry(function()
		return ds:UpdateAsync(key(userId), function(old: any)
			old = old or {}
			local lock = old._lock
			if lock and lock.job ~= game.JobId and os.time() - (lock.t or 0) < LOCK_STALE then
				return nil -- someone else took over; never clobber their newer data
			end
			old.S = S
			old._lock = if release then nil else { job = game.JobId, t = os.time() }
			return old
		end)
	end)
	if not ok then
		warn("[DataService] save failed for", userId, err)
	end
	return ok
end

function DataService.memoryOnly(): boolean
	return store == nil
end

return DataService
