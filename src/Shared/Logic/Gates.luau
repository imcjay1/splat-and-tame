--!strict
-- Stage gate rules (world spec 3.6 and 4.5). Pure: the stage row, the player's numbers and the creature
-- list are passed in. The runtime (Engine) turns the result into UnlockStage / getStageStatus answers,
-- and Handlers adds the distance check with real parts (using distanceToBox below).
--
-- Rules: the previous stage (order - 1) must be unlocked; every requirement in `gate` must hold; only
-- the Coins requirement is spent. `missing` lists the unmet NON-coin requirements: coins are reported
-- through coinCost so the UI can compare them with the live balance, and so "Locked" (a requirement
-- unmet) stays distinct from "NotEnoughCoins" (only coins short).

export type Requirement = {
	kind: string,
	amount: number?,
	count: number?,
	islandId: string?,
	upgradeId: string?,
	level: number?,
}
export type Stage = { id: string, order: number, gate: { Requirement } }
export type Creature = { id: string, rarity: string, island: string? }
export type Player = {
	coins: number,
	tames: number, -- lifetime tames (stats.tames)
	rebirths: number,
	upgrades: { [string]: number },
	index: { [string]: { count: number } },
	stages: { [string]: boolean },
	level: number?, -- pass 4: PlayerData.level (nil reads as 1)
}
export type Status = {
	previousUnlocked: boolean,
	requirementsMet: boolean, -- previous unlocked and every non-coin requirement met
	coinCost: number,
	canAfford: boolean,
	missing: { Requirement },
}

local Gates = {}

-- Rarities that count for Index set requirements (Mythic and Secret roll on any island).
local SET_RARITIES: { [string]: boolean } = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }

function Gates.indexSpeciesCount(creatures: { Creature }, islandId: string, index: { [string]: { count: number } }): number
	local n = 0
	for _, c in creatures do
		if c.island == islandId and SET_RARITIES[c.rarity] then
			local e = index[c.id]
			if e ~= nil and e.count >= 1 then
				n += 1
			end
		end
	end
	return n
end

function Gates.coinCost(stage: Stage): number
	for _, g in stage.gate do
		if g.kind == "Coins" then
			return g.amount or 0
		end
	end
	return 0
end

-- Non-coin requirements only (Coins is handled by status().coinCost).
function Gates.requirementMet(req: Requirement, p: Player, creatures: { Creature }): boolean
	local kind = req.kind
	if kind == "Tames" then
		return p.tames >= (req.count or math.huge)
	elseif kind == "Rebirths" then
		return p.rebirths >= (req.count or math.huge)
	elseif kind == "IndexSpecies" then
		return Gates.indexSpeciesCount(creatures, req.islandId or "", p.index) >= (req.count or math.huge)
	elseif kind == "Upgrade" then
		return (p.upgrades[req.upgradeId or ""] or 1) >= (req.level or math.huge)
	elseif kind == "PlayerLevel" then
		-- pass 4: the island gates and every 5th stage need a player level, so coins alone (a gift, a pass, a
		-- long offline stack) never open them. A requirement without a level never opens.
		return (p.level or 1) >= (req.level or math.huge)
	elseif kind == "Coins" then
		return p.coins >= (req.amount or math.huge)
	end
	return false -- unknown kinds never open a gate
end

-- previousStageId: the id of order - 1, or nil for the first stage.
function Gates.status(stage: Stage, previousStageId: string?, p: Player, creatures: { Creature }): Status
	local previousUnlocked = previousStageId == nil or p.stages[previousStageId] == true
	local missing: { Requirement } = {}
	for _, g in stage.gate do
		if g.kind ~= "Coins" and not Gates.requirementMet(g, p, creatures) then
			table.insert(missing, g)
		end
	end
	local cost = Gates.coinCost(stage)
	return {
		previousUnlocked = previousUnlocked,
		requirementsMet = previousUnlocked and #missing == 0,
		coinCost = cost,
		canAfford = p.coins >= cost,
		missing = missing,
	}
end

-- How far short of the coin cost the player is, 0..1 (GateStuck: offered below 50 percent held).
function Gates.coinsShortFraction(coins: number, cost: number): number
	if cost <= 0 then
		return 0
	end
	return math.max(0, math.min(1, 1 - coins / cost))
end

-- Distance from a point (in the box's local space) to the surface of a box with the given half sizes.
-- 0 inside. Handlers feeds it part:CFrame:PointToObjectSpace(rootPosition) and part.Size / 2, so a big
-- gate or altar is judged from its edge, not its centre.
function Gates.distanceToBox(rel: { x: number, y: number, z: number }, half: { x: number, y: number, z: number }): number
	local dx = math.max(math.abs(rel.x) - half.x, 0)
	local dy = math.max(math.abs(rel.y) - half.y, 0)
	local dz = math.max(math.abs(rel.z) - half.z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Gates.withinRange(distance: number?, radius: number): boolean
	return distance ~= nil and distance == distance and distance <= radius
end

return Gates
