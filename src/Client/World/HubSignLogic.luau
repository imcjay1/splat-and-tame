--!strict
-- Pure helpers for the hub's world signs (pass 9): the pet stage's name plate text. No requires, no Roblox
-- globals (tests/world_hubsigns.spec.luau loads it by path).

local HubSignLogic = {}

-- Replace {key} with values (plain text, no patterns from user names).
function HubSignLogic.fill(template: string, vars: { [string]: string }): string
	return (string.gsub(template, "{(%w+)}", function(k)
		local v = vars[k]
		return if v ~= nil then v else "{" .. k .. "}"
	end))
end

-- Owner name shortened for the pen sign (bytes; Roblox display names are plain).
function HubSignLogic.clip(name: string, max: number): string
	if #name <= max then
		return name
	end
	return string.sub(name, 1, max - 3) .. "..."
end

-- The two lines over a pen: title and rate ("" when the plot is free or earns nothing yet).
function HubSignLogic.penLines(
	copy: { penOwner: string, penYours: string, penRate: string, penFree: string },
	ownerName: string?,
	mine: boolean,
	rateText: string?
): (string, string)
	if ownerName == nil or ownerName == "" then
		return copy.penFree, ""
	end
	local title = if mine then copy.penYours else HubSignLogic.fill(copy.penOwner, { name = HubSignLogic.clip(ownerName, 16) })
	local rate = if rateText and rateText ~= "" then HubSignLogic.fill(copy.penRate, { rate = rateText }) else ""
	return title, rate
end

return HubSignLogic
