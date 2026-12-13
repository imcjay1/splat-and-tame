--!strict
-- Stat tree rules the server applies (pass 4, docs/pass4_design.md section 4.2). Pure: no requires, no Roblox
-- globals, so Lune loads it by path. The shared maths (Shared/Logic/Design4) and the Config tables are passed in.
--
--   cfg = { D = Design4, tree = Config.StatTree, progression = Config.Progression }
--   profile = { level, rebirths, bonusPoints, highestStage, ranks, respecs, lastRespecAt }
--
-- Every function returns new tables and never mutates the profile: the caller persists through DataService.

local TreeLogic = {}

export type Cfg = { D: any, tree: any, progression: any }
export type Profile = {
	level: number,
	rebirths: number,
	bonusPoints: number,
	highestStage: number,
	ranks: { [string]: number },
	respecs: number,
	lastRespecAt: number,
}
export type BuyResult = { ok: boolean, code: string, reason: string?, ranks: { [string]: number }?, rank: number?, pointsLeft: number? }
export type RespecResult = { ok: boolean, code: string, readyAt: number?, cost: number?, refunded: number?, respecs: number?, pointsLeft: number? }

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

function TreeLogic.nodeById(tree: any, nodeId: any): any?
	if type(nodeId) ~= "string" then
		return nil
	end
	for _, n in tree.nodes do
		if n.id == nodeId then
			return n
		end
	end
	return nil
end

-- Stats the combat pipeline cannot read per target yet (Config.StatTree.pendingCombatStats). Their nodes show
-- "Coming soon" and the server refuses them, so nobody spends a point on something that does nothing.
function TreeLogic.pendingSet(tree: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(tree.pendingCombatStats) == "table" then
		for _, stat in tree.pendingCombatStats do
			set[stat] = true
		end
	end
	return set
end

function TreeLogic.isPending(tree: any, node: any): boolean
	return TreeLogic.pendingSet(tree)[node.stat] == true
end

-- Node ids that cannot be bought yet, in tree order (the client marks them; tests pin the count at seven).
function TreeLogic.pendingNodes(tree: any): { string }
	local set = TreeLogic.pendingSet(tree)
	local out: { string } = {}
	for _, n in tree.nodes do
		if set[n.stat] then
			table.insert(out, n.id)
		end
	end
	return out
end

-- Only known nodes, whole ranks, 1..maxRank. A save can never carry a rank the tree does not have.
function TreeLogic.cleanRanks(tree: any, ranks: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(ranks) ~= "table" then
		return out
	end
	for _, n in tree.nodes do
		local r = math.clamp(math.floor(num(ranks[n.id], 0)), 0, n.maxRank)
		if r > 0 then
			out[n.id] = r
		end
	end
	return out
end

-- total, spent, left. `left` is never negative: a save that somehow holds more ranks than points keeps them
-- (nothing is taken away) but cannot buy until the total catches up.
function TreeLogic.points(cfg: Cfg, profile: Profile): (number, number, number)
	local total = cfg.D.pointsTotal(cfg.progression, profile.level, profile.rebirths, profile.bonusPoints)
	local spent = cfg.D.pointsSpent(cfg.tree, profile.ranks)
	return total, spent, math.max(0, total - spent)
end

-- One rank of one node. featureOpen = UnlockService.isUnlocked(player, "StatTree").
-- Codes (Contracts/Remotes BuyNode): Ok, Invalid, Locked (reason Feature | Soon | Requires | Level | Stage),
-- MaxLevel, NotEnoughPoints.
function TreeLogic.buy(cfg: Cfg, profile: Profile, nodeId: any, featureOpen: boolean): BuyResult
	local node = TreeLogic.nodeById(cfg.tree, nodeId)
	if node == nil then
		return { ok = false, code = "Invalid" }
	end
	if not featureOpen then
		return { ok = false, code = "Locked", reason = "Feature" }
	end
	if TreeLogic.isPending(cfg.tree, node) then
		return { ok = false, code = "Locked", reason = "Soon" }
	end
	local ranks = TreeLogic.cleanRanks(cfg.tree, profile.ranks)
	local total = cfg.D.pointsTotal(cfg.progression, profile.level, profile.rebirths, profile.bonusPoints)
	local left = total - cfg.D.pointsSpent(cfg.tree, ranks)
	local can, why = cfg.D.canBuyNode(cfg.tree, ranks, node.id, num(profile.level, 1), num(profile.highestStage, 1), left)
	if not can then
		if why == "MaxLevel" then
			return { ok = false, code = "MaxLevel" }
		elseif why == "Points" then
			return { ok = false, code = "NotEnoughPoints" }
		elseif why == "Requires" or why == "Level" or why == "Stage" then
			return { ok = false, code = "Locked", reason = why }
		end
		return { ok = false, code = "Invalid" }
	end
	local rank = (ranks[node.id] or 0) + 1
	ranks[node.id] = rank
	return { ok = true, code = "Ok", ranks = ranks, rank = rank, pointsLeft = left - node.cost }
end

-- Coins for the NEXT respec: free for the first freeCount, then a share of the next gate, never under minCoins.
function TreeLogic.respecCost(tree: any, respecs: number, nextGateCoins: number): number
	local r = tree.respec
	if math.floor(num(respecs, 0)) < r.freeCount then
		return 0
	end
	return math.max(r.minCoins, math.floor(r.gateFraction * math.max(0, num(nextGateCoins, 0)) + 0.5))
end

-- os.time() the next respec is allowed at (0 = now). The cooldown starts at the last respec, free or paid.
function TreeLogic.respecReadyAt(tree: any, lastRespecAt: number): number
	local last = num(lastRespecAt, 0)
	if last <= 0 then
		return 0
	end
	return last + tree.respec.cooldownSeconds
end

-- Refunds every rank. Codes (Contracts/Remotes RespecTree): Ok, Invalid (nothing spent), Busy (readyAt),
-- NotEnoughCoins (cost).
function TreeLogic.respec(cfg: Cfg, profile: Profile, now: number, coins: number, nextGateCoins: number): RespecResult
	local ranks = TreeLogic.cleanRanks(cfg.tree, profile.ranks)
	local spent = cfg.D.pointsSpent(cfg.tree, ranks)
	if spent <= 0 then
		return { ok = false, code = "Invalid" }
	end
	local readyAt = TreeLogic.respecReadyAt(cfg.tree, profile.lastRespecAt)
	if now < readyAt then
		return { ok = false, code = "Busy", readyAt = readyAt }
	end
	local cost = TreeLogic.respecCost(cfg.tree, profile.respecs, nextGateCoins)
	if cost > 0 and num(coins, 0) < cost then
		return { ok = false, code = "NotEnoughCoins", cost = cost }
	end
	local total = cfg.D.pointsTotal(cfg.progression, profile.level, profile.rebirths, profile.bonusPoints)
	return {
		ok = true, code = "Ok", cost = cost, refunded = spent,
		respecs = math.floor(num(profile.respecs, 0)) + 1, pointsLeft = math.max(0, total),
	}
end

-- What CombatService.registerStatProvider("StatTree", fn) hands over: stat = (base + flat) x (1 + percent).
-- The lower six are the per-target stats of the combat follow-up; combat ignores unknown keys today and their
-- nodes cannot be bought, so they are all zero until that lands.
function TreeLogic.combatMods(stats: { [string]: number }): { [string]: { flat: number?, percent: number? } }
	local function s(name: string): number
		return math.max(0, num(stats[name], 0))
	end
	return {
		damage = { percent = s("PaintDamage") },
		fireRate = { percent = s("FireRate") },
		range = { percent = s("Range") },
		critChance = { flat = s("CritChance") },
		critMultiplier = { flat = s("CritDamage") },
		tamePower = { percent = s("TamePower") },
		alphaDamage = { percent = s("AlphaDamage") },
		splash = { flat = s("Splash") },
		fleeSlow = { flat = s("FleeSlow") },
		paintHold = { flat = s("PaintHold") },
		dodgeDown = { flat = s("DodgeDown") },
	}
end

-- A stable text of the ranks, to notice a change made behind the service's back (a dev reset, a migration).
function TreeLogic.signature(tree: any, ranks: any): string
	local parts: { string } = {}
	if type(ranks) == "table" then
		for _, n in tree.nodes do
			local r = math.floor(num(ranks[n.id], 0))
			if r > 0 then
				table.insert(parts, n.id .. "=" .. tostring(r))
			end
		end
	end
	return table.concat(parts, ";")
end

return TreeLogic
