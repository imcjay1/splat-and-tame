--!strict
-- Pass 9 retention boosts (docs/retention9.md R2, R4, R6, R8): the rules that decide, pure. No requires, no Roblox
-- globals; Config.Boosts and Config.Codes are passed in. The server runtimes (Social/FriendsService, GroupService,
-- CodesService, Retention/ComebackService) and the HUD chip use these.

local Boosts = {}

------------------------------------------------------------------------ R2 friends together
-- Friends in the server -> (coins fraction, luck fraction, friends counted). 0, 1, 3, 5 friends with the shipped
-- config: +0, +10, +30, +30 % coins.
function Boosts.friendsBonus(count: number?, cfg: { coinsPerFriend: number, luckPerFriend: number, maxFriends: number }): (number, number, number)
	local n = if type(count) == "number" and count == count and count > 0 then math.floor(count) else 0
	n = math.min(n, cfg.maxFriends)
	return n * cfg.coinsPerFriend, n * cfg.luckPerFriend, n
end

-- Each player's friends in the server from the friend pairs found (pairs are symmetric: Roblox friendship is).
-- `ids` lists the user ids in the server; `isPair(a, b)` answers from the cache. Returns userId -> count.
function Boosts.friendCounts(ids: { number }, isPair: (number, number) -> boolean): { [number]: number }
	local out: { [number]: number } = {}
	for _, id in ids do
		out[id] = 0
	end
	for i = 1, #ids do
		for j = i + 1, #ids do
			local a, b = ids[i], ids[j]
			if isPair(a, b) then
				out[a] += 1
				out[b] += 1
			end
		end
	end
	return out
end

-- The cache key of a pair, the same either way round.
function Boosts.pairKey(a: number, b: number): string
	if a > b then
		a, b = b, a
	end
	return tostring(a) .. ":" .. tostring(b)
end

------------------------------------------------------------------------ R4 group perk
-- Is the group perk switched on at all (Cameron sets Config.Boosts.group.groupId)?
function Boosts.groupEnabled(cfg: { groupId: number }): boolean
	return type(cfg.groupId) == "number" and cfg.groupId > 0
end

-- Luck fraction from group membership (0 while the perk is off or the player is not a member).
function Boosts.groupLuck(member: boolean, cfg: { groupId: number, luck: number }): number
	return if member and Boosts.groupEnabled(cfg) then cfg.luck else 0
end

-- Should the one-time group pod be granted now?
function Boosts.groupPodDue(member: boolean, claimed: boolean, cfg: { groupId: number }): boolean
	return member and not claimed and Boosts.groupEnabled(cfg)
end

-- The one favourite prompt: once per account, only after the first gate opened.
function Boosts.favouriteDue(asked: boolean, highestStage: number?, cfg: { afterStage: number }): boolean
	return not asked and type(highestStage) == "number" and highestStage >= cfg.afterStage
end

------------------------------------------------------------------------ R6 welcome-back boost
-- (due, daysAway). Due when the player was away at least minDaysAway (lastOnlineAt 0 = a new player: never) and the
-- last comeback was at least cooldownDays ago.
function Boosts.comebackDue(lastOnlineAt: number?, comebackAt: number?, now: number, cfg: { minDaysAway: number, cooldownDays: number }): (boolean, number)
	local last = if type(lastOnlineAt) == "number" and lastOnlineAt == lastOnlineAt then lastOnlineAt else 0
	if last <= 0 or now <= last then
		return false, 0
	end
	local daysAway = (now - last) / 86400
	if daysAway < cfg.minDaysAway then
		return false, daysAway
	end
	local prev = if type(comebackAt) == "number" and comebackAt == comebackAt then comebackAt else 0
	if prev > 0 and now - prev < cfg.cooldownDays * 86400 then
		return false, daysAway
	end
	return true, daysAway
end

------------------------------------------------------------------------ R8 codes
-- What the player typed -> the code key: upper case, spaces, dashes and underscores dropped. nil when it is empty,
-- too long or has anything but letters and digits left (so it can never match and never logs junk).
function Boosts.normaliseCode(raw: any, maxLength: number): string?
	if type(raw) ~= "string" or #raw > maxLength * 2 then
		return nil
	end
	local s = string.upper((string.gsub(raw, "[%s%-_]", "")))
	if #s == 0 or #s > maxLength or not string.match(s, "^[%w]+$") then
		return nil
	end
	return s
end

export type CodeDef = { code: string, reward: { [string]: any }, expiresAt: number?, minStage: number? }

-- Checks a redeem. Returns (ok, codeOrNil, def?) where code is the error key when not ok:
-- "Invalid" (no such code), "Expired", "AlreadyRedeemed", "TooEarly" (minStage not reached).
function Boosts.checkCode(codes: { CodeDef }, key: string?, redeemed: { [string]: any }?, now: number, highestStage: number): (boolean, string, CodeDef?)
	if key == nil then
		return false, "Invalid", nil
	end
	local def: CodeDef? = nil
	for _, c in codes do
		if c.code == key then
			def = c
			break
		end
	end
	if def == nil then
		return false, "Invalid", nil
	end
	if def.expiresAt ~= nil and now >= def.expiresAt then
		return false, "Expired", def
	end
	if redeemed ~= nil and redeemed[key] ~= nil then
		return false, "AlreadyRedeemed", def
	end
	if def.minStage ~= nil and highestStage < def.minStage then
		return false, "TooEarly", def
	end
	return true, "Ok", def
end

-- A code's reward as a DataService.grantReward bundle. gateCoins = the coins of the player's next gate.
function Boosts.codeBundle(reward: { [string]: any }, gateCoins: number): { [string]: any }
	if reward.kind == "Coins" then
		return { coins = math.max(1, math.floor(gateCoins * (reward.gateFraction or 0))) }
	elseif reward.kind == "LuckBoost" then
		return { luckMinutes = reward.minutes }
	elseif reward.kind == "Egg" then
		return { pod = reward.pod }
	end
	return {}
end

-- Wrong-code lockout, per player (server memory). state = { fails: { number }, lockedUntil: number }.
-- Returns (allowed, secondsLeft) before a try.
export type Attempts = { fails: { number }, lockedUntil: number }
function Boosts.newAttempts(): Attempts
	return { fails = {}, lockedUntil = 0 }
end

function Boosts.canTry(a: Attempts, now: number): (boolean, number)
	if now < a.lockedUntil then
		return false, math.ceil(a.lockedUntil - now)
	end
	return true, 0
end

-- Records a wrong code; locks the box after maxFailures inside failWindowSeconds. Returns true when it locked.
function Boosts.recordFail(a: Attempts, now: number, cfg: { maxFailures: number, failWindowSeconds: number, lockSeconds: number }): boolean
	local kept: { number } = {}
	for _, t in a.fails do
		if now - t < cfg.failWindowSeconds then
			table.insert(kept, t)
		end
	end
	table.insert(kept, now)
	a.fails = kept
	if #kept >= cfg.maxFailures then
		a.lockedUntil = now + cfg.lockSeconds
		a.fails = {}
		return true
	end
	return false
end

return Boosts
