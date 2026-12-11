--!strict
-- Pure data and timing for the Kaizen Games studio intro (ported from Sky Splat's "Kaizen Games loading screen v2").
-- No requires and no Roblox globals, so Lune can load it by path; KaizenIntro is the Roblox wiring.
-- Everything here is lifted unchanged from the original unless a comment says otherwise: logo pieces, the build order,
-- the bar's pacing, the break-away timings and the tile wave.

local K = {}

------------------------------------------------------------------------ logo pieces
-- Kaizen Games logo v2, uploaded 30 Nov on Cameron's account (the same ids load in any of his experiences).
-- Positions are in the 4000 x 2200 lockup space; F maps them to stage pixels (the logo is 800 x 440 on a 1280 x 720 stage).
K.F = 0.2
K.LOGO_W = 4000 * K.F
K.LOGO_H = 2200 * K.F

export type Piece = { kind: string, id: string, x: number, y: number, w: number, h: number }

K.pieces = {
	stem = { kind = "block", id = "rbxassetid://84050188656475", x = 1609, y = 263, w = 239, h = 783 },
	stem_w = { kind = "flash", id = "rbxassetid://71136604845258", x = 1609, y = 263, w = 239, h = 783 },
	leg = { kind = "block", id = "rbxassetid://127415778207387", x = 1819, y = 513, w = 520, h = 597 },
	leg_w = { kind = "flash", id = "rbxassetid://80315496532417", x = 1819, y = 513, w = 520, h = 597 },
	step1 = { kind = "block", id = "rbxassetid://89823640445518", x = 1806, y = 455, w = 239, h = 267 },
	step1_w = { kind = "flash", id = "rbxassetid://102417420022948", x = 1806, y = 455, w = 239, h = 267 },
	step2 = { kind = "block", id = "rbxassetid://102301124432308", x = 1972, y = 324, w = 239, h = 267 },
	step2_w = { kind = "flash", id = "rbxassetid://138145145213772", x = 1972, y = 324, w = 239, h = 267 },
	step3 = { kind = "block", id = "rbxassetid://140385532201976", x = 2139, y = 193, w = 239, h = 267 },
	step3_w = { kind = "flash", id = "rbxassetid://106380146957243", x = 2139, y = 193, w = 239, h = 267 },
	spark = { kind = "block", id = "rbxassetid://72340833422831", x = 2349, y = 87, w = 160, h = 189 },
	spark_w = { kind = "flash", id = "rbxassetid://134701982144415", x = 2349, y = 87, w = 160, h = 189 },
	L1_K = { kind = "letter", id = "rbxassetid://77353034735861", x = 1122, y = 1339, w = 300, h = 354 },
	L2_A = { kind = "letter", id = "rbxassetid://97841077962086", x = 1444, y = 1339, w = 347, h = 355 },
	L3_I = { kind = "letter", id = "rbxassetid://126477924823851", x = 1820, y = 1339, w = 116, h = 354 },
	L4_Z = { kind = "letter", id = "rbxassetid://96841243893675", x = 1975, y = 1343, w = 280, h = 346 },
	L5_E = { kind = "letter", id = "rbxassetid://95718308172953", x = 2283, y = 1343, w = 250, h = 346 },
	L6_N = { kind = "letter", id = "rbxassetid://81727819951021", x = 2576, y = 1339, w = 303, h = 354 },
	games = { kind = "sub", id = "rbxassetid://76753945463204", x = 1646, y = 1797, w = 710, h = 124 },
	shine = { kind = "shine", id = "rbxassetid://135381463298355", x = 1126, y = 95, w = 1749, h = 1826 },
	shadow = { kind = "shadow", id = "rbxassetid://86874315533252", x = 1573, y = 952, w = 855, h = 297 },
} :: { [string]: Piece }

K.fx = {
	glow = "rbxassetid://94033361266673",
	ring = "rbxassetid://73620834057279",
	streak = "rbxassetid://119690651206692",
	dots = "rbxassetid://96907519402941",
}

K.blocks = { "stem", "leg", "step1", "step2", "step3", "spark" }
K.letters = { "L1_K", "L2_A", "L3_I", "L4_Z", "L5_E", "L6_N" }
-- the order the mark bursts apart in the break
K.breakOrder = { "spark", "step3", "step2", "step1", "leg", "stem" }
K.blockZ = { stem = 5, leg = 5, step1 = 6, step2 = 7, step3 = 8, spark = 8 } :: { [string]: number }

-- Studio name and the status words (Sky Splat's CONNECTING / STARTING UP / LOADING INTERFACE / LOADING THE ISLANDS /
-- WARMING UP described its own game; here the intro waits on the connection and the real asset preload).
K.studioName = "Kaizen Games"
K.brandLabel = "KAIZEN GAMES"
K.stageNames = { "CONNECTING", "LOADING ASSETS" } :: { string }
K.stageWeights = { 0.2, 0.8 } :: { number }
K.readyLabel = "READY"

-- Every id the intro draws, for the preloader (the intro can then run on a warm cache).
function K.assetIds(): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = {}
	local function add(id: string)
		if not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	for _, p in K.pieces do
		add(p.id)
	end
	for _, id in K.fx do
		add(id)
	end
	table.sort(out)
	return out
end

------------------------------------------------------------------------ build order and pacing
-- The logo builds as the bar passes each mark: { share of loading, step name }.
K.build = {
	{ 0.04, "stem" },
	{ 0.14, "leg" },
	{ 0.26, "step1" },
	{ 0.36, "step2" },
	{ 0.46, "step3" },
	{ 0.58, "word" },
	{ 0.76, "games" },
	{ 0.94, "spark" },
} :: { { any } }

K.MIN_TIME = 2.5 -- so the logo build plays out
K.MAX_TIME = 7 -- never hold anyone past this; an unfinished build then finishes at once
K.BUILD_GAP = 0.16 -- least time between two build steps
K.COMPLETE_DELAY = 1.1 -- built -> "complete" (the idle shine starts)
K.FINISH_WAIT = 0.3 -- after finishing an unfinished build at the cap
K.READY_WAIT = 0.35 -- "READY" shows
K.TUCK_WAIT = 0.2 -- the anticipation tuck before the break
K.TILE_WAIT = 1.3 -- the tile wave plays out
K.REDUCED_HOLD = 1.0 -- reduced motion: the finished logo holds still
K.REDUCED_FADE = 0.35
K.CUT_FADE = 0.25 -- skipCinematics or reduced motion arriving mid-intro

-- The bar value shown is the real progress, held back so the build cannot finish before MIN_TIME.
function K.goal(real: number, t: number): number
	return math.min(math.clamp(real, 0, 1), math.max(0, (t - 0.35) / (K.MIN_TIME - 0.6)))
end

-- The same easing the original used: shown eases toward goal, snapping the last 0.002.
function K.easeShown(shown: number, goal: number, dt: number): number
	if goal > shown then
		shown += (goal - shown) * math.min(1, dt * 4)
		if goal - shown < 0.002 then
			shown = goal
		end
	end
	return math.clamp(shown, 0, 1)
end

-- Index of the next build step due (nil when none), given how many have run, the bar and the clock since the last one.
function K.nextBuild(built: number, shown: number, sinceLast: number): number?
	if built < #K.build and sinceLast > K.BUILD_GAP and shown >= (K.build[built + 1][1] :: number) then
		return built + 1
	end
	return nil
end

-- Weighted progress of the stages (each 0..1) and the stage to name (the first unfinished one).
function K.realProgress(stageDone: { number }): number
	local sum = 0
	for i, w in K.stageWeights do
		sum += w * math.clamp(stageDone[i] or 0, 0, 1)
	end
	return sum
end

function K.activeStage(stageDone: { number }): number
	for i = 1, #K.stageWeights do
		if (stageDone[i] or 0) < 1 then
			return i
		end
	end
	return #K.stageWeights
end

-- A gentle crawl inside the current stage so the bar never looks frozen (original maths, generalised to n stages).
function K.crawlProgress(stageDone: { number }, stage: number, sinceStageStart: number): number
	local w = K.stageWeights[stage]
	local done = math.clamp(stageDone[stage] or 0, 0, 1)
	local crawl = w * 0.55 * (1 - math.exp(-sinceStageStart / 5))
	return math.max(K.realProgress(stageDone), (K.realProgress(stageDone) - w * done) + math.max(w * done, crawl))
end

-- Ready to break away: built and settled, or out of patience; never before MIN_TIME.
function K.ready(t: number, shown: number, complete: boolean, held: boolean): boolean
	if held then
		return false
	end
	local go = shown >= 0.995 and complete
	if t >= K.MAX_TIME then
		go = true
	end
	return go and t >= K.MIN_TIME
end

------------------------------------------------------------------------ stage fit
-- The logo lives on a 1280 x 720 stage scaled to the screen.
function K.fit(vpX: number, vpY: number): number
	return math.clamp(math.min(vpX / 1280, vpY / 720), 0.42, 2)
end

-- The dock's small labels are sized up on a small screen so they stay at least 12 to 13 px real.
function K.dockTextSizes(dockScale: number): { status: number, brand: number }
	if dockScale <= 0 then
		return { status = 15, brand = 13 }
	end
	return { status = math.max(15, math.ceil(13 / dockScale)), brand = math.max(13, math.ceil(12 / dockScale)) }
end

------------------------------------------------------------------------ the tile wave
export type TileGrid = { tile: number, cols: number, rows: number, ox: number, oy: number, cx: number, cy: number, maxD: number }

function K.tileGrid(vpX: number, vpY: number): TileGrid
	local tile = math.max(48, math.floor(vpY / 8))
	local cols, rows = math.ceil(vpX / tile), math.ceil(vpY / tile)
	local cx, cy = vpX / 2, vpY * 0.46
	return {
		tile = tile, cols = cols, rows = rows,
		ox = (vpX - cols * tile) / 2, oy = (vpY - rows * tile) / 2,
		cx = cx, cy = cy, maxD = math.sqrt(cx * cx + cy * cy),
	}
end

-- Delay before a tile flips: 0.08 s, plus its distance from the centre across the wave (0.6 s on a full intro),
-- plus up to 0.04 s of jitter (`jitter` is 0..1).
function K.tileDelay(dist: number, maxD: number, jitter: number): number
	return 0.08 + (dist / maxD) * 0.6 + jitter * 0.04
end

-- Last tile has landed by this time (used to check the wave fits inside TILE_WAIT).
function K.tileWaveEnd(): number
	return 0.08 + 0.6 + 0.04 + 0.42
end

------------------------------------------------------------------------ mode
-- Whole-intro plan for a given mode: "full" plays everything, "reduced" holds the finished logo then fades,
-- "skip" does not play at all (rejoin or skipCinematics known up front).
function K.plan(mode: string): string
	if mode == "fast" then
		return "skip"
	elseif mode == "reduced" then
		return "reduced"
	end
	return "full"
end

return K
