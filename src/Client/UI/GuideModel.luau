--!strict
-- Which 3D guide beams the player should see, and the first-chest hint. Pure: state and positions in, plain data out.
-- Roblox wiring (finding the parts, drawing beams) is Guide and ChestHint.

local GuideModel = {}

-- Goals that belong to the first minutes. While one of these is showing, the next-gate beam stays off so the player
-- follows one thing at a time.
GuideModel.onboardingGoals = {
	FirstTame = true, CrossBridge = true, Tame3 = true, BuyUpgrade = true, PenSpace = true, EquipPet = true,
} :: { [string]: boolean }

export type Beam = {
	key: string, -- Guide key: "bridge" | "gate"
	stageId: string,
	part: string, -- what to look for: "Waypoint" (stage waypoint pad) or "Gate"
	style: string, -- "bright" | "dim"
}

-- The beams for a goal. `nextLockedId` is the first locked stage (nil when every stage is open); `gateReady` says the
-- player can open it right now.
function GuideModel.beams(goalId: string, goalStageId: string?, nextLockedId: string?, gateReady: boolean): { Beam }
	local out: { Beam } = {}
	if goalId == "CrossBridge" and goalStageId then
		-- hub to Meadow_01: the Puff Bridge ends at that stage's waypoint pad
		table.insert(out, { key = "bridge", stageId = goalStageId, part = "Waypoint", style = "bright" })
		return out
	end
	if nextLockedId and not GuideModel.onboardingGoals[goalId] then
		-- before it is affordable the beam is dimmer; it brightens when one tap opens the gate
		table.insert(out, { key = "gate", stageId = nextLockedId, part = "Gate", style = if gateReady then "bright" else "dim" })
	end
	return out
end

------------------------------------------------------------------------ which stand a goal points at
export type StandCand = { key: any, x: number, z: number, outpost: boolean }

-- The stand a stand goal should name and the beam should point at: the player's own hub plot stand, or an
-- outpost stand when one is closer. cands holds the player's plot stand and every outpost stand for that
-- upgrade. Returns the winner and "hub" | "outpost". Nearest wins; a tie goes to the hub plot.
function GuideModel.pickStand(cands: { StandCand }, px: number, pz: number): (StandCand?, string)
	local best: StandCand? = nil
	local bestD = math.huge
	for _, c in cands do
		local dx, dz = c.x - px, c.z - pz
		local d = math.sqrt(dx * dx + dz * dz)
		if d < bestD or (d == bestD and best ~= nil and best.outpost and not c.outpost) then
			best, bestD = c, d
		end
	end
	return best, if best and best.outpost then "outpost" else "hub"
end

-- Beam look per style, used by Guide.set. transparency is for the crisp beam; the glow beam is fainter still.
GuideModel.styles = {
	bright = { beam = 0.25, glow = 0.75, arrowScale = 1, arrowAlpha = 0 },
	dim = { beam = 0.65, glow = 0.9, arrowScale = 0.7, arrowAlpha = 0.45 },
} :: { [string]: { beam: number, glow: number, arrowScale: number, arrowAlpha: number } }

------------------------------------------------------------------------ first-chest hint
GuideModel.CHEST_HINT_RADIUS = 40

export type ChestPos = { stageId: string, x: number, y: number, z: number }

-- The nearest chest within `radius` studs that the player could open and has not: its stage is unlocked and
-- `opened[stageId]` is not set. Returns the chest and its distance, or nil. `pos` is the player's root position.
function GuideModel.nearestChest(chests: { ChestPos }, opened: { [string]: boolean }, unlocked: { [string]: boolean }, pos: { x: number, y: number, z: number }, radius: number?): (ChestPos?, number?)
	local best: ChestPos? = nil
	local bestD = radius or GuideModel.CHEST_HINT_RADIUS
	for _, c in chests do
		if unlocked[c.stageId] == true and opened[c.stageId] ~= true then
			local dx, dy, dz = c.x - pos.x, c.y - pos.y, c.z - pos.z
			local d = math.sqrt(dx * dx + dy * dy + dz * dz)
			if d <= bestD then
				best = c
				bestD = d
			end
		end
	end
	return best, if best then bestD else nil
end

-- The hint only runs while the player has not opened many chests: it is a first-chest teaching moment, not a
-- permanent marker. After `max` chests opened it stays off.
function GuideModel.chestHintActive(opened: { [string]: boolean }, max: number): boolean
	local n = 0
	for _, v in opened do
		if v == true then
			n += 1
		end
	end
	return n < max
end

return GuideModel
