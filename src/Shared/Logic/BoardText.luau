--!strict
-- Pure text and layout rules for the world boards: hub plot signs, portal name plates and stage gate signs.
-- No requires, no Roblox globals (Lune tests load it by path). BoardPainter draws what this decides.

local BoardText = {}

BoardText.MAX_NAME = 18 -- longest owner name shown on a plot sign before it is clipped

-- Plate rectangles on the art, in studs relative to the piece pivot (bottom centre, front faces -Z). The kit entries
-- carry these as sockets (H_Portal nameplateFront, G_Sign_Stage plateFront); P_PenFence has no socket yet, so its
-- plate is measured from the def (voxel 0.5: trim plate x 21..35, y 15..18 on the z = 0 face of a 28 stud footprint).
BoardText.SOCKETS = {
	portal = { size = { 12, 3 }, centre = { 0, 25, -3 } },
	stage = { size = { 7, 4.5 }, centre = { 0, 6.75, -1.5 } },
	plot = { size = { 7, 2.2 }, centre = { 0, 8.25, -14 } }, -- P_PenFence_A plateFront (plate 7 x 2.5 studs)
}

-- Board colours per island (hex). The panel is dark and the text light so it reads at night on Storm; accent is the
-- island's own colour for the trim and the sub line.
BoardText.PALETTES = {
	Hub = { panel = 0x2A2118, text = 0xFFF3D6, accent = 0xF2B84B },
	Meadow = { panel = 0x1F3B22, text = 0xF4FBE6, accent = 0x9BE070 },
	Candy = { panel = 0x4A1F3D, text = 0xFFF1F8, accent = 0xFF8FC8 },
	Crystal = { panel = 0x16304D, text = 0xEAF8FF, accent = 0x7FDBFF },
	Storm = { panel = 0x20242E, text = 0xF2F4FA, accent = 0xFFD84A },
}

function BoardText.palette(islandId: string?): { panel: number, text: number, accent: number }
	return BoardText.PALETTES[islandId or "Hub"] or BoardText.PALETTES.Hub
end

-- Shorten a name to `max` characters with "..." at the end. Counts bytes, which is safe for plain Roblox names.
function BoardText.clip(s: string, max: number): string
	if #s <= max then
		return s
	end
	return string.sub(s, 1, math.max(max - 3, 1)) .. "..."
end

-- "Plot 3 - Free" when nobody owns it, else the owner's display name.
function BoardText.plotLabel(index: number, owner: string?): string
	local name = if owner then string.gsub(owner, "^%s+", "") else ""
	name = string.gsub(name, "%s+$", "")
	if name == "" then
		return string.format("Plot %d - Free", index)
	end
	return BoardText.clip(name, BoardText.MAX_NAME)
end

-- 1250 -> "1,250"
function BoardText.commas(n: number): string
	local s = tostring(math.floor(n + 0.5))
	local out = s
	repeat
		s = out
		out = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
	until out == s
	return out
end

export type Ctx = {
	islandName: (string) -> string?,
	upgradeName: (string) -> string?,
}

-- One gate requirement as a short line, e.g. "1,250 coins", "30 tames", "Level 5 Fire Rate".
function BoardText.reqLine(r: any, ctx: Ctx): string
	local kind = r.kind
	if kind == "Coins" then
		return BoardText.commas(r.amount or 0) .. " coins"
	elseif kind == "Tames" then
		return string.format("%d tames", r.count or 0)
	elseif kind == "IndexSpecies" then
		local isl = ctx.islandName(r.islandId or "") or "island"
		return string.format("%d %s species", r.count or 0, isl)
	elseif kind == "Rebirths" then
		local n = r.count or 0
		return string.format("%d %s", n, if n == 1 then "rebirth" else "rebirths")
	elseif kind == "PlayerLevel" then
		return string.format("Player level %d", r.level or 1)
	elseif kind == "Upgrade" then
		local u = ctx.upgradeName(r.upgradeId or "") or "upgrade"
		return string.format("%s level %d", u, r.level or 1)
	end
	return ""
end

-- What a stage sign shows: heading "Stage 7", the stage name, and the requirement lines (empty when ungated).
function BoardText.stageSign(stage: any, ctx: Ctx): { heading: string, name: string, reqs: { string }, gated: boolean }
	local reqs: { string } = {}
	for _, r in stage.gate or {} do
		local line = BoardText.reqLine(r, ctx)
		if line ~= "" then
			table.insert(reqs, line)
		end
	end
	return { heading = string.format("Stage %d", stage.index or 0), name = stage.displayName or "", reqs = reqs, gated = #reqs > 0 }
end

-- The requirement block as one string,: "Needs 250 coins, 10 tames".
function BoardText.needsLine(reqs: { string }): string
	if #reqs == 0 then
		return "Open"
	end
	return "Needs " .. table.concat(reqs, ", ")
end

-- "H_Portal_Candy" -> "Candy"; nil for any other kit id.
function BoardText.portalIsland(kitId: string?): string?
	if not kitId then
		return nil
	end
	return string.match(kitId, "^H_Portal_(%a+)")
end

-- Which board a kit piece carries: "portal", "stage", "plot" or nil.
function BoardText.kindOf(kitId: string?): string?
	if not kitId then
		return nil
	end
	if string.find(kitId, "^H_Portal_") then
		return "portal"
	elseif string.find(kitId, "^G_Sign_Stage") then
		return "stage"
	elseif string.find(kitId, "^P_PenFence") then
		return "plot"
	end
	return nil
end

return BoardText
