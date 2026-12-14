--!strict
-- Pure view-models for the Pets panel: levels from XP, trait values, the equip grid order and the slot row. Config is
-- passed in (Config.Pets, Config.CreatureById, Config.RarityById, the stage list) so Lune can test it. The server owns
-- the real numbers (PetMath); this only mirrors the documented formulas to show them.

local PetView = {}

export type Level = { level: number, into: number, need: number, ratio: number, max: boolean }

-- XP to go from level L to L+1 = xpBase + xpStep x L. petXp is lifetime XP.
function PetView.level(petXp: number, cfg: any): Level
	local level = 1
	local left = math.max(0, petXp)
	while level < cfg.maxLevel do
		local need = cfg.xpBase + cfg.xpStep * level
		if left < need then
			return { level = level, into = left, need = need, ratio = left / need, max = false }
		end
		left -= need
		level += 1
	end
	return { level = level, into = 0, need = 0, ratio = 1, max = true }
end

-- traitBase[rarity] x finishMultiplier[finish] x (1 + levelBonus x (level - 1)) x island tier (cfg.islandTier[islandId],
-- 1 when unknown), the same as Shared/Logic/PetMath.traitValue.
function PetView.traitValue(rarity: string, finish: string, level: number, cfg: any, islandId: string?): number
	local base = cfg.traitBase[rarity] or 0
	local fin = cfg.finishMultiplier[finish] or 1
	local tier = 1
	local tiers = cfg.islandTier
	if tiers ~= nil and islandId ~= nil then
		local v = tiers[islandId]
		if type(v) == "number" and v == v and v > 0 then
			tier = v
		end
	end
	return base * fin * (1 + cfg.levelBonus * (level - 1)) * tier
end

export type Row = {
	uid: string, creatureId: string, name: string, rarity: string, rank: number, finish: string,
	trait: string, value: number, level: number, ratio: number, maxLevel: boolean, equipped: boolean,
}

-- Every pen creature as a pet row: equipped first is NOT applied (the grid shows one list); sorted by trait value, then
-- rarity rank, then uid so the order is stable between renders.
function PetView.rows(state: any, cfg: any, creatureById: { [string]: any }, rarityById: { [string]: any }): { Row }
	local equipped: { [string]: boolean } = {}
	for _, uid in (state.pets and state.pets.equipped) or {} do
		equipped[uid] = true
	end
	local out: { Row } = {}
	for _, p in state.pen or {} do
		local c = creatureById[p.creatureId]
		local r = rarityById[p.rarity]
		if c and r then
			local lv = PetView.level(p.petXp or 0, cfg)
			table.insert(out, {
				uid = p.uid, creatureId = p.creatureId, name = c.displayName, rarity = p.rarity, rank = r.rank, finish = p.finish or "None",
				trait = c.petTrait, value = PetView.traitValue(p.rarity, p.finish or "None", lv.level, cfg, p.islandId), level = lv.level,
				ratio = lv.ratio, maxLevel = lv.max, equipped = equipped[p.uid] == true,
			})
		end
	end
	table.sort(out, function(a, b)
		if math.abs(a.value - b.value) > 1e-9 then
			return a.value > b.value
		end
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.uid < b.uid
	end)
	return out
end

export type Slot = {
	index: number, status: string, -- "equipped" | "empty" | "locked"
	uid: string?,
	unlock: string?, -- locked: "stage" or "pass"
	stage: any?, -- locked by a stage: that stage (the one whose first entry grants this slot)
}

-- Stages that grant a PetSlot on first entry, in unlock order.
function PetView.slotStages(stages: { any }): { any }
	local list = {}
	for _, s in stages do
		for _, r in s.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(list, s)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

-- slotsMax stage slots (the first `pets.slots` are earned) then passSlots pass slots (open when the pass is owned).
-- Equipped pets fill open slots left to right.
function PetView.slots(state: any, cfg: any, stages: { any }): { Slot }
	local earned = (state.pets and state.pets.slots) or 0
	local passOwned = state.passes ~= nil and state.passes[cfg.passProductId] == true
	local equipped = (state.pets and state.pets.equipped) or {}
	local stageList = PetView.slotStages(stages)
	local out: { Slot } = {}
	local used = 0
	for i = 1, cfg.slotsMax + cfg.passSlots do
		local open: boolean
		local slot: Slot = { index = i, status = "locked" }
		if i <= cfg.slotsMax then
			open = i <= earned
			if not open then
				slot.unlock = "stage"
				slot.stage = stageList[i]
			end
		else
			open = passOwned
			if not open then
				slot.unlock = "pass"
			end
		end
		if open then
			used += 1
			local uid = equipped[used]
			slot.status = if uid then "equipped" else "empty"
			slot.uid = uid
		end
		table.insert(out, slot)
	end
	return out
end

-- Slots open right now.
function PetView.openSlots(slots: { Slot }): number
	local n = 0
	for _, s in slots do
		if s.status ~= "locked" then
			n += 1
		end
	end
	return n
end

-- Text for a locked slot's caption. `stageName` and `copy` templates are passed in: copy.slotStage "Stage {n}" etc.
function PetView.slotLabel(slot: Slot, copy: { slotStage: string, slotPass: string, slotEmpty: string, slotLocked: string }): string
	if slot.status == "empty" then
		return copy.slotEmpty
	elseif slot.status == "locked" then
		if slot.unlock == "pass" then
			return copy.slotPass
		elseif slot.stage then
			return (string.gsub(copy.slotStage, "{n}", tostring(slot.stage.order)))
		end
		return copy.slotLocked
	end
	return ""
end

export type Buff = { trait: string, value: number, cap: number, atCap: boolean }

-- petBuffs in UI order, each with its cap.
function PetView.buffs(petBuffs: { [string]: number }?, cfg: any): { Buff }
	local out: { Buff } = {}
	local b = petBuffs or {}
	for _, trait in cfg.traits do
		local v = b[trait] or 0
		local cap = cfg.caps[trait] or 0
		table.insert(out, { trait = trait, value = v, cap = cap, atCap = cap > 0 and v >= cap - 1e-9 })
	end
	return out
end

-- Trait icon key (Assets glyph names).
PetView.traitIcon = { Paint = "stat_paint", Coins = "stat_coins", Luck = "stat_luck", Speed = "stat_speed", Reach = "stat_range" } :: { [string]: string }

return PetView
