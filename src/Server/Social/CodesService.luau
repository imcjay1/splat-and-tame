--!strict
-- R8 codes (docs/retention9.md): the RedeemCode remote. The text is normalised (upper case, no spaces), checked against
-- Config.Codes (expiry, minStage, once per player in PlayerData.codesRedeemed) and paid through DataService.grantReward.
-- Besides the remote's own rate limit (one try per 3 s), wrong codes lock the box for a while
-- (Config.Boosts.codes), so guessing is pointless. Roblox runtime; the rules are Shared/Logic/Boosts (Lune-tested).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Boosts")) :: any

local BoostBridge = require(script.Parent.BoostBridge)

local CodesService = {}

local cfg = Config.Boosts.codes
local attempts: { [Player]: any } = {}
local started = false

local function fail(code: string, data: any?): any
	return { ok = false, code = code, data = data }
end

local function redeem(player: Player, raw: string): any
	local d = BoostBridge.DataService.get(player)
	if not d then
		return fail("NotReady")
	end
	local a = attempts[player]
	if a == nil then
		a = Logic.newAttempts()
		attempts[player] = a
	end
	local now = os.time()
	local can, left = Logic.canTry(a, now)
	if not can then
		return fail("TooManyTries", { seconds = left })
	end
	local key = Logic.normaliseCode(raw, cfg.maxLength)
	local ok, code, def = Logic.checkCode(Config.Codes, key, d.codesRedeemed, now, d.highestStage or 1)
	if not ok then
		if code == "Invalid" then
			Logic.recordFail(a, now, cfg)
		end
		return fail(code)
	end
	-- claim first (atomic inside Data's transaction), pay after: a double tap can never pay twice
	local first = BoostBridge.mutate(player, {}, function(data: any)
		if data.codesRedeemed[key] ~= nil then
			return false
		end
		data.codesRedeemed[key] = now
		return true
	end)
	if first ~= true then
		return fail("AlreadyRedeemed")
	end
	local reward = (def :: any).reward
	local bundle = Logic.codeBundle(reward, if reward.kind == "Coins" then BoostBridge.nextGateCoins(player) else 0)
	local got = BoostBridge.DataService.grantReward(player, bundle, "Code")
	BoostBridge.log(player, "CodeRedeemed", if reward.kind == "Coins" then reward.gateFraction else 0, { key :: string, reward.kind })
	return { ok = true, code = "Ok", data = { code = key, reward = { coins = got.coins, luckMinutes = got.luckMinutes, pod = got.pod } } }
end

function CodesService.start()
	if started then
		return
	end
	started = true
	Net.onInvoke("RedeemCode", redeem)
	Players.PlayerRemoving:Connect(function(p)
		attempts[p] = nil
	end)
end

return CodesService
