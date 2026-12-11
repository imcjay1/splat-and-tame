--!strict
-- Pure offer timing. Decides whether the server may fire an OfferTrigger and which product it names.
-- No requires, no Roblox globals. Times are seconds from any monotonic clock (os.clock on the server).
--
-- Rules:
--   * nothing in the first minSecondsPlayed of a player's session
--   * at most one offer per cooldownSeconds per player
--   (live values come from Config.Economy.offers via fromEconomy; defaults below are only for tests)
--   * never before the pen has been full once (Remotes.OfferTrigger contract), when requirePenFull
--   * GateStuck is just another reason: it goes through the same three rules above
--   * only products that are for sale (robloxId > 0) and, for passes, not already owned

local OfferLogic = {}

export type Config = {
	minSecondsPlayed: number,
	cooldownSeconds: number,
	requirePenFull: boolean,
	dryStreakTames: number, -- consecutive tames below Rare before "LuckDry"
	gateStuckOfferId: string, -- product named by the "GateStuck" reason (Economy.offers.gateStuck.offerId)
}

export type State = {
	joinedAt: number,
	lastOfferAt: number?,
	penWasFull: boolean,
	dryStreak: number,
}

OfferLogic.defaultConfig = {
	minSecondsPlayed = 300,
	cooldownSeconds = 600,
	requirePenFull = true,
	dryStreakTames = 20,
	gateStuckOfferId = "DoubleCoins",
} :: Config

-- Builds the config from Config.Economy.offers ({ minMinutesPlayed, requirePenFull, cooldownMinutes }).
-- Timing is owned by Economy; the dry-streak length is the only value that stays here.
function OfferLogic.fromEconomy(offers: {
	minMinutesPlayed: number,
	requirePenFull: boolean,
	cooldownMinutes: number,
	gateStuck: { offerId: string }?,
}): Config
	return {
		minSecondsPlayed = offers.minMinutesPlayed * 60,
		cooldownSeconds = offers.cooldownMinutes * 60,
		requirePenFull = offers.requirePenFull,
		dryStreakTames = OfferLogic.defaultConfig.dryStreakTames,
		gateStuckOfferId = if offers.gateStuck then offers.gateStuck.offerId else OfferLogic.defaultConfig.gateStuckOfferId,
	}
end

local RARE_RANK = 3

function OfferLogic.newState(now: number): State
	return { joinedAt = now, lastOfferAt = nil, penWasFull = false, dryStreak = 0 }
end

-- The pen just became full. Returns the reason to try an offer with.
function OfferLogic.notePenFull(s: State): string
	s.penWasFull = true
	return "PenFull"
end

-- A tame happened. Returns a reason when it is a good moment, else nil.
--   FullPenRare: a Rare or better could not be added because the pen is full (the near miss).
--   LuckDry:     a long run of tames below Rare.
function OfferLogic.noteTame(s: State, cfg: Config, rarityRank: number, penFull: boolean): string?
	if penFull then
		s.penWasFull = true
	end
	if rarityRank >= RARE_RANK then
		s.dryStreak = 0
		if penFull then
			return "FullPenRare"
		end
		return nil
	end
	s.dryStreak += 1
	if s.dryStreak >= cfg.dryStreakTames then
		s.dryStreak = 0
		return "LuckDry"
	end
	return nil
end

function OfferLogic.canOffer(s: State, cfg: Config, now: number): boolean
	if now - s.joinedAt < cfg.minSecondsPlayed then
		return false
	end
	if cfg.requirePenFull and not s.penWasFull then
		return false
	end
	local last = s.lastOfferAt
	if last ~= nil and now - last < cfg.cooldownSeconds then
		return false
	end
	return true
end

-- Ordered preferences per reason. Passes are skipped when owned, anything not for sale is skipped.
local PREFERENCES: { [string]: { string } } = {
	PenFull = { "BiggerPen", "DoubleCoins" },
	FullPenRare = { "BiggerPen", "DoubleCoins" },
	LuckDry = { "LuckBoost30", "LuckyLure" },
}
local PASSES: { [string]: boolean } =
	{ DoubleCoins = true, AutoTag = true, BiggerPen = true, VIP = true, PetSlots = true }

-- gateStuckOfferId comes from Economy via the config; "GateStuck" has no fixed preference list.
function OfferLogic.pickOffer(
	reason: string,
	owned: { [string]: boolean },
	forSale: { [string]: boolean },
	gateStuckOfferId: string?
): string?
	local prefs = PREFERENCES[reason]
	if reason == "GateStuck" then
		prefs = { gateStuckOfferId or OfferLogic.defaultConfig.gateStuckOfferId }
	end
	if not prefs then
		return nil
	end
	for _, id in prefs do
		if forSale[id] == true and not (PASSES[id] == true and owned[id] == true) then
			return id
		end
	end
	return nil
end

-- Full decision. Records the offer time only when one is returned.
function OfferLogic.tryOffer(
	s: State,
	cfg: Config,
	now: number,
	reason: string,
	owned: { [string]: boolean },
	forSale: { [string]: boolean }
): string?
	if not OfferLogic.canOffer(s, cfg, now) then
		return nil
	end
	local id = OfferLogic.pickOffer(reason, owned, forSale, cfg.gateStuckOfferId)
	if id ~= nil then
		s.lastOfferAt = now
	end
	return id
end

return OfferLogic
