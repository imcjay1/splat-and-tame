--!strict
-- R6 welcome-back boost (docs/retention9.md): a player away Config.Boosts.comeback.minDaysAway days or more gets double
-- coins (the "Comeback" boost: the invite's x2, never stacked past it) for doubleMinutes and a free pod, at most once
-- per cooldownDays. RetentionService calls grant() on load, before the welcome-back card, so the card can show the
-- boost row; when no card comes, the player gets a toast instead. Roblox runtime; the rule is Logic/Boosts.comebackDue.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Boosts")) :: any

local BoostBridge = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Social"):WaitForChild("BoostBridge"))

local ComebackService = {}

local cfg = Config.Boosts.comeback

-- `lastOnlineAt` is the save's value from before this session (read at load, before the first save rewrites it).
-- Returns true when the boost was granted now.
function ComebackService.grant(player: Player, lastOnlineAt: number?): boolean
	local seconds = cfg.doubleMinutes * 60
	local daysAway = 0
	local granted = BoostBridge.mutate(player, { "bonuses" }, function(data: any, s: any, ctx: any)
		local due, days = Logic.comebackDue(lastOnlineAt, data.bonuses.comebackAt, ctx.now, cfg)
		if not due then
			return false
		end
		daysAway = days
		data.bonuses.comebackAt = ctx.now
		-- the same boost path as invites (Engine.addBoost touches "boosts" and emits BoostStarted)
		BoostBridge.DataService.engine.addBoost(s, ctx, "Comeback", seconds)
		return true
	end)
	if granted ~= true then
		return false
	end
	BoostBridge.DataService.grantReward(player, { pod = cfg.pod }, "Comeback")
	BoostBridge.log(player, "ComebackGranted", math.floor(daysAway), {})
	-- Income drops back when the boost ends: nothing else re-sends incomePerSecond then, so touch it here.
	task.delay(seconds + 1, function()
		if player.Parent ~= nil then
			BoostBridge.mutate(player, { "boosts" }, function()
				return nil
			end)
		end
	end)
	return true
end

return ComebackService
