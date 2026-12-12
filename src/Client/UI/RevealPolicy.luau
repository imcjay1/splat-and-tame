--!strict
-- When a tame reveal may take over the screen. Pure: rank, whether a panel is open and the clock in, a verdict out.
--
-- QA: with Auto Tag a "COMMON Puff Bun" card and toast repeated every few seconds, covered the Shop title and tabs
-- and closed the open panel under the player. Rules:
--   * a panel is open: Common and Uncommon only count up (one small counter toast, no card, no per-tame toast);
--     Rare and above wait until the panel closes, then play in order (capped; overflow joins the counter).
--   * no panel: a Common plays its card at most once per COMMON_WINDOW; the ones in between count up.
--   * everything above Common always plays when no panel is open.

local RevealPolicy = {}

RevealPolicy.COMMON_WINDOW = 12 -- seconds between full Common cards
RevealPolicy.DEFER_RANK = 3 -- Rare and above are queued behind an open panel, never dropped
RevealPolicy.DEFER_CAP = 8
RevealPolicy.FLUSH_QUIET = 1.5 -- counter toast shows after this long without a new counted tame
RevealPolicy.FLUSH_MAX = 6 -- ...and never waits longer than this from the first

export type State = {
	lastCommonCard: number?,
	counted: number,
	firstCountAt: number,
	lastCountAt: number,
}

function RevealPolicy.new(): State
	return { lastCommonCard = nil, counted = 0, firstCountAt = 0, lastCountAt = 0 }
end

-- A tame that only counts up when it is common: an ordinary Tag tame with no finish that is not new to the Index and
-- fits the pen. Anything else is news the player should see, so it is queued (panel open) or played, never counted.
function RevealPolicy.isPlain(result: any): boolean
	return type(result) == "table" and result.isNewToIndex ~= true and result.penFull ~= true
		and result.source == "Tag" and (result.finish == nil or result.finish == "None")
end

-- Cinematics.play is reachable from three places: UI.client (after `decide`), the Panels hooks (a purchase the player just
-- made) and BlasterController, which forwards every TameResult on its own. The last one used to bypass this policy, so an
-- Auto Tag Common played its card over an open Shop (QA round 2). While the UI owns reveals, only an approved call plays.
function RevealPolicy.mayPlay(uiOwnsReveals: boolean, approved: boolean?): boolean
	return approved == true or not uiOwnsReveals
end

-- "play" | "defer" | "count". `now` is os.clock().
function RevealPolicy.decide(s: State, rank: number, panelOpen: boolean, now: number, plain: boolean?): string
	local ordinary = plain ~= false
	if panelOpen then
		return if rank >= RevealPolicy.DEFER_RANK or not ordinary then "defer" else "count"
	end
	if rank <= 1 and ordinary then
		local last = s.lastCommonCard
		if last ~= nil and now - last < RevealPolicy.COMMON_WINDOW then
			return "count"
		end
		s.lastCommonCard = now
	end
	return "play"
end

function RevealPolicy.addCount(s: State, now: number, n: number?)
	if s.counted == 0 then
		s.firstCountAt = now
	end
	s.counted += n or 1
	s.lastCountAt = now
end

-- Returns how many tames the counter toast should report now (and resets), or 0 when it is not time yet.
function RevealPolicy.flush(s: State, now: number): number
	if s.counted == 0 then
		return 0
	end
	if now - s.lastCountAt >= RevealPolicy.FLUSH_QUIET or now - s.firstCountAt >= RevealPolicy.FLUSH_MAX then
		local n = s.counted
		s.counted = 0
		return n
	end
	return 0
end

-- Adds a deferred reveal; returns the oldest one pushed out when the cap is exceeded (it joins the counter).
function RevealPolicy.defer(list: { any }, item: any): any?
	table.insert(list, item)
	if #list > RevealPolicy.DEFER_CAP then
		return table.remove(list, 1)
	end
	return nil
end

return RevealPolicy
