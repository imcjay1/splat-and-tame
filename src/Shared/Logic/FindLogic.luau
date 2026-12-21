--!strict
-- Finding things again (pass 11, W5). Pure rules, no requires: Lune tests load it by path.
--   * pins: which unlocked altars and stands the Map shows, per stage
--   * nearest: the closest altar or stand to a spot, for the "take me there" arrow
--   * pips / standLook / altarLook: what a premium board shows (big level, progress pips, price, state)
-- Anything that needs Roblox (finding the models, drawing, the arrow) is Client/UI/FindThings and BoardPainter.

local FindLogic = {}

FindLogic.FEATURE = "map_pins" -- FeatureGate id (W1 owns the gate; callers pcall it)

export type Pin = { stageId: string, kind: string } -- kind: "altar" | "stand"
export type Pos = { x: number, z: number, key: any }

local function hasMechanic(stage: any, name: string): boolean
	for _, m in stage.mechanics or {} do
		if m == name then
			return true
		end
	end
	return false
end

-- Every altar and stand pin for the stages the player has unlocked, in stage order. An altar sits on any stage with an
-- eggId; the outpost stands (four per outpost) sit on stages with the Outpost mechanic.
function FindLogic.pins(stages: { any }, isUnlocked: (string) -> boolean): { Pin }
	local out: { Pin } = {}
	for _, s in stages do
		if isUnlocked(s.id) then
			if s.eggId then
				table.insert(out, { stageId = s.id, kind = "altar" })
			end
			if hasMechanic(s, "Outpost") then
				table.insert(out, { stageId = s.id, kind = "stand" })
			end
		end
	end
	return out
end

function FindLogic.pinsFor(pins: { Pin }, stageId: string): { altar: boolean, stand: boolean }
	local r = { altar = false, stand = false }
	for _, p in pins do
		if p.stageId == stageId then
			if p.kind == "altar" then
				r.altar = true
			else
				r.stand = true
			end
		end
	end
	return r
end

-- The nearest candidate to (x, z); nil when the list is empty.
function FindLogic.nearest(x: number, z: number, cands: { Pos }): Pos?
	local best: Pos? = nil
	local bestD = math.huge
	for _, c in cands do
		local d = (c.x - x) ^ 2 + (c.z - z) ^ 2
		if d < bestD then
			best, bestD = c, d
		end
	end
	return best
end

local function sig2(x: number): number
	if x <= 0 then
		return x
	end
	local p = 10 ^ (math.floor(math.log10(x)) - 1)
	return math.floor(x / p + 0.5) * p
end

-- The altar's egg price like the panel and the server: a stage egg's own price, else the island pod at
-- priceGateFraction x the stage's coin gate (two significant figures), never below the pod's own price.
function FindLogic.altarPrice(stage: any, stageEggById: any, eggById: any, gateFraction: number): number?
	local se = stageEggById[stage.eggId]
	if se then
		return se.price
	end
	local pod = eggById[stage.eggId]
	if not pod then
		return nil
	end
	local gate = 0
	for _, g in stage.gate or {} do
		if g.kind == "Coins" then
			gate = g.amount
		end
	end
	return math.max(pod.price, sig2(gateFraction * gate))
end

-- "open" (I can afford one), "save" (not yet), "locked" (stage not unlocked)
function FindLogic.altarLook(price: number?, coins: number, unlocked: boolean): string
	if not unlocked then
		return "locked"
	end
	if price == nil or coins < price then
		return "save"
	end
	return "open"
end

return FindLogic
