--!strict
-- Pure helpers for the hub's world signs (pass 9): signpost roles and the pen sign text. No requires, no Roblox
-- globals (tests/world_hubsigns.spec.luau loads it by path).

local HubSignLogic = {}

-- "waypost:Bridge:Shop" -> "Bridge", "Shop"; nil when the role is not a signpost role. An empty side is nil.
function HubSignLogic.parseWaypost(role: any): (string?, string?)
	if type(role) ~= "string" then
		return nil, nil
	end
	local a, b = string.match(role, "^waypost:([%w]*):([%w]*)$")
	if a == nil then
		return nil, nil
	end
	return (if a == "" then nil else a), (if b == "" then nil else b)
end

-- Board sockets on H_WayPost (tools/voxel/defs/hub/H_WayPost.py META sockets), studs from the piece pivot.
-- Variant A: lower board points -X (centre x -2.75); B: both point +X.
HubSignLogic.BOARD = { w = 5.5, h = 1.5, depth = 1.0, upper = { 2.75, 8.75 }, lowerA = { -2.75, 6.25 }, lowerB = { 2.75, 6.25 } }

function HubSignLogic.lowerCentre(kitId: string?): { number }
	return if kitId == "H_WayPost_B" then HubSignLogic.BOARD.lowerB else HubSignLogic.BOARD.lowerA
end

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

-- Coin stream particles per second over a pen: none at 0 income, then a gentle log ramp from 0.6/s to 3/s (1e6+/s).
function HubSignLogic.coinRate(income: number): number
	if type(income) ~= "number" or income ~= income or income <= 0 then
		return 0
	end
	return math.clamp(0.6 + 0.4 * math.log10(1 + income), 0.6, 3)
end

return HubSignLogic
