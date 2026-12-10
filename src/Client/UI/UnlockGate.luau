--!strict
-- Decides whether an island-unlock announcement may play. A rebirth resets the islands and re-unlocks the free ones
-- straight away; announcing those on top of the REBIRTH celebration was QA 10 Dec issue 4. Pure: the caller passes
-- the clock.

local UnlockGate = {}

export type Gate = { suppressUntil: number }

-- Covers the server round trip between the hold completing and the RebirthDone reply.
UnlockGate.EXPECT_SECONDS = 6
-- Covers the 2.2 s rebirth stack plus its tail.
UnlockGate.DONE_SECONDS = 4

function UnlockGate.new(): Gate
	return { suppressUntil = -math.huge }
end

-- The player's hold completed and the Rebirth request is about to go out.
function UnlockGate.expectRebirth(g: Gate, now: number)
	g.suppressUntil = math.max(g.suppressUntil, now + UnlockGate.EXPECT_SECONDS)
end

-- The rebirth finished: the celebration is playing now.
function UnlockGate.rebirthDone(g: Gate, now: number)
	g.suppressUntil = math.max(g.suppressUntil, now + UnlockGate.DONE_SECONDS)
end

-- The rebirth request failed: unlocks are ordinary again.
function UnlockGate.cancel(g: Gate)
	g.suppressUntil = -math.huge
end

function UnlockGate.allows(g: Gate, now: number): boolean
	return now >= g.suppressUntil
end

return UnlockGate
