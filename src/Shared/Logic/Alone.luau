--!strict
-- Pure rules for empty and near-empty servers (pass 10). No Roblox globals: Lune tests them (tests/alone10.spec.luau).
--   * eligible / afterAnswer: when to offer a busier server, the cooldown, the two-Stay limit;
--   * pickServer: which registry entry to send the player to (never their own server, never a full one);
--   * tickerAllow / notable / lifeText / readSign: the cross-server "life signs" feed;
--   * boardMode / pagesFor: hub boards switch to all-time global tops on a small server;
--   * socialHints: team and invite copy only shows when someone else is here.
-- (The alone clock lives in Server/Social/AloneState.)

local Alone = {}

export type Cfg = any

------------------------------------------------------------------------ social prompts
-- True when a second player is here (a Team Tame hint, an invite nudge or assist-share copy needs one).
function Alone.socialHints(players: number): boolean
	return players >= 2
end

------------------------------------------------------------------------ offer
export type OfferState = {
	players: number, -- players in this server now
	aloneFor: number, -- seconds the player has been the only one (0 when not alone)
	sinceActivity: number, -- seconds since the player's last shot or tame
	sessionAge: number, -- seconds since the player joined
	firstSession: boolean, -- the player's very first session ever
	stays: number, -- Stay answers so far (saved)
	sinceLastOffer: number, -- seconds since the last offer (saved os.time diff; math.huge = never)
	pending: boolean, -- an offer is on screen now
	teleporting: boolean?,
}

-- Returns ok, reason. reason names the first rule that said no (for tests and the debug log).
function Alone.eligible(s: OfferState, cfg: Cfg): (boolean, string)
	local o = cfg.offer
	if s.teleporting == true then
		return false, "Teleporting"
	end
	if s.pending then
		return false, "Pending"
	end
	if s.players ~= 1 then
		return false, "NotAlone"
	end
	if s.aloneFor < o.aloneSeconds then
		return false, "TooSoon"
	end
	if s.stays >= o.maxStays then
		return false, "StayedTwice"
	end
	if s.sinceLastOffer < o.cooldownSeconds then
		return false, "Cooldown"
	end
	if s.firstSession and s.sessionAge < o.firstSessionSeconds then
		return false, "FirstSession"
	end
	if s.sinceActivity < o.idleSeconds then
		return false, "Busy" -- mid-tame or mid-cinematic: the tame moments follow a shot within seconds
	end
	return true, "Ok"
end

function Alone.afterAnswer(stays: number, choice: string): number
	if choice == "Stay" then
		return stays + 1
	end
	return stays
end

------------------------------------------------------------------------ registry
export type Entry = { id: string, count: number }

-- The entry to teleport to: 3 to 7 players (cfg.offer.minTarget .. maxTarget, and always under maxPlayers), not this
-- server. Fullest first (that is the busiest island), ties by id so the pick is stable; `roll` (0..1) picks among the
-- top three so eight lonely players do not all land in the same server.
function Alone.pickServer(entries: { Entry }, myJobId: string, maxPlayers: number, cfg: Cfg, roll: number?): Entry?
	local o = cfg.offer
	local ok: { Entry } = {}
	for _, e in entries do
		if type(e.id) == "string" and e.id ~= "" and e.id ~= myJobId and type(e.count) == "number"
			and e.count >= o.minTarget and e.count <= o.maxTarget and e.count < maxPlayers then
			table.insert(ok, e)
		end
	end
	if #ok == 0 then
		return nil
	end
	table.sort(ok, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.id < b.id
	end)
	local top = math.min(3, #ok)
	local r = math.clamp(roll or 0, 0, 0.999999)
	return ok[math.floor(r * top) + 1]
end

------------------------------------------------------------------------ life signs
local RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 } :: { [string]: number }

-- A cross-server sign worth sending: a Rare-or-better tame, a rebirth, or reaching a Storm stage.
-- kind: "Tame" (thing = rarity), "Rebirth", "Storm" (thing = island id of the stage reached).
function Alone.notable(kind: string, thing: string?, cfg: Cfg): boolean
	if kind == "Tame" then
		return (RANK[thing or ""] or 0) >= cfg.life.minRank
	elseif kind == "Rebirth" then
		return true
	elseif kind == "Storm" then
		return thing == cfg.life.storm
	end
	return false
end

-- Sender throttle: one publish per publishGapSeconds. Returns the new last-publish clock, or nil when held back.
function Alone.publishAllow(lastAt: number, now: number, cfg: Cfg): boolean
	return now - lastAt >= cfg.life.publishGapSeconds
end

-- Receiver throttle: at most one line per tickerGapSeconds, and only on a small server.
function Alone.tickerAllow(lastAt: number, now: number, players: number, cfg: Cfg): boolean
	return players >= 1 and players <= cfg.life.maxPlayers and now - lastAt >= cfg.life.tickerGapSeconds
end

-- Fixed templates. Only a display name (from Players on the sending server) and a short thing word are filled in.
Alone.TEXT = {
	Tame = "{name} just tamed a {thing} creature on another island",
	Rebirth = "{name} just reborn on another island",
	Storm = "{name} reached Thunderhead on another island",
	Rarity = { Rare = "Rare", Epic = "Epic", Legendary = "Legendary", Mythic = "Mythic", Secret = "Secret" } :: { [string]: string },
}

local function cleanName(n: any): string?
	if type(n) ~= "string" then
		return nil
	end
	local s = string.gsub(n, "[%c]", "")
	s = string.sub(s :: string, 1, 24)
	if #s < 1 then
		return nil
	end
	return s
end

-- The sign as sent over MessagingService: { k = kind, n = display name, t = thing }. No user id, ever.
function Alone.makeSign(kind: string, name: string, thing: string?): { [string]: string }?
	local n = cleanName(name)
	if not n then
		return nil
	end
	return { k = kind, n = n, t = thing or "" }
end

-- Checks a received sign (shape, kind, rarity word) and returns the ticker text, or nil to drop it. Never trusts
-- anything but the fixed templates and a clean, short name.
function Alone.readSign(sign: any, cfg: Cfg): string?
	if type(sign) ~= "table" then
		return nil
	end
	local kind, name, thing = sign.k, cleanName(sign.n), sign.t
	if type(kind) ~= "string" or not name or not Alone.notable(kind, if type(thing) == "string" then thing else nil, cfg) then
		return nil
	end
	local text: string
	if kind == "Tame" then
		local word = Alone.TEXT.Rarity[thing :: string]
		if not word then
			return nil
		end
		text = string.gsub(string.gsub(Alone.TEXT.Tame, "{name}", name), "{thing}", word)
	elseif kind == "Rebirth" then
		text = string.gsub(Alone.TEXT.Rebirth, "{name}", name)
	else
		text = string.gsub(Alone.TEXT.Storm, "{name}", name)
	end
	return text
end

------------------------------------------------------------------------ hub boards
-- "Global" on a small server (all-time tops from the ordered store), "Server" otherwise (the normal turning pages).
function Alone.boardMode(players: number, cfg: Cfg): string
	return if players <= cfg.boards.globalMaxPlayers then "Global" else "Normal"
end

-- The pages a board turns through in `mode`: Global shows only the all-time page.
function Alone.pagesFor(pages: { string }, mode: string): { string }
	if mode == "Global" and table.find(pages, "AllTime") then
		return { "AllTime" }
	end
	return pages
end

return Alone
