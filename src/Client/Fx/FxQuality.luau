--!strict
-- Pass 9: the quality tier every world effect is capped by. Pure: no requires, no Roblox globals.
-- The device form ("phone" | "tablet" | "desktop", from the screen size and touch) is stepped down by the player's
-- own Roblox graphics quality when they set it by hand (UserGameSettings.SavedQualityLevel): a desktop at quality
-- 2 draws like a phone. Automatic (or an unreadable setting) keeps the form. It never steps a phone up.

local FxQuality = {}

local ORDER = { phone = 1, tablet = 2, desktop = 3 }
local NAMES = { "phone", "tablet", "desktop" }

-- 1..10 from a SavedQualitySetting enum name ("QualityLevel7" -> 7); nil for "Automatic" or anything else.
function FxQuality.levelOf(name: any): number?
	if type(name) ~= "string" then
		return nil
	end
	local n = tonumber(string.match(name, "^QualityLevel(%d+)$"))
	if n and n >= 1 and n <= 10 then
		return n
	end
	return nil
end

-- The effect tier for a device form and a manual quality level (nil = Automatic). cfg is Config.Fx.quality.
function FxQuality.tier(form: string, level: number?, cfg: any): string
	local f = if ORDER[form] then form else "phone"
	if level == nil then
		return f
	end
	local cap = 3
	if level <= cfg.phoneAtOrBelow then
		cap = 1
	elseif level <= cfg.tabletAtOrBelow then
		cap = 2
	end
	return NAMES[math.min(ORDER[f], cap)]
end

-- A per-tier value from a { desktop, tablet, phone[, low] } table: `low` wins on Low effects when present.
function FxQuality.pick(t: any, tier: string, low: boolean?): number
	if low and type(t.low) == "number" then
		return t.low
	end
	local v = t[tier]
	if type(v) == "number" then
		return v
	end
	return t.phone or 0
end

return FxQuality
