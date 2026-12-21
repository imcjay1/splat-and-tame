--!strict
-- Pure text and layout rules for the world boards: hub plot signs, portal name plates and stage gate signs.
-- No Roblox globals (Lune tests load it by path). BoardPainter draws what this decides.

local BoardText = {}

BoardText.MAX_NAME = 18 -- longest owner name shown on a plot sign before it is clipped

-- Plate rectangles on the art, in studs relative to the piece pivot (bottom centre, front faces -Z). The kit entries
-- carry these as sockets (H_Portal nameplateFront, G_Sign_Stage plateFront); P_PenFence has no socket yet, so its
-- plate is measured from the def (voxel 0.5: trim plate x 21..35, y 15..18 on the z = 0 face of a 28 stud footprint).
BoardText.SOCKETS = {
	portal = { size = { 12, 3 }, centre = { 0, 25, -3 } },
	stage = { size = { 7, 4.5 }, centre = { 0, 6.75, -1.5 } },
	plot = { size = { 7, 2.2 }, centre = { 0, 8.25, -14 } }, -- P_PenFence_A plateFront (plate 7 x 2.5 studs)
	stand = { size = { 7, 4 }, centre = { 0, 7, 3.0 }, back = true }, -- O_UpgradeStand plateBack: faces +Z (SurfaceGui Face = Back)
}

-- Upgrade id -> Icons7 key of the stat picture on its board (PenSpace has none: the board draws a fence).
BoardText.STAND_ICON = { FireRate = "stat_firerate", BlasterRange = "stat_range", PetRange = "stat_range", PaintStrength = "stat_paint", PetPower = "stat_petpower" }

-- Upgrade id -> the Unlocks feature that gates its stand (Engine and Retention use the same map).
BoardText.STAND_FEATURE = { FireRate = "StandFireRate", PaintStrength = "StandPaint", BlasterRange = "StandRange", PenSpace = "StandPen", PetRange = "StandPetRange", PetPower = "StandPetPower" }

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
	stageName: ((string) -> string?)?,
}

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi" }

-- Short coin amounts for a board seen from afar: 950, 1.2K, 34M, 2.5B.
function BoardText.abbrev(n: number): string
	n = math.max(0, math.floor(n + 0.5))
	if n < 1000 then
		return tostring(n)
	end
	-- Rounds to nearest like Client/UI/Format.abbreviate, so the board and the buy card never disagree (1050 -> 1.1K).
	local i, v = 0, n :: number
	while v >= 1000 and i < #SUFFIXES do
		v /= 1000
		i += 1
	end
	local r = if v >= 100 then math.floor(v + 0.5) else math.floor(v * 10 + 0.5) / 10
	if r >= 1000 and i < #SUFFIXES then
		r = math.floor(r / 100 + 0.5) / 10
		i += 1
	end
	local t = if r >= 100 then string.format("%d", r) else string.format("%.1f", r)
	t = string.gsub(t, "%.0$", "")
	return t .. SUFFIXES[i]
end

-- "Unlocks at ..." from the server's Unlock_<feature> attribute (true open; false, "Tames:N", "Level:N", "Stage:<id>", a
-- number for a level, or free text). Returns nil when open or when the attribute says nothing yet.
function BoardText.unlockLine(attr: any, ctx: Ctx): string?
	if attr == nil or attr == true then
		return nil
	end
	if attr == false then
		return "Locked"
	end
	if type(attr) == "number" then
		return string.format("Unlocks at level %d", attr)
	end
	if type(attr) == "string" and attr ~= "" then
		local kind, rest = string.match(attr, "^(%a+):(.+)$")
		if kind == "Tames" then
			return string.format("Unlocks at %s tames", rest)
		elseif kind == "Level" then
			return string.format("Unlocks at level %s", rest)
		elseif kind == "Rebirth" then
			return string.format("Unlocks at rebirth %s", rest)
		elseif kind == "Stage" then
			local nm = if ctx.stageName then ctx.stageName(rest :: string) else nil
			return "Unlocks at " .. (nm or (rest :: string))
		elseif kind == "Island" then
			return "Unlocks at " .. (ctx.islandName(rest :: string) or (rest :: string))
		end
		return "Unlocks at " .. attr
	end
	return nil
end

BoardText.PIPS = 5 -- progress pips on a stand board

-- Filled pips out of PIPS: the level's share of the max, at least one once bought, all when maxed.
function BoardText.pips(level: number, maxLevel: number): number
	if maxLevel <= 0 then
		return 0
	end
	if level >= maxLevel then
		return BoardText.PIPS
	end
	return math.clamp(math.floor(level / maxLevel * BoardText.PIPS), if level >= 1 then 1 else 0, BoardText.PIPS - 1)
end

export type Look = { state: string, pipsOn: number, canBuy: boolean }
-- state: "locked" | "max" | "buy" (coins cover the price) | "save" (not yet). coins nil = not known (another player's).
function BoardText.standLook(level: number, maxLevel: number, cost: number?, coins: number?, locked: boolean): Look
	if locked then
		return { state = "locked", pipsOn = 0, canBuy = false }
	end
	local on = BoardText.pips(level, maxLevel)
	if level >= maxLevel or cost == nil then
		return { state = "max", pipsOn = BoardText.PIPS, canBuy = false }
	end
	local can = coins == nil or coins >= cost
	return { state = if can then "buy" else "save", pipsOn = on, canBuy = can }
end

export type StandSign = {
	name: string, locked: boolean, lockLine: string?, level: string, price: string?, isMax: boolean,
	levelNum: string, pips: number, pipsOn: number, state: string, -- state: "locked" | "max" | "buy" | "save"
}

-- What an upgrade stand board shows. `level` is the owner's level, `nextCost` the price of the next level (nil at max).
-- "Plot3" -> 3 (the Plots.PlotN model name); nil for anything else.
function BoardText.plotIndexFromName(name: string): number?
	local n = string.match(name, "^Plot(%d+)$")
	return if n then tonumber(n) else nil
end

-- The plot an instance stands on: a PlotIndex attribute on it or an ancestor, else the Plots.PlotN model's own name.
-- Pure over anything with GetAttribute / Parent / Name, so a test can walk the Hub plot structure with plain tables.
function BoardText.plotIndexOfChain(inst: any, plotsFolderName: string, indexAttr: string): number?
	local cur: any = inst
	while cur do
		local n = cur:GetAttribute(indexAttr)
		if type(n) == "number" then
			return n
		end
		local parent = cur.Parent
		if parent and parent.Name == plotsFolderName then
			return BoardText.plotIndexFromName(cur.Name)
		end
		cur = parent
	end
	return nil
end

-- The player whose plot index is `index` (nil for a free plot or no index).
function BoardText.ownerOfPlot(players: { any }, index: number?, indexAttr: string): any?
	if index == nil then
		return nil
	end
	for _, p in players do
		if p:GetAttribute(indexAttr) == index then
			return p
		end
	end
	return nil
end

-- `coins` (pass 11): the viewer's coins when the stand is theirs to buy from, else nil. It only decides buy / save.
function BoardText.standSign(name: string, level: number, maxLevel: number, nextCost: number?, unlockAttr: any, ctx: Ctx, coins: number?): StandSign
	local lockLine = BoardText.unlockLine(unlockAttr, ctx)
	local isMax = level >= maxLevel
	local look = BoardText.standLook(level, maxLevel, nextCost, coins, lockLine ~= nil)
	return {
		levelNum = if isMax then "MAX" else tostring(level),
		pips = BoardText.PIPS,
		pipsOn = look.pipsOn,
		state = look.state,
		name = name,
		locked = lockLine ~= nil,
		lockLine = lockLine,
		level = if isMax then "MAX" else string.format("Level %d", level),
		price = if isMax or nextCost == nil then nil else BoardText.abbrev(nextCost),
		isMax = isMax,
	}
end

-- The level a stand board shows (16 Dec, one source of truth). Drawn on each client: a stand on MY plot reads my
-- replicated ClientState level; a stand on another plot reads its owner's Upg_<id> player attribute; a free plot
-- (no owner) reads 1. Anything that is not a whole number >= 1 counts as 1.
-- boardq2 (17 Dec): a stand on NO plot is a shared stage-outpost stand (Workspace.Stages.<stage>.Functional.Stands,
-- four per outpost stage). Whoever looks at it buys for themselves, so it reads MY level. It used to fall through
-- to 1, which is the "Paint Power Level 1, 60 coins" Cameron kept seeing at Puffram while his panel said Lv 54.
function BoardText.standLevel(standPlot: number?, myPlot: number?, myLevel: any, ownerFound: boolean, ownerAttr: any): number
	local function lv(v: any): number
		return if type(v) == "number" and v == v and v >= 1 then math.floor(v) else 1
	end
	if standPlot == nil then
		return lv(myLevel)
	end
	if myPlot ~= nil and standPlot == myPlot then
		return lv(myLevel)
	end
	if ownerFound then
		return lv(ownerAttr)
	end
	return 1
end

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

-- Pass 11 QA2 (wordless signs): a gated stage sign is a padlock and one icon + number per requirement ("coin 640",
-- "tame 10"), never "Stage 2 / Clover Steps / Needs 640 coins". Icon keys are Icons7 keys.
local REQ_ICON = { Coins = "coin", Tames = "tame", IndexSpecies = "index", Rebirths = "rebirth", PlayerLevel = "star", Upgrade = "upgrade" }
function BoardText.stageIcons(stage: any): { { icon: string, text: string } }
	local out: { { icon: string, text: string } } = {}
	for _, r in stage.gate or {} do
		local icon = REQ_ICON[r.kind]
		if icon then
			local n = if r.kind == "Coins" then BoardText.commas(r.amount or 0) elseif r.kind == "PlayerLevel" or r.kind == "Upgrade" then tostring(r.level or 1) else tostring(r.count or 0)
			table.insert(out, { icon = icon, text = n })
		end
	end
	return out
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
