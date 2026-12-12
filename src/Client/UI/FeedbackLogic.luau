--!strict
-- Pure rules behind the feedback moments (bounce boing, glider whoosh, chest VFX placement). No requires.

local FeedbackLogic = {}

-- A pad is a Part, maybe rotated, so the runtime converts the root position into the pad's local space and asks here.
-- On the pad = within the top face (plus `margin` studs sideways) and no more than `above` studs over it or `below`
-- under its top. The server's own check (BounceLogic.onPad) is a little looser; this one only drives a sound.
function FeedbackLogic.onPadLocal(lx: number, ly: number, lz: number, sx: number, sy: number, sz: number, margin: number?, above: number?): boolean
	local m = margin or 1
	local a = above or 5
	if math.abs(lx) > sx / 2 + m or math.abs(lz) > sz / 2 + m then
		return false
	end
	local top = sy / 2
	return ly >= top - 2 and ly <= top + a
end

-- Per-key cooldown by clock. try() returns true and starts the cooldown when the key is free.
export type Cooldown = { gap: number, last: { [string]: number } }
function FeedbackLogic.newCooldown(gap: number): Cooldown
	return { gap = gap, last = {} }
end
function FeedbackLogic.try(c: Cooldown, key: string, now: number): boolean
	local l = c.last[key]
	if l ~= nil and now - l < c.gap then
		return false
	end
	c.last[key] = now
	return true
end

-- Glide: the server sets GlideStart (a server time) when a glide begins. A new, positive value that differs from the
-- one already seen is a new glide. `seen` is the previous value or nil.
function FeedbackLogic.isNewGlide(seen: number?, now: any): boolean
	return type(now) == "number" and now > 0 and now ~= seen
end

-- Which chest the VFX should play on for ChestFound { stageId }: the closest chest of that stage to the player.
export type Pos = { x: number, y: number, z: number }
function FeedbackLogic.pickChest(chests: { { stageId: string, x: number, y: number, z: number } }, stageId: string, pos: Pos): number?
	local bestI: number? = nil
	local bestD = math.huge
	for i, c in chests do
		if c.stageId == stageId then
			local dx, dy, dz = c.x - pos.x, c.y - pos.y, c.z - pos.z
			local d = dx * dx + dy * dy + dz * dz
			if d < bestD then
				bestD = d
				bestI = i
			end
		end
	end
	return bestI
end

-- Chest VFX scale from the payout: a bigger chest (more coins relative to the balance) throws more sparks.
-- Returns a particle count between 14 and 40.
function FeedbackLogic.chestSparks(coins: number, balance: number): number
	local ratio = coins / math.max(balance, 1)
	return math.clamp(14 + math.floor(ratio * 60), 14, 40)
end

return FeedbackLogic
