--!strict
-- Maps a server Notify (key + params) to what the UI should do. Pure: lookups are passed in.
-- Server params carry ids (islandId), never text, so names are resolved here from Config.

local NotifyPrep = {}

-- Every Copy.toasts key this module can return; DevChecks and the tests assert they exist.
NotifyPrep.toastKeys = {
	"Tamed", "IslandUnlocked", "IslandLocked", "Locked", "PenFull", "DailyGiftReady",
	"StageUnlocked", "StageFirstEntry", "ChestFound", "PetSlotGained", "PetLevelUp", "AlphaAppeared", "IslandOpensSoon", "GateStuckOffer",
	"InviteFriendJoined", "InviteWelcome",
}

export type Action = { kind: string, key: string?, params: { [string]: any }?, panel: string?, args: any? }
export type Ctx = {
	islandName: (string) -> string?,
	copy: any, -- Copy
	hasToast: (string) -> boolean,
	stageName: ((string) -> string?)?, -- StageId -> display name
	creatureName: ((string) -> string?)?,
	petName: ((string) -> string?)?, -- pen uid -> species name
}

local function render(copy: any, template: string, params: { [string]: any }): string
	return copy.render(template, params)
end

-- TameResult -> toast (key + params). creatureId rides along so the toast draws the creature icon.
function NotifyPrep.tameToast(result: any, creatureName: (string) -> string?): Action?
	if type(result) ~= "table" or type(result.creatureId) ~= "string" then
		return nil
	end
	return { kind = "toast", key = "Tamed", params = { creature = creatureName(result.creatureId) or result.creatureId, creatureId = result.creatureId } }
end

function NotifyPrep.prepare(key: string, params: { [string]: any }?, ctx: Ctx): Action
	local p: { [string]: any } = if params then table.clone(params) else {}
	local islandId = p.islandId
	if type(islandId) == "string" then
		p.island = ctx.islandName(islandId) or islandId
	end

	local stageId = p.stageId
	if type(stageId) == "string" and ctx.stageName then
		p.stage = ctx.stageName(stageId) or stageId
	end
	if type(p.creatureId) == "string" and ctx.creatureName then
		p.creature = ctx.creatureName(p.creatureId :: string) or p.creatureId
	end
	if type(p.uid) == "string" and ctx.petName then
		p.pet = ctx.petName(p.uid :: string) or "Pet"
	end
	if type(p.islandId) == "string" then
		p.island = ctx.islandName(p.islandId :: string) or p.islandId
	end

	if key == "StageFirstEntry" and type(stageId) == "string" then
		return { kind = "stageEntry", params = p } -- the big banner replaces the toast
	elseif key == "IslandUnlockOffer" then
		return { kind = "panel", panel = "unlock", args = { islandId = islandId, coins = p.coins } }
	elseif key == "OfflineEarnings" then
		return { kind = "panel", panel = "offline" } -- the popup reads the pending amount from state
	elseif key == "IslandLocked" then
		local needs: { string } = {}
		if type(p.tames) == "number" and p.tames > 0 then
			table.insert(needs, render(ctx.copy, ctx.copy.needs.tames, { n = p.tames }))
		end
		if type(p.blasterRangeLevel) == "number" and p.blasterRangeLevel > 1 then
			table.insert(needs, render(ctx.copy, ctx.copy.needs.range, { n = p.blasterRangeLevel }))
		end
		if #needs == 0 then
			return { kind = "toast", key = "Locked" }
		end
		p.needs = table.concat(needs, ctx.copy.needs.join)
		return { kind = "toast", key = key, params = p }
	end
	if ctx.hasToast(key) then
		return { kind = "toast", key = key, params = p }
	end
	return { kind = "none" }
end

return NotifyPrep
