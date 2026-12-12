--!strict
-- Number and time formatting for every player-facing figure. Pure: Lune-testable, no requires.
-- Abbreviation rounds to nearest and carries (999,999 reads 1M, never 1000K).

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi" }
local EPS = 1e-7 -- guards against 5.6e9 dividing to 5.599999...

local function oneDecimal(x: number): string
	local s = string.format("%.1f", math.floor(x * 10 + 0.5 + EPS) / 10)
	return (string.gsub(s, "%.0$", ""))
end

-- 1234 -> "1.2K", 3.4e6 -> "3.4M", 5990 -> "6K", 999999 -> "1M". Rounds to nearest (QA round 2: 5.99K used to read
-- 5.9K), carrying into the next suffix when rounding reaches 1000. withDecimals keeps one decimal under 100 (rates, so 12.5 does not read 13).
function Format.abbreviate(n: number, withDecimals: boolean?): string
	if n ~= n then
		return "0"
	end
	local neg = n < 0
	local a = math.abs(n)
	local out: string
	if a == math.huge then
		out = "Max"
	else
		local idx = 0
		local scaled = a
		while scaled >= 1000 and idx < #SUFFIXES - 1 do
			scaled /= 1000
			idx += 1
		end
		while true do
			local text: string
			local value: number
			if (idx == 0 and withDecimals == true and scaled < 100) or (idx > 0 and scaled < 100) then
				value = math.floor(scaled * 10 + 0.5 + EPS) / 10
				text = oneDecimal(scaled)
			else
				value = math.floor(scaled + 0.5 + EPS)
				text = tostring(value)
			end
			if value >= 1000 and idx < #SUFFIXES - 1 then
				scaled = value / 1000
				idx += 1
			else
				out = text .. SUFFIXES[idx + 1]
				break
			end
		end
	end
	if neg and out ~= "0" then
		return "-" .. out
	end
	return out
end

-- Coins counter: whole numbers only.
function Format.coins(n: number): string
	return Format.abbreviate(math.floor(n + EPS), false)
end

-- Income per second: keeps a decimal for small values ("2.5").
function Format.rate(n: number): string
	return Format.abbreviate(n, true)
end

-- 250000 -> "250,000"
function Format.withCommas(n: number): string
	local whole = math.floor(math.abs(n) + 0.5)
	local s = tostring(whole)
	local out = s
	while true do
		local replaced, count = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
		out = replaced
		if count == 0 then
			break
		end
	end
	if n < 0 and whole > 0 then
		return "-" .. out
	end
	return out
end

-- Odds as shown on the tame card: "1 in 250,000"
function Format.odds(oneIn: number): string
	return "1 in " .. Format.withCommas(math.max(1, oneIn))
end

-- Clock style: 4:05, or 1:02:03 from an hour up. Rounds up so a countdown never shows 0:00 early.
function Format.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-9))
	local h = s // 3600
	local m = (s % 3600) // 60
	local sec = s % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, sec)
	end
	return string.format("%d:%02d", m, sec)
end

-- Away time: "3h 20m", "45m", "1m"
function Format.away(seconds: number): string
	local m = math.max(1, math.floor(seconds / 60))
	local h = m // 60
	if h > 0 then
		local rem = m % 60
		return if rem > 0 then string.format("%dh %dm", h, rem) else string.format("%dh", h)
	end
	return string.format("%dm", m)
end

function Format.percent(fraction: number): string
	return string.format("%d%%", math.floor(math.clamp(fraction, 0, 1) * 100 + 0.5))
end

-- Upgrade values: integers stay whole, others keep up to 2 decimals without trailing zeros.
function Format.value(n: number): string
	if math.abs(n - math.floor(n + 0.5)) < 1e-9 then
		return Format.withCommas(n)
	end
	local s = string.format("%.2f", n)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	return s
end

return Format
