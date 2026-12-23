--!strict
-- Studio-only developer tools. Creates NOTHING outside Studio (start() returns at once on a live server).
--   Chat (TextChatService): /grant N, /reset, /unlock <IslandId or StageId> (opens every stage up to it)
--   ServerStorage.DevHooks.Call (BindableFunction): (userId, action, arg) -> plain table
--     actions: "grant" (arg = coins), "reset", "unlock" (arg = IslandId or StageId), "flock" (arg = seconds until a Golden Flock), "forceRare" (arg = Mythic/Secret
--     CreatureId; the next tame rolls it, nil clears), "passes" (arg = "none" | "all" | comma list such as "AutoTag,VIP": sets pass
--     ownership for that player to exactly that set, so a free-player run is possible; Studio only), "state",
--     "offline" (arg = seconds away: adds what the pen would have earned under the player's offline rules as pending
--     coins and sends OfflineSummary, so the welcome-back card can be tested without leaving; Studio only),
--     "copies" (arg = "<CreatureId> <n>" or { creatureId, n }: adds n copies of that species; Studio only),
--     pass 11: "luck" (arg = tier luck multiplier, 0 or "off" clears), "tutorial_done" (ends the wordless tutorial),
--     "forcetier" (arg = Normal | Gold | Rainbow | Cosmic: every tame lands that tier; "off" clears)
--   QA4 (21 Dec; Studio MCP mouse holds never fire the blaster, so these drive the REAL server paths):
--     "tame" (arg = nil | CreatureId | rarity id such as "Rare"): finishes the nearest tameable wild creature that
--       matches with one blaster hit through CreatureService.damageCreature, the function a real finishing shot
--       calls, so TameResult, the luck roll, pet popups, cinematics, the pen, quests and XP all fire. Returns
--       tamed = { uid, creatureId }, or an error listing the species alive now. Combine with "forcetier" /
--       "forceRare" to choose the tier or a Mythic/Secret result.
--     "tamen" (arg = n 1..50, or "<n> <filter>"): "tame" n times, 1.5 s apart (each reveal gets its turn); returns at
--       once with queued = n.
--     "setlevel" (arg = n): raises the player level to n through E.addPlayerXp (level-up rewards, skill points and
--       FeatureGate unlocks fire); a lower n is written directly.
--     "setindex" (arg = n): the Index holds exactly n species (Config.Creatures order, one catch each).
--     "fire" (arg = nil | filter): same as "tame" (kept for testers who look for a shot hook).
--   robux12 store (docs/robux12.md; all Studio only, all through the real grant path, no Robux involved):
--     "store" (arg = "open" | "closed"): open = items with no Roblox id yet, or no model yet, are shown and can be
--       "bought" from the shop with their Config price (the prompt is skipped and a simulated receipt runs). Whole server.
--     "receipt" (arg = itemId, or "<itemId> <purchaseId>"): a paid receipt for a product, or a bought pass. The same
--       purchaseId twice must grant once. Returns granted = true | false.
--     "trial" (arg = "<passId> on" | "<passId> off"): Roblox reports a free trial started, or ended.
--     "policy" (arg = "restricted" | "open"): this player may not / may buy random items.
--     "storereset": empties the player's store data (animals, tokens, pod, day count, offer history) and passes.
--   Chat: /store, /receipt, /trial, /policy, /storereset with the same args.
--   Chat: /tame [filter], /tamen <n>, /setlevel <n>, /setindex <n>.
--   Command bar: game.ServerStorage.DevHooks.Call:Invoke(game.Players:GetPlayers()[1].UserId, "tame", "Rare")
-- The hook exists because command-bar code gets its own copy of every module, so it cannot require
-- DataService and see the live profiles.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TextChatService = game:GetService("TextChatService")

local DataService = require(script.Parent.DataService)
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")) :: any

local DevCommands = {}

-- Pass 11 QA1: a tier id from Config.LuckTiers (the forcetier hook).
function DevCommands.isTier(id: string): boolean
	local cfg = Config.LuckTiers
	for _, t in (if type(cfg) == "table" and type(cfg.tiers) == "table" then cfg.tiers else {}) do
		if type(t) == "table" and t.id == id then
			return true
		end
	end
	return false
end

-- Pass ids named by a "passes" arg. nil = invalid (an id that is not a pass).
local function parsePasses(arg: any): { [string]: boolean }?
	local want: { [string]: boolean } = {}
	local text = if type(arg) == "string" then string.lower(arg) else "none"
	if text == "all" then
		for _, p in Config.Products do
			if p.kind == "Pass" then
				want[p.id] = true
			end
		end
		return want
	end
	if text == "none" or text == "" then
		return want
	end
	for token in string.gmatch(tostring(arg), "[^,%s]+") do
		local found: string? = nil
		for _, p in Config.Products do
			if p.kind == "Pass" and string.lower(p.id) == string.lower(token) then
				found = p.id
			end
		end
		if not found then
			return nil
		end
		want[found] = true
	end
	return want
end

-- robux12: the store hooks. nil and a reason when the arg is wrong.
local function storeAction(player: Player, action: string, arg: string): ({ [string]: any }?, string?)
	-- required lazily: CommerceService requires DataService through its start
	local Commerce = require(script.Parent.Parent.Commerce.CommerceService) :: any
	if action == "store" then
		if arg ~= "open" and arg ~= "closed" then
			return nil, "store needs open or closed"
		end
		workspace:SetAttribute("StoreDevOpen", arg == "open")
		return { store = arg }
	elseif action == "receipt" then
		local itemId, purchaseId = string.match(arg, "^(%S+)%s*(%S*)$")
		if itemId == nil then
			return nil, "receipt needs an item id"
		end
		local granted, note = Commerce.devReceipt(player, itemId, if purchaseId ~= "" then purchaseId else nil)
		return { granted = granted, note = note }
	elseif action == "trial" then
		local passId, on = string.match(arg, "^(%S+)%s+(%S+)$")
		if passId == nil or (on ~= "on" and on ~= "off") then
			return nil, "trial needs \"<passId> on\" or \"<passId> off\""
		end
		if not Commerce.devTrial(player, passId, on == "on") then
			return nil, "unknown pass " .. passId
		end
		return { trial = passId .. " " .. on }
	elseif action == "policy" then
		if arg ~= "restricted" and arg ~= "open" then
			return nil, "policy needs restricted or open"
		end
		Commerce.devPolicy(player, arg == "restricted")
		return { policy = arg }
	end
	if not Commerce.devReset(player) then
		return nil, "profile not loaded"
	end
	return {}
end

local function run(player: Player, action: string, arg: any): { [string]: any }
	if action == "grant" then
		local n = tonumber(arg)
		if not n or n <= 0 or n > 1e12 then
			return { ok = false, error = "grant needs a number from 1 to 1e12" }
		end
		DataService.devGrant(player, n)
	elseif action == "reset" then
		DataService.devReset(player)
		-- the blaster service caches the equipped tier: send the fresh one on (QA pass 9, v144). Required lazily:
		-- the Creatures services require DataService
		local okB, BTS = pcall(function(): any
			return require(script.Parent.Parent.Creatures.BlasterTierService)
		end)
		if okB and BTS and BTS.resync then
			BTS.resync(player)
		end
	elseif action == "unlock" then
		if type(arg) ~= "string" or not DataService.devUnlock(player, arg) then
			return { ok = false, error = "unknown island or stage " .. tostring(arg) }
		end
	elseif action == "forceRare" then
		-- required lazily: CreatureService requires DataService, so a top-level require would be circular
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		CreatureService.setForcedRare(player.UserId, if type(arg) == "string" and arg ~= "" then arg else nil)
	elseif action == "passes" then
		-- Studio test accounts own every pass, which hides free-player problems. Guarded again here so the
		-- action can never run on a live server even if start() were bypassed.
		if not RunService:IsStudio() then
			return { ok = false, error = "passes is Studio only" }
		end
		local want = parsePasses(arg)
		if want == nil then
			return { ok = false, error = "unknown pass in " .. tostring(arg) }
		end
		for _, p in Config.Products do
			if p.kind == "Pass" then
				DataService.setPass(player, p.id, want[p.id] == true)
			end
		end
		do -- re-sum pet slots and buffs for the new PetSlots state
			local PetService = require(script.Parent.Parent.Pets.PetService) :: any
			if PetService.recompute then
				pcall(PetService.recompute, player)
			end
		end
	elseif action == "offline" then
		-- pass 4 (retention4): a simulated stay away, through the same rules a real join uses
		if not RunService:IsStudio() then
			return { ok = false, error = "offline is Studio only" }
		end
		local seconds = tonumber(arg)
		if not seconds or seconds < 1 or seconds > 7 * 86400 then
			return { ok = false, error = "offline needs seconds from 1 to 604800" }
		end
		local E = DataService.engine
		local done = DataService.act(player, function(s: any, ctx: any)
			local rules = E.offlineRules(s, ctx.now)
			local counted = math.min(seconds, rules.capSeconds)
			local coins = math.floor(math.max(0, E.incomePerSecond(s, ctx.now)) * counted * rules.rate)
			s.data.offline.pendingCoins += coins
			s.data.offline.pendingSeconds = math.min(s.data.offline.pendingSeconds + counted, rules.capSeconds)
			s.data.lastOnlineAt = ctx.now - seconds
			s.queue.dirty.offline = true
			return coins
		end)
		if type(done) ~= "number" then
			return { ok = false, error = "profile not loaded" }
		end
		local okR, Retention = pcall(require, script.Parent.Parent.Retention.RetentionService)
		if okR and type(Retention) == "table" and (Retention :: any).devOfflineSummary then
			(Retention :: any).devOfflineSummary(player)
		end
	elseif action == "copies" then
		if not RunService:IsStudio() then
			return { ok = false, error = "copies is Studio only" }
		end
		local creatureId, n: any
		if type(arg) == "table" then
			creatureId, n = arg.creatureId or arg[1], tonumber(arg.n or arg[2])
		elseif type(arg) == "string" then
			local a, b = string.match(arg, "^(%S+)%s+(%-?%d+)$")
			creatureId, n = a, tonumber(b)
		end
		if type(creatureId) ~= "string" or Config.CreatureById[creatureId] == nil or not n or n == 0 or math.abs(n) > 9999 then
			return { ok = false, error = "copies needs \"<CreatureId> <n>\" with a real creature and n from 1 to 9999" }
		end
		DataService.addCopies(player, creatureId, n)
	elseif action == "flock" then
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		CreatureService.devFlockIn(tonumber(arg) or 15)
	elseif action == "luck" then
		-- pass 11 QA1: "luck <mult>" pins the tier luck for this session ("luck off" or 0 clears)
		local n = tonumber(arg)
		if n ~= nil and (n ~= n or n < 0 or n > 1e6) then
			return { ok = false, error = "luck needs a number from 0 to 1e6 (0 or off clears)" }
		end
		DataService.devLuck(player, if n and n > 0 then n else nil)
	elseif action == "tutorial_done" then
		if not DataService.devTutorialDone(player) then
			return { ok = false, error = "profile not loaded" }
		end
	elseif action == "forcetier" then
		-- pass 11 QA1: "forcetier <Normal|Gold|Rainbow|Cosmic>": every tame this session lands that tier ("off" clears)
		local tier = if type(arg) == "string" and arg ~= "" and arg ~= "off" then arg else nil
		if tier ~= nil and not DevCommands.isTier(tier) then
			return { ok = false, error = "unknown tier " .. tostring(arg) }
		end
		DataService.devForceTier(player, tier)
	elseif action == "tame" or action == "fire" then
		if not RunService:IsStudio() then
			return { ok = false, error = "tame is Studio only" }
		end
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		local okT, uid, species = CreatureService.devTame(player, if type(arg) == "string" and arg ~= "" then arg else nil)
		if not okT then
			return { ok = false, error = uid }
		end
		local state = DataService.devState(player) or {}
		state.ok = true
		state.tamed = { uid = uid, creatureId = species }
		return state
	elseif action == "tamen" then
		if not RunService:IsStudio() then
			return { ok = false, error = "tamen is Studio only" }
		end
		local n, filter
		if type(arg) == "number" then
			n = arg
		elseif type(arg) == "string" then
			local a, b = string.match(arg, "^(%d+)%s*(%S*)$")
			n, filter = tonumber(a), if b and b ~= "" then b else nil
		end
		if not n or n < 1 or n > 50 then
			return { ok = false, error = "tamen needs n from 1 to 50 (optionally \"<n> <CreatureId or rarity>\")" }
		end
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		task.spawn(function()
			for i = 1, n do
				if not player.Parent then
					return
				end
				local okT, err = CreatureService.devTame(player, filter)
				if not okT then
					warn("DevHooks tamen " .. i .. "/" .. n .. ": " .. tostring(err))
				end
				task.wait(1.5)
			end
		end)
		local state = DataService.devState(player) or {}
		state.ok = true
		state.queued = n
		return state
	elseif action == "fillpen" then
		-- isle5: n made-up pets of rising rarity (some lucky) straight into the pen, to look at a full stage
		if not RunService:IsStudio() then
			return { ok = false, error = "fillpen is Studio only" }
		end
		local n = math.clamp(math.floor(tonumber(arg) or 0), 1, 40)
		local HttpService = game:GetService("HttpService")
		DataService.act(player, function(s: any)
			local first = s.data.pen[1]
			if not first then
				return
			end
			for i = 1, n do
				local c = Config.Creatures[(i * 7) % #Config.Creatures + 1]
				local p = table.clone(first)
				p.uid, p.creatureId, p.rarity = HttpService:GenerateGUID(false), c.id, c.rarity
				p.finish = if i % 4 == 0 then "Prism" else "None"
				p.tier = if i % 6 == 0 then "Rainbow" elseif i % 5 == 0 then "Gold" else nil
				table.insert(s.data.pen, p)
			end
		end)
	elseif action == "petxp" then
		-- every pet in the pen gets n XP, to look at Level all
		if not RunService:IsStudio() then
			return { ok = false, error = "petxp is Studio only" }
		end
		local n = math.clamp(math.floor(tonumber(arg) or 0), 0, 1e7)
		DataService.act(player, function(s: any)
			for _, p in s.data.pen do
				p.petXp += n
			end
		end)
	elseif action == "setlevel" then
		local n = tonumber(arg)
		if not n or n < 1 or n > 10000 then
			return { ok = false, error = "setlevel needs a level number" }
		end
		if not DataService.devSetLevel(player, n) then
			return { ok = false, error = "setlevel did not reach " .. tostring(n) .. " (Studio only, profile loaded, level cap)" }
		end
	elseif action == "setindex" then
		local n = tonumber(arg)
		if not n or n < 0 or n > 10000 then
			return { ok = false, error = "setindex needs a count" }
		end
		if DataService.devSetIndex(player, n) < 0 then
			return { ok = false, error = "setindex is Studio only" }
		end
	elseif action == "store" or action == "receipt" or action == "trial" or action == "policy" or action == "storereset" then
		if not RunService:IsStudio() then
			return { ok = false, error = action .. " is Studio only" }
		end
		local extra, why = storeAction(player, action, if type(arg) == "string" then arg else "")
		if extra == nil then
			return { ok = false, error = why }
		end
		local state = DataService.devState(player) or {}
		for k, v in extra do
			state[k] = v
		end
		state.ok = true
		return state
	elseif action ~= "state" then
		return { ok = false, error = "unknown action " .. tostring(action) }
	end
	local state = DataService.devState(player)
	if not state then
		return { ok = false, error = "profile not loaded" }
	end
	state.ok = true
	return state
end
DevCommands.run = run

-- wholeLine: hand over everything after the command, not only its first word.
local function addCommand(name: string, handler: (Player, string) -> (), wholeLine: boolean?)
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "Dev_" .. name
	cmd.PrimaryAlias = "/" .. name
	cmd.Parent = TextChatService
	cmd.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then
			local arg = string.match(text, if wholeLine then "^/%S+%s+(.-)%s*$" else "^/%S+%s+(%S+)")
			handler(player, arg or "")
		end
	end)
end

function DevCommands.start()
	if not RunService:IsStudio() then
		return
	end

	addCommand("grant", function(player, arg)
		run(player, "grant", arg)
	end)
	addCommand("reset", function(player)
		run(player, "reset", nil)
	end)
	addCommand("unlock", function(player, arg)
		run(player, "unlock", arg)
	end)
	addCommand("passes", function(player, arg)
		run(player, "passes", arg)
	end)
	addCommand("rare", function(player, arg)
		run(player, "forceRare", arg)
	end)
	addCommand("tame", function(player, arg)
		run(player, "tame", arg)
	end)
	addCommand("tamen", function(player, arg)
		run(player, "tamen", arg)
	end)
	addCommand("setlevel", function(player, arg)
		run(player, "setlevel", arg)
	end)
	addCommand("setindex", function(player, arg)
		run(player, "setindex", arg)
	end)

	for _, name in { "store", "receipt", "trial", "policy", "storereset" } do
		addCommand(name, function(player, arg)
			run(player, name, arg)
		end, true)
	end

	local folder = Instance.new("Folder")
	folder.Name = "DevHooks"
	local call = Instance.new("BindableFunction")
	call.Name = "Call"
	call.OnInvoke = function(userId: number, action: string, arg: any)
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			return { ok = false, error = "no such player" }
		end
		local ok, res = pcall(run, player, action, arg)
		if not ok then
			return { ok = false, error = tostring(res) }
		end
		return res
	end
	call.Parent = folder
	folder.Parent = ServerStorage
end

return DevCommands
