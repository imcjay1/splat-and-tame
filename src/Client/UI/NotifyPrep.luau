--!strict
-- Maps a server Notify (key + params) to what the UI should do. Pure: lookups are passed in.
-- Server params carry ids (islandId), never text, so names are resolved here from Config.

local NotifyPrep = {}

-- Every Copy.toasts key this module can return; DevChecks and the tests assert they exist.
NotifyPrep.toastKeys = {
	"Tamed", "IslandUnlocked", "IslandLocked", "Locked", "PenFull", "DailyGiftReady",
	"StageUnlocked", "StageFirstEntry", "ChestFound", "PetSlotGained", "PetSlotGainedOne", "PetLevelUp", "AlphaAppeared", "IslandOpensSoon",
	"InviteFriendJoined", "InviteWelcome", "IndexMilestone", "QuestComplete", "QuestClaimed", "QuestsRefreshed",
	"TeamTame", "TeamTameAssist",
	"StoreAnimal", "StoreTrialEnded", "StoreGiftIn", "StoreGiftSent", "StoreGiftBack", "LuckySplatUsed", -- robux12
}

export type Action = { kind: string, key: string?, params: { [string]: any }?, panel: string?, args: any? }
export type Ctx = {
	islandName: (string) -> string?,
	copy: any, -- Copy
	hasToast: (string) -> boolean,
	stageName: ((string) -> string?)?, -- StageId -> display name
	creatureName: ((string) -> string?)?,
	petName: ((string) -> string?)?, -- pen uid -> species name
	itemName: ((string) -> string?)?, -- robux12: Config.Products id -> display name
	coins: ((number) -> string)?, -- abbreviates a coin amount (Format.coins); plain tostring without it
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

-- Text of a reward the server granted ({ kind, coins? | minutes? | amount? }), from Copy.stage. "" when unknown.
function NotifyPrep.rewardText(reward: any, copy: any, fmt: ((number) -> string)?): string
	if type(reward) ~= "table" then
		return ""
	end
	local f = fmt or function(n: number): string
		return tostring(n)
	end
	local st = copy.stage
	if reward.kind == "Coins" and type(reward.coins) == "number" then
		return copy.render(st.rewardCoins, { coins = f(reward.coins) })
	elseif reward.kind == "LuckBoost" and type(reward.minutes) == "number" then
		return copy.render(st.rewardLuck, { minutes = reward.minutes })
	elseif reward.kind == "PetXp" and type(reward.amount) == "number" then
		return copy.render(st.rewardPetXp, { xp = f(reward.amount) })
	end
	return ""
end

-- "Sam", "Sam and Alex", "Sam, Alex and Jo". words = Copy.teamTame (sep, andWord).
function NotifyPrep.joinNames(names: { string }, words: any): string
	local n = #names
	if n == 0 then
		return ""
	elseif n == 1 then
		return names[1]
	end
	return table.concat(names, words.sep, 1, n - 1) .. words.andWord .. names[n]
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
	if type(p.productId) == "string" and ctx.itemName then
		p.item = ctx.itemName(p.productId :: string) or p.productId
	end
	if type(p.uid) == "string" and ctx.petName then
		p.pet = ctx.petName(p.uid :: string) or "Pet"
	end
	if type(p.islandId) == "string" then
		p.island = ctx.islandName(p.islandId :: string) or p.islandId
	end

	if key == "IndexMilestone" then
		-- { milestone, species, reward = { kind, coins | minutes | amount } }: the reward becomes text here
		local text = NotifyPrep.rewardText(p.reward, ctx.copy, ctx.coins)
		if text == "" or type(p.species) ~= "number" then
			return { kind = "none" }
		end
		p.reward = text
		return { kind = "toast", key = key, params = p }
	end

	if key == "TeamTame" then
		-- pass 9: names arrive as a list of display names; the joining words are UI copy
		local names: { string } = {}
		if type(p.names) == "table" then
			for _, n in p.names do
				if type(n) == "string" and n ~= "" then
					table.insert(names, n)
				end
			end
		end
		if #names == 0 then
			return { kind = "none" }
		end
		p.names = NotifyPrep.joinNames(names, ctx.copy.teamTame)
		return { kind = "toast", key = if p.assist == true then "TeamTameAssist" else "TeamTame", params = p }
	end

	if key == "PetSlotGained" and p.slots == 1 then
		key = "PetSlotGainedOne" -- "New pet slot unlocked", not "1 new pet slots" (QA pass 4, B12)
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
