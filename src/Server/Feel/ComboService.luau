--!strict
-- Tame combos on the server (pass 9 game feel). Listens to the CreatureTamed bus event (Economy emits it from
-- grantTame for every tame, whoever made it), so Creatures stays untouched. Counts on the server's clock
-- (ComboLogic), pays the capped bonus as Combo coins and tells the tamer through the ComboState remote.
--
-- Design review (docs/retention9.md 3.7): phone players break combos all the time, so a break never costs
-- anything. Every step's bonus is banked the moment it is earned; the client shows the peak and the banked total
-- when the combo runs out, with no loss sound. The first combo of a player's life sends the ComboIntro toast once.
-- Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Config = require(Shared:WaitForChild("Config")) :: any
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any

local ComboLogic = require(script.Parent.ComboLogic)

local ComboService = {}

local started = false
local combos: { [number]: ComboLogic.State } = {}
local banked: { [number]: number } = {} -- coins banked in the current combo, per UserId

local server = ServerScriptService:WaitForChild("Server")
local DataService: any = require(server:WaitForChild("Data"):WaitForChild("DataService"))

-- AnalyticsService may be missing in a build: required lazily, every call guarded.
local analytics: any = nil
local function logCustom(player: Player, name: string, value: number, fields: { string })
	if analytics == nil then
		analytics = false
		local folder = server:FindFirstChild("Analytics")
		local mod = folder and folder:FindFirstChild("AnalyticsService")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok and type(m) == "table" then
				analytics = m
			end
		end
	end
	if analytics and type(analytics.custom) == "function" then
		pcall(analytics.custom, player, name, value, fields)
	end
end

-- Social/AchievementService (pass 9): the three Combo achievements read stats.bestCombo, which only it writes.
-- Required lazily and guarded, so a build without it still runs combos.
local achievements: any = nil
local function reportCombo(player: Player, n: number)
	if achievements == nil then
		achievements = false
		local folder = server:FindFirstChild("Social")
		local mod = folder and folder:FindFirstChild("AchievementService")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok and type(m) == "table" then
				achievements = m
			end
		end
	end
	if achievements and type(achievements.reportCombo) == "function" then
		local ok, err = pcall(achievements.reportCombo, player, n)
		if not ok then
			warn("Feel: reportCombo failed: " .. tostring(err))
		end
	end
end

local function onTamed(player: Player, result: any)
	local cfg = Config.Combat.combo
	if not cfg or type(result) ~= "table" or not ComboLogic.counts(result.source, cfg) then
		return
	end
	local id = player.UserId
	local st = combos[id]
	if not st then
		st = ComboLogic.new()
		combos[id] = st
	end
	local count = ComboLogic.onTame(st, os.clock(), cfg)
	if count < 2 then
		banked[id] = 0
	end
	local bonus = ComboLogic.bonus(count, result.incomePerSecond, cfg)
	banked[id] = (banked[id] or 0) + bonus
	if bonus > 0 then
		DataService.addCoins(player, bonus, Events.CoinReason.Combo)
	end
	Net.fire("ComboState", player, count, bonus, banked[id], cfg.windowSeconds)
	-- every step of a combo is its new peak; AchievementService keeps only a new best
	if count >= 2 then
		reportCombo(player, count)
	end
	if count == 2 then
		local ok, first = pcall(DataService.markFirst, player, "combo")
		if ok and first == true then
			Net.fire("Notify", player, "ComboIntro", { window = cfg.windowSeconds })
		end
	end
	local step = ComboLogic.milestone(st, cfg)
	if step then
		logCustom(player, "ComboReached", step, { tostring(result.rarity), tostring(result.source) })
	end
end

function ComboService.start()
	if started then
		return
	end
	started = true
	Events.server:on(Events.Names.CreatureTamed, function(p: any)
		local player = if type(p) == "table" then p.player else nil
		if typeof(player) == "Instance" and player:IsA("Player") then
			-- deferred: grantTame emits inside Economy's own transaction; pay the bonus after it closes
			task.defer(function()
				if player.Parent then
					local ok, err = pcall(onTamed, player, p.result)
					if not ok then
						warn("Feel: combo failed: " .. tostring(err))
					end
				end
			end)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		combos[player.UserId] = nil
		banked[player.UserId] = nil
	end)
end

return ComboService
