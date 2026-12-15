--!strict
-- Paint blaster tiers (pass 9, blasters9): who may buy and equip which tier, what it costs and what it adds to
-- combat. Pure: no requires, no Roblox globals; every Config table is passed in, so the server, the UI and Lune
-- share it. Data is Config.Blasters; the saved state is PlayerData.blasters { owned, equipped, seen }.
--
--   local price = BlasterTiers.price(Config, tier)                 -- coins, fixed per tier (follows the stage)
--   local ok, code = BlasterTiers.canBuy(Config, data, "Sprinkler") -- code: Ok | Invalid | Owned | Locked | NotEnoughCoins
--   local mods = BlasterTiers.combatMods(Config.Blasters, data.blasters.equipped) -- CombatService provider
--
-- `data` is anything with highestStage, coins and blasters (the saved profile or the ClientState).

local BlasterTiers = {}

export type State = { owned: { [string]: boolean }, equipped: string, seen: { [string]: boolean } }

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

function BlasterTiers.tier(cfg: any, id: any): any?
	if type(id) ~= "string" or cfg == nil then
		return nil
	end
	for _, t in cfg.tiers do
		if t.id == id then
			return t
		end
	end
	return nil
end

-- Tiers in display order.
function BlasterTiers.list(cfg: any): { any }
	local out = table.clone(cfg.tiers)
	table.sort(out, function(a, b)
		return a.order < b.order
	end)
	return out
end

function BlasterTiers.isOpen(tier: any, highestStage: any): boolean
	return tier ~= nil and math.floor(num(highestStage, 1)) >= tier.unlockStage
end

-- Coins of the gate after `order` (the same rule as EconBudget.nextGate: never below the gate of `order`; past the
-- last stage, the last gate x Economy.rewards.lastStageGrowth). tests/blasters9_tiers pins the two together.
local function gateCoins(stage: any): number
	if stage == nil or type(stage.gate) ~= "table" then
		return 0
	end
	for _, g in stage.gate do
		if g.kind == "Coins" then
			return g.amount or 0
		end
	end
	return 0
end

function BlasterTiers.nextGate(stages: { any }, economy: any, order: number): number
	local o = math.clamp(math.floor(num(order, 1)), 1, #stages)
	local nxt = stages[o + 1]
	if nxt ~= nil then
		return math.max(gateCoins(nxt), gateCoins(stages[o]))
	end
	local growth = (economy and economy.rewards and economy.rewards.lastStageGrowth) or 1.25
	return gateCoins(stages[#stages]) * growth
end

-- n rounded to `sig` significant figures (prices read as 1,200 or 45,000, never 1,237).
function BlasterTiers.roundSig(n: number, sig: number): number
	if n <= 0 then
		return 0
	end
	local digits = math.floor(math.log10(n)) + 1
	local step = 10 ^ math.max(0, digits - sig)
	return math.floor(n / step + 0.5) * step
end

-- config: the whole Config (Blasters, Stages, Economy). 0 for a free tier.
function BlasterTiers.price(config: any, tier: any): number
	if tier == nil or num(tier.priceGateShare, 0) <= 0 then
		return 0
	end
	local gate = BlasterTiers.nextGate(config.Stages, config.Economy, tier.unlockStage)
	return BlasterTiers.roundSig(tier.priceGateShare * gate, config.Blasters.priceSigFigs or 2)
end

local function owned(data: any, id: string): boolean
	local b = data and data.blasters
	return type(b) == "table" and type(b.owned) == "table" and b.owned[id] == true
end

function BlasterTiers.canBuy(config: any, data: any, id: any): (boolean, string, number)
	local tier = BlasterTiers.tier(config.Blasters, id)
	if tier == nil then
		return false, "Invalid", 0
	end
	local price = BlasterTiers.price(config, tier)
	if owned(data, tier.id) then
		return false, "Owned", price
	end
	if not BlasterTiers.isOpen(tier, data and data.highestStage) then
		return false, "Locked", price
	end
	if num(data and data.coins, 0) < price then
		return false, "NotEnoughCoins", price
	end
	return true, "Ok", price
end

function BlasterTiers.canEquip(config: any, data: any, id: any): (boolean, string)
	local tier = BlasterTiers.tier(config.Blasters, id)
	if tier == nil then
		return false, "Invalid"
	end
	if not owned(data, tier.id) and tier.id ~= config.Blasters.starter then
		return false, "Locked"
	end
	return true, "Ok"
end

-- The card state the UI shows: Equipped, Owned (tap to equip), Buy (affordable), Short (open, not enough coins),
-- Locked (stage not reached).
function BlasterTiers.status(config: any, data: any, id: string): string
	local tier = BlasterTiers.tier(config.Blasters, id)
	if tier == nil then
		return "Locked"
	end
	local b = data and data.blasters
	local equipped = if type(b) == "table" and type(b.equipped) == "string" then b.equipped else config.Blasters.starter
	if equipped == tier.id then
		return "Equipped"
	end
	if owned(data, tier.id) or tier.id == config.Blasters.starter then
		return "Owned"
	end
	if not BlasterTiers.isOpen(tier, data and data.highestStage) then
		return "Locked"
	end
	return if num(data and data.coins, 0) >= BlasterTiers.price(config, tier) then "Buy" else "Short"
end

-- What CombatService.registerStatProvider("Blasters", fn) hands over for the equipped tier.
-- stat = (base + flat) x (1 + percent): damage and fireRate are percent, splash is flat (per-target key).
function BlasterTiers.combatMods(cfg: any, equipped: any): { [string]: { flat: number?, percent: number? } }
	local tier = BlasterTiers.tier(cfg, equipped) or BlasterTiers.tier(cfg, cfg.starter)
	if tier == nil then
		return {}
	end
	return {
		damage = { percent = math.max(0, num(tier.damage, 0)) },
		fireRate = { percent = math.max(0, num(tier.fireRate, 0)) },
		splash = { flat = math.max(0, num(tier.splash, 0)) },
	}
end

-- Paint a second, against the starter (for the card's "x1.6 paint speed" line).
function BlasterTiers.paintSpeed(tier: any): number
	if tier == nil then
		return 1
	end
	return (1 + num(tier.damage, 0)) * (1 + num(tier.fireRate, 0))
end

-- A clean state from whatever was saved: the starter always owned, equipped always owned and known.
function BlasterTiers.normalise(cfg: any, b: any): State
	local out: State = { owned = {}, equipped = cfg.starter, seen = {} }
	if type(b) == "table" then
		if type(b.owned) == "table" then
			for id, v in b.owned do
				if v == true and BlasterTiers.tier(cfg, id) ~= nil then
					out.owned[id] = true
				end
			end
		end
		if type(b.seen) == "table" then
			for id, v in b.seen do
				if v == true and BlasterTiers.tier(cfg, id) ~= nil then
					out.seen[id] = true
				end
			end
		end
		if type(b.equipped) == "string" and out.owned[b.equipped] then
			out.equipped = b.equipped
		end
	end
	out.owned[cfg.starter] = true
	out.seen[cfg.starter] = true
	return out
end

-- Tiers that are open at highestStage and whose opening the player has not been shown (oldest first). The
-- starter is never announced.
function BlasterTiers.newlyOpen(cfg: any, highestStage: any, seen: any): { string }
	local out = {}
	for _, t in BlasterTiers.list(cfg) do
		if t.id ~= cfg.starter and BlasterTiers.isOpen(t, highestStage) and not (type(seen) == "table" and seen[t.id] == true) then
			table.insert(out, t.id)
		end
	end
	return out
end

-- The next tier still to open, or nil when every tier is open (the panel's "next at Meadow_12" line).
function BlasterTiers.nextLocked(cfg: any, highestStage: any): any?
	for _, t in BlasterTiers.list(cfg) do
		if not BlasterTiers.isOpen(t, highestStage) then
			return t
		end
	end
	return nil
end

-- Config problems as strings (Schema calls it through its own copy of these rules; tests call this).
function BlasterTiers.check(cfg: any, stageCount: number, caps: any): { string }
	local errs: { string } = {}
	if type(cfg) ~= "table" or type(cfg.tiers) ~= "table" or #cfg.tiers == 0 then
		return { "Blasters: tiers missing" }
	end
	local seen: { [string]: boolean } = {}
	local prev: any = nil
	for i, t in BlasterTiers.list(cfg) do
		local name = "Blasters." .. tostring(t.id)
		if type(t.id) ~= "string" or seen[t.id] then
			table.insert(errs, name .. ": id missing or repeated")
		end
		seen[t.id] = true
		if t.order ~= i then
			table.insert(errs, name .. ": orders must run 1..n")
		end
		if type(t.kitId) ~= "string" or string.sub(t.kitId, 1, 2) ~= "W_" then
			table.insert(errs, name .. ": kitId must be a W_ piece")
		end
		if not (num(t.unlockStage, 0) >= 1 and t.unlockStage <= stageCount) then
			table.insert(errs, name .. ": unlockStage out of range")
		end
		if not (num(t.priceGateShare, -1) >= 0 and t.priceGateShare <= 2) then
			table.insert(errs, name .. ": priceGateShare must be 0..2")
		end
		for _, k in { "damage", "fireRate", "splash" } do
			if not (num(t[k], -1) >= 0 and t[k] <= 3) then
				table.insert(errs, name .. ": " .. k .. " must be 0..3")
			end
		end
		if caps and num(t.splash, 0) > num(caps.splash, math.huge) then
			table.insert(errs, name .. ": splash over Combat.blaster.targetCaps.splash")
		end
		if prev then
			if t.unlockStage <= prev.unlockStage then
				table.insert(errs, name .. ": unlockStage must rise tier by tier")
			end
			if BlasterTiers.paintSpeed(t) <= BlasterTiers.paintSpeed(prev) then
				table.insert(errs, name .. ": each tier must paint faster than the last")
			end
		end
		prev = t
	end
	local starter = BlasterTiers.tier(cfg, cfg.starter)
	if starter == nil or starter.order ~= 1 or starter.priceGateShare ~= 0 or starter.unlockStage ~= 1 then
		table.insert(errs, "Blasters.starter must be the free tier 1, open at stage 1")
	end
	if not (num(cfg.holdScale, 0) > 0 and cfg.holdScale <= 2) then
		table.insert(errs, "Blasters.holdScale must be 0..2")
	end
	return errs
end

return BlasterTiers
