--!strict
-- The gate moment's sequencing (pass 7, docs/ui_brand.md section 8). Pure: Theme7.flow.gateMoment comes in as `cfg`.
-- Opening a gate is ONE Present item ("gate:<stageId>") whose beats swap inside one card:
--   1. stage beat: the stage card with a row of reward tiles (the coin reward, then one per unlock);
--   2. up to cfg.maxUnlockBeats unlock beats, one per feature the gate unlocked;
--   3. a summary beat ("Also unlocked") only when there were more unlocks than unlock beats.
-- Each beat moves on by itself (stage after stageSeconds, unlock and summary after unlockAutoSeconds) or on a tap
-- once tapGuard seconds have passed, so a firing thumb cannot skip a beat unread.

local GateMoment = {}

export type Unlock = { featureId: string, title: string, body: string?, iconKey: string?, accent: string?, button: string?, onShowMe: (() -> ())?, onClose: (() -> ())? }
export type Beat = { kind: string, unlock: Unlock?, rest: { Unlock }? }
export type Tile = { kind: string, unlock: Unlock?, more: number?, text: string? }

-- How long the gate card collects the unlocks its gate raised before it may leave the stage beat (QA ui7 B2: the
-- server's FeatureUnlocked events land a few frames after StageUnlocked; some arrive just before it).
GateMoment.COLLECT_BEFORE = 1.5 -- unlocks this many seconds before the gate opened still belong to it
GateMoment.COLLECT_AFTER = 1.2 -- and this long after

-- The beats for a gate that unlocked `unlocks` (in arrival order).
function GateMoment.beats(cfg: any, unlocks: { Unlock }): { Beat }
	local out: { Beat } = { { kind = "stage" } }
	local cap = math.max(0, cfg.maxUnlockBeats or 2)
	for i, u in unlocks do
		if i > cap then
			break
		end
		table.insert(out, { kind = "unlock", unlock = u })
	end
	if #unlocks > cap then
		local rest = {}
		for i = cap + 1, #unlocks do
			table.insert(rest, unlocks[i])
		end
		table.insert(out, { kind = "summary", rest = rest })
	end
	return out
end

-- Seconds a beat stays before moving on by itself.
function GateMoment.autoSeconds(cfg: any, beat: Beat): number
	if beat.kind == "stage" then
		return cfg.stageSeconds
	end
	return cfg.unlockAutoSeconds
end

-- Is a tap at `now` allowed on a beat that started at `startedAt`?
function GateMoment.canTap(cfg: any, startedAt: number, now: number): boolean
	return now - startedAt >= cfg.tapGuard - 1e-6
end

-- Longest the moment can take with no taps at all (the queue's own limit is 30 s).
function GateMoment.worstCase(cfg: any, unlockCount: number): number
	local total = 0
	for _, b in GateMoment.beats(cfg, table.create(unlockCount, { featureId = "", title = "" })) do
		total += GateMoment.autoSeconds(cfg, b)
	end
	return total
end

-- The stage beat's reward tiles: the coin tile first (when there is a reward), then one per unlock; at most
-- `maxTiles`, the last turning into "+N more" when there are more.
-- `lines` are the stage's other rewards as text (a pet slot, a pod): they fill the row when there are no coins, so
-- the row is never empty (QA ui7 B2, gate 3).
function GateMoment.tiles(coins: number?, unlocks: { Unlock }, maxTiles: number, lines: { string }?): { Tile }
	local out: { Tile } = {}
	if coins and coins > 0 then
		table.insert(out, { kind = "coins" })
	elseif lines and lines[1] then
		table.insert(out, { kind = "line", text = lines[1] })
	end
	local room = maxTiles - #out
	for i, u in unlocks do
		if i > room then
			break
		end
		table.insert(out, { kind = "unlock", unlock = u })
	end
	if #unlocks > room and room > 0 then
		local hidden = #unlocks - room + 1
		out[#out] = { kind = "more", more = hidden }
	end
	return out
end

-- "Next: Quests" under the card: the title of the beat after `i`, or nil on the last beat.
function GateMoment.nextTitle(beats: { Beat }, i: number, summaryTitle: string): string?
	local n = beats[i + 1]
	if not n then
		return nil
	end
	if n.kind == "unlock" and n.unlock then
		return n.unlock.title
	end
	return summaryTitle
end

return GateMoment
