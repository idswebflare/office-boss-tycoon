--!strict
-- Maps the game's time of day (tm, 0..1 per 90 s day) to a clock (hours) with an even split:
--   50% full daylight (07:00-17:30), 7.5% dusk, 35% night, 7.5% dawn.
-- Server (night = more slacking) and client (lighting, HUD) both use this, so they always agree.

local DayCycle = {}

DayCycle.DAY_START = 0.25
DayCycle.DAY_END = 0.75
DayCycle.DUSK_END = 0.825
DayCycle.DAWN_START = 0.175

function DayCycle.clock(tm: number): number
	tm %= 1
	if tm >= DayCycle.DAY_START and tm < DayCycle.DAY_END then
		return 7 + (tm - DayCycle.DAY_START) / 0.5 * 10.5 -- 07:00 -> 17:30
	elseif tm >= DayCycle.DAY_END and tm < DayCycle.DUSK_END then
		return 17.5 + (tm - DayCycle.DAY_END) / 0.075 * 3 -- 17:30 -> 20:30
	elseif tm >= DayCycle.DAWN_START and tm < DayCycle.DAY_START then
		return 4.5 + (tm - DayCycle.DAWN_START) / 0.075 * 2.5 -- 04:30 -> 07:00
	end
	local u = if tm >= DayCycle.DUSK_END then tm - DayCycle.DUSK_END else tm + (1 - DayCycle.DUSK_END)
	return (20.5 + u / 0.35 * 8) % 24 -- 20:30 -> 04:30
end

function DayCycle.isNight(tm: number): boolean
	tm %= 1
	return tm >= DayCycle.DUSK_END or tm < DayCycle.DAWN_START
end

return DayCycle
