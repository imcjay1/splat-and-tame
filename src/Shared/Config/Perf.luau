--!strict
-- Performance budgets (pass 9, mobile first: low-end phones must stay smooth). Read by the server (patch batching,
-- creature update rate by distance) and pinned by tests/perf_budget.spec.luau, so a change here is a conscious
-- trade between smoothness and network or CPU cost. docs/perf9.md has the audit behind each number.

export type Perf = {
	-- StatePatch: at most one send per player every this many seconds. The first change after a quiet spell still
	-- goes out on the next frame (leading edge), so a purchase feels instant; a burst (auto-tag and pets taming
	-- several creatures, a level-up with its XP, quests and pen) is merged into one send per window.
	statePatchMinInterval: number,
	-- Server creature motion by distance to the nearest player (2D, studs). Inside farStuds a creature moves on
	-- every bucket pass (about 20 Hz); beyond it on every farDivisor-th pass; beyond idleStuds (no client is near
	-- enough to see it in detail) on every idleDivisor-th pass. Golden Flock members on their sweep and creatures
	-- that a player has painted always run at the full rate. Movement is dt-based, so a slower creature covers the
	-- same ground; clients ease every pose (Blaster/PoseSmoother).
	creatureLod: { farStuds: number, farDivisor: number, idleStuds: number, idleDivisor: number },
	-- Client per-frame handler budget: the most RenderStepped, Heartbeat, Stepped and BindToRenderStep connections
	-- src/Client may make (tests/perf_budget.spec.luau counts them). Raise it only with a line in docs/perf9.md.
	maxFrameHandlers: number,
}

local Perf: Perf = {
	statePatchMinInterval = 0.1, -- 10 sends a second at most (it was one per frame: up to 60)
	creatureLod = {
		farStuds = 200, -- past the longest blaster reach (40 + 8 x 11 = 128 studs, plus tree Reach and slack)
		farDivisor = 3, -- about 6.7 Hz
		idleStuds = 520, -- past the streaming target radius (World.Streaming.targetRadius 384)
		idleDivisor = 10, -- 2 Hz: kept moving so it is not frozen mid-step when someone arrives
	},
	maxFrameHandlers = 55,
}

return Perf
