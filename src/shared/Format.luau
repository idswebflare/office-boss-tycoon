--!strict
local Format = {}

local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.num(n: number): string
	if n ~= n then
		return "0"
	end
	local neg = n < 0
	n = math.abs(n)
	local s: string
	if n < 1000 then
		s = if n < 10 and n % 1 ~= 0 then string.format("%.1f", n) else tostring(math.floor(n))
	else
		local i = math.min(#SUFFIX, math.floor(math.log10(n) / 3) + 1)
		local v = n / 1000 ^ (i - 1)
		s = (if v < 10 then string.format("%.2f", v) elseif v < 100 then string.format("%.1f", v) else string.format("%d", math.floor(v))) .. SUFFIX[i]
	end
	return if neg then "-" .. s else s
end

function Format.time(sec: number): string
	sec = math.floor(sec)
	local h = sec // 3600
	local m = (sec % 3600) // 60
	local s = sec % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%dm %02ds", m, s)
end

function Format.clock(tm: number): string
	local mins = math.floor(tm * 24 * 60)
	return string.format("%02d:%02d", (mins // 60) % 24, mins % 60)
end

return Format
