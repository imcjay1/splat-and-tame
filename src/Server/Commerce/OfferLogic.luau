--!strict
-- Pure offer timing (docs/robux12.md D). Decides whether a pop-up may show now and which item it names. No requires, no
-- Roblox globals. Two clocks: `clock` is the server's monotonic seconds (this session), `now` is os.time() (saved).
--
-- Rules, all kept by the server:
--   * nothing before minMinutesPlayed of this account's play AND the first full pen; nothing in the tutorial;
--   * first session: 1 pop-up; later sessions: 2; any UTC day: 3; at least gapMinutes apart (across sessions);
--   * "No thanks" rests that item for restDays[1], then restDays[2] days; the third time is for good;
--   * quiet for afterPurchaseMinutes after a purchase, and for the rest of the session after a cancelled one;
--   * only an item that Logic/StoreView says can be bought right now.
-- Placed offers (a gate board's button, the welcome-back card) do not come through here: they have no limits.

local OfferLogic = {}

export type Config = {
	minMinutesPlayed: number, firstSessionMax: number, sessionMax: number, dayMax: number, gapMinutes: number,
	afterPurchaseMinutes: number, afterJoinSeconds: number, restDays: { number }, moments: { [string]: { string } },
	[string]: any,
}
export type Session = { joinedAt: number, shown: number, purchasedAt: number?, quiet: boolean }
export type Saved = { day: number, shown: number, lastAt: number, items: { [string]: { no: number, restUntil: number } }, seen: { [string]: boolean } }
export type Player = { playMinutes: number, sessions: number, tutorialDone: boolean }

local DAY = 86400

function OfferLogic.newSession(clock: number): Session
	return { joinedAt = clock, shown = 0, purchasedAt = nil, quiet = false }
end

-- Pop-ups shown this UTC day.
local function shownToday(saved: Saved, now: number): number
	return if saved.day == math.floor(now / DAY) then saved.shown else 0
end

-- nil when a pop-up may show; otherwise why not (for the log and the tests).
function OfferLogic.blocked(cfg: Config, s: Session, saved: Saved, p: Player, now: number, clock: number): string?
	if not p.tutorialDone then
		return "Tutorial"
	elseif p.playMinutes < cfg.minMinutesPlayed then
		return "Minutes"
	elseif saved.seen.PenFull ~= true then
		return "PenFull"
	elseif clock - s.joinedAt < cfg.afterJoinSeconds then
		return "JustJoined"
	elseif s.quiet then
		return "Quiet"
	elseif s.purchasedAt ~= nil and clock - s.purchasedAt < cfg.afterPurchaseMinutes * 60 then
		return "Purchased"
	elseif s.shown >= (if p.sessions <= 1 then cfg.firstSessionMax else cfg.sessionMax) then
		return "SessionMax"
	elseif shownToday(saved, now) >= cfg.dayMax then
		return "DayMax"
	elseif saved.lastAt > 0 and now - saved.lastAt < cfg.gapMinutes * 60 then
		return "Gap"
	end
	return nil
end

-- Is this item resting after a "No thanks"?
function OfferLogic.resting(cfg: Config, saved: Saved, itemId: string, now: number): boolean
	local it = saved.items[itemId]
	if it == nil then
		return false
	end
	return it.no > #cfg.restDays or now < it.restUntil
end

-- The item a moment offers: the first in its list that can be bought and is not resting.
function OfferLogic.pick(cfg: Config, saved: Saved, moment: string, now: number, canBuy: (string) -> boolean): string?
	for _, id in cfg.moments[moment] or {} do
		if canBuy(id) and not OfferLogic.resting(cfg, saved, id, now) then
			return id
		end
	end
	return nil
end

-- The whole decision. Counts the pop-up only when one is returned.
function OfferLogic.try(cfg: Config, s: Session, saved: Saved, p: Player, moment: string, now: number, clock: number, canBuy: (string) -> boolean): string?
	if OfferLogic.blocked(cfg, s, saved, p, now, clock) ~= nil then
		return nil
	end
	local id = OfferLogic.pick(cfg, saved, moment, now, canBuy)
	if id == nil then
		return nil
	end
	saved.shown = shownToday(saved, now) + 1
	saved.day = math.floor(now / DAY)
	saved.lastAt = now
	s.shown += 1
	return id
end

function OfferLogic.noThanks(cfg: Config, saved: Saved, itemId: string, now: number)
	local it = saved.items[itemId] or { no = 0, restUntil = 0 }
	it.no += 1
	local days = cfg.restDays[it.no]
	it.restUntil = if days ~= nil then now + days * DAY else 0 -- past the list: resting() reads the count alone
	saved.items[itemId] = it
end

function OfferLogic.purchased(s: Session, clock: number)
	s.purchasedAt = clock
end

-- The Roblox prompt was closed without buying: no more pop-ups this session.
function OfferLogic.cancelled(s: Session)
	s.quiet = true
end

-- Session 3, once: the VIP moment. A real season end within `seasonNoticeDays`, once: that item.
function OfferLogic.vipDue(cfg: Config, saved: Saved, sessions: number): boolean
	return sessions >= cfg.vipFromSession and saved.seen.VipSession ~= true
end
function OfferLogic.seasonDue(cfg: Config, saved: Saved, endsAt: number?, now: number): boolean
	return endsAt ~= nil and now < endsAt and endsAt - now <= cfg.seasonNoticeDays * DAY and saved.seen.SeasonEnding ~= true
end

return OfferLogic
