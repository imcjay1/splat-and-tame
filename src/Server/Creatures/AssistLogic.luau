--!strict
-- Team Tame (pass 9, docs/retention9.md R7): who else gets a creature when it is tamed. Pure: no requires and no
-- Roblox globals, times are os.clock() seconds passed in, config is Config.Combat.assist.
--
-- The old rule gave the tame to the last hitter only, so in 8-player servers an Epic painted for 30 s could be
-- sniped with one shot, and the Golden Flock was a sniping race. Now the finisher still gets the tame, and every
-- other player who did a real share of the work gets the creature too.
--
-- Contribution: a ledger per creature of each player's paint (fractions of the full bar). A player's paint holds
-- for graceSeconds after their last hit, then halves every halfLifeSeconds until they paint again, so someone who
-- walks away loses their share while the others keep painting. When nobody paints and the whole bar fades, every
-- entry is scaled with it (scale), so shares stay true to the paint on the creature.
--
-- Anti-abuse: only "active" hits count towards qualifying (a hand-fired shot, or an Auto Tag shot by a player who
-- moved recently; the runtime decides). A helper needs minHits active hits, at least minPaint of the bar, a last
-- active hit within recentSeconds of the tame, and at least `share` of the paint. Pet hits and splash add paint
-- but are never hits on their own, so pets left running next to an AFK owner cannot qualify them.

local AssistLogic = {}

export type Cfg = {
	enabled: boolean,
	share: number,
	minPaint: number,
	minHits: number,
	recentSeconds: number,
	activeSeconds: number,
	graceSeconds: number,
	halfLifeSeconds: number,
	rangeStuds: number,
	maxPlayers: number,
	maxPlayersRare: number,
	rareMinRank: number,
	flockCoinScale: number,
}

export type Entry = {
	paint: number, -- paint at lastAt (before the player's own fade)
	lastAt: number, -- last hit of any kind
	hits: number, -- active hits
	lastActiveAt: number, -- last active hit; -math.huge before the first
}

export type Ledger = { [number]: Entry }

export type Verdict = {
	userId: number,
	share: number,
	paint: number, -- effective paint at the tame
	hits: number,
	ok: boolean,
	reason: string?, -- why a player at or above `share` did not qualify: "Hits" | "Paint" | "Idle" | "Away" | "Cap"
}

function AssistLogic.new(): Ledger
	return {}
end

-- Fraction of a player's paint still counted `since` seconds after their last hit.
function AssistLogic.keep(since: number, cfg: Cfg): number
	if since <= cfg.graceSeconds then
		return 1
	end
	if cfg.halfLifeSeconds <= 0 then
		return 0
	end
	return 0.5 ^ ((since - cfg.graceSeconds) / cfg.halfLifeSeconds)
end

-- The paint this entry counts for at `now`.
function AssistLogic.effective(e: Entry, now: number, cfg: Cfg): number
	return e.paint * AssistLogic.keep(now - e.lastAt, cfg)
end

-- A hit of `amount` paint (the bar fraction the hit actually added) by userId. active: the hit counts towards
-- minHits (see the module comment). Folds the player's own fade in first, so painting again stops it.
function AssistLogic.add(ledger: Ledger, userId: number, amount: number, now: number, active: boolean, cfg: Cfg)
	local e = ledger[userId]
	if not e then
		e = { paint = 0, lastAt = now, hits = 0, lastActiveAt = -math.huge }
		ledger[userId] = e
	end
	e.paint = AssistLogic.effective(e, now, cfg) + math.max(0, amount)
	e.lastAt = now
	if active then
		e.hits += 1
		e.lastActiveAt = now
	end
end

-- The creature's whole bar faded by factor k (nobody painting): every entry fades with it. k <= 0 clears.
function AssistLogic.scale(ledger: Ledger, k: number)
	if k <= 0 then
		table.clear(ledger)
		return
	end
	for _, e in ledger do
		e.paint *= k
	end
end

-- Effective paint and share per player at `now`. Shares sum to 1 when anyone has paint left.
function AssistLogic.shares(ledger: Ledger, now: number, cfg: Cfg): ({ [number]: number }, { [number]: number })
	local eff: { [number]: number } = {}
	local total = 0
	for userId, e in ledger do
		local p = AssistLogic.effective(e, now, cfg)
		eff[userId] = p
		total += p
	end
	local shares: { [number]: number } = {}
	for userId, p in eff do
		shares[userId] = if total > 0 then p / total else 0
	end
	return shares, eff
end

-- Most helpers this tame may have.
function AssistLogic.cap(cfg: Cfg, rarityRank: number, isFlock: boolean): number
	if isFlock or rarityRank >= cfg.rareMinRank then
		return cfg.maxPlayersRare
	end
	return cfg.maxPlayers
end

-- Helpers for a tame finished by finisherId at `now`. eligible(userId) is the runtime's check that the player is
-- still in the server, in range and allowed to tag the creature (false = "Away"). Returns the qualified helpers
-- (highest share first, at most `cap`), and every player at or above `share` who was turned down, with the reason
-- (for analytics and tuning). The finisher is never in either list.
function AssistLogic.qualify(ledger: Ledger, finisherId: number, now: number, cfg: Cfg, cap: number, eligible: ((number) -> boolean)?): ({ Verdict }, { Verdict })
	local yes: { Verdict } = {}
	local no: { Verdict } = {}
	if not cfg.enabled then
		return yes, no
	end
	local shares, eff = AssistLogic.shares(ledger, now, cfg)
	local cands: { Verdict } = {}
	for userId, share in shares do
		if userId ~= finisherId and share >= cfg.share - 1e-9 then
			local e = ledger[userId]
			local v: Verdict = { userId = userId, share = share, paint = eff[userId], hits = e.hits, ok = false, reason = nil }
			if e.hits < cfg.minHits then
				v.reason = "Hits"
			elseif eff[userId] < cfg.minPaint - 1e-9 then
				v.reason = "Paint"
			elseif now - e.lastActiveAt > cfg.recentSeconds then
				v.reason = "Idle"
			elseif eligible and not eligible(userId) then
				v.reason = "Away"
			else
				v.ok = true
			end
			table.insert(cands, v)
		end
	end
	table.sort(cands, function(a, b)
		if a.share ~= b.share then
			return a.share > b.share
		end
		return a.userId < b.userId
	end)
	for _, v in cands do
		if v.ok and #yes < cap then
			table.insert(yes, v)
		elseif v.ok then
			v.ok = false
			v.reason = "Cap"
			table.insert(no, v)
		else
			table.insert(no, v)
		end
	end
	return yes, no
end

-- Is a blaster hit "active"? manualShotAt: the player's last hand-fired shot (the FireShot remote); movedAt: the
-- last time their character moved. A hand shot lands up to maxTravel seconds after it is fired.
function AssistLogic.isActive(now: number, manualShotAt: number?, movedAt: number?, maxTravel: number, cfg: Cfg): boolean
	if manualShotAt ~= nil and now - manualShotAt <= maxTravel + 1 then
		return true
	end
	return movedAt ~= nil and now - movedAt <= cfg.activeSeconds
end

return AssistLogic
