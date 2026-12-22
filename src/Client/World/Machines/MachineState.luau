--!strict
-- What a machine should be doing, apart from how it moves (premium12): sizes, nearness, beats, who stands on the podium.
-- Pure: no requires, no Roblox globals. Machines.luau feeds it the world; MachineLogic.luau turns the answer into poses.

local State = {}

-- An upgrade's size on its stand: 1, 2 from a quarter of the way, 3 from two thirds.
function State.size(level: number, maxLevel: number): number
	if maxLevel <= 1 then
		return 1
	end
	local k = (level - 1) / (maxLevel - 1)
	return if k >= 0.66 then 3 elseif k >= 0.25 then 2 else 1
end

-- 1 while the player is at the machine, fading to 0 over the next 12 studs. half: half its width.
function State.nearness(distance: number, half: number): number
	return math.clamp((half + 21 - distance) / 12, 0, 1)
end

-- Moves v toward target without a jump. Bounded, so it is safe next to poses that are functions of t.
function State.ease(v: number, target: number, dt: number, rate: number): number
	return v + (target - v) * (1 - math.exp(-math.max(dt, 0) * rate))
end

-- Did the loop pass `at` between two looks at it (seconds into the loop, before and now)?
function State.crossed(before: number, now: number, at: number): boolean
	if now >= before then
		return before < at and at <= now
	end
	return at > before or at <= now
end

-- Is a point (in the machine's own axes, from its base) standing on it?
function State.standsOn(x: number, y: number, z: number, half: number, top: number): boolean
	return math.abs(x) <= half and math.abs(z) <= half and y > top - 1 and y < top + 6
end

export type Racer = { id: number, name: string, stage: number, rebirths: number }

-- The podium: the best three here now, by stage, then rebirths, then the older account, so ties never flicker.
function State.podium(list: { Racer }): { Racer }
	local all = table.clone(list)
	table.sort(all, function(a, b)
		if a.stage ~= b.stage then
			return a.stage > b.stage
		elseif a.rebirths ~= b.rebirths then
			return a.rebirths > b.rebirths
		end
		return a.id < b.id
	end)
	return table.move(all, 1, math.min(3, #all), 1, {})
end

-- The pet to put on show: rarest, then most experienced, then by uid so it does not change on its own.
function State.bestPet(pen: any, rankOf: (rarity: string) -> number): any?
	local best: any, bestRank = nil, -1
	for _, p in if type(pen) == "table" then pen else {} do
		local r = rankOf(p.rarity)
		local better = r > bestRank
		if r == bestRank and best then
			local a, b = p.petXp or 0, best.petXp or 0
			better = a > b or (a == b and tostring(p.uid) < tostring(best.uid))
		end
		if better then
			best, bestRank = p, r
		end
	end
	return best
end

-- Little bursts on a machine's own beats: seconds into its loop, where (a spot in the spec), what it looks like.
-- ready: only while the machine's state is on.
export type Beat = { at: number, spot: string, look: string, n: number, ready: boolean? }
State.BEATS = {
	FireRate = { { at = 5.45, spot = "vent", look = "steam", n = 5 } },
	PaintStrength = { { at = 3.04, spot = "squeeze", look = "paint", n = 7 } },
	Forge = {
		{ at = 2.2, spot = "pot", look = "paint", n = 5 }, { at = 3.1, spot = "pot", look = "blue", n = 5 },
		{ at = 5.86, spot = "pot", look = "spark", n = 10 }, { at = 6.4, spot = "star", look = "gold", n = 8 },
	},
	Skill = { { at = 8.45, spot = "crown", look = "gold", n = 10 } },
	Podium123 = { { at = 5, spot = "muzzle1", look = "paint", n = 9 }, { at = 5.35, spot = "muzzle2", look = "blue", n = 9 } },
	PortalStorm = { { at = 6.08, spot = "valve1", look = "steam", n = 6 }, { at = 6.2, spot = "valve2", look = "steam", n = 6 } },
	Rebirth = { { at = 3.5, spot = "orb", look = "gold", n = 6 } },
	Gift = { { at = 2.7, spot = "mouth", look = "gold", n = 7, ready = true } },
	Luck = { { at = 5.4, spot = "cup", look = "gold", n = 6 } },
	Chest = { { at = 1.8, spot = "mouth", look = "paint", n = 4 } },
} :: { [string]: { Beat } }

return State
