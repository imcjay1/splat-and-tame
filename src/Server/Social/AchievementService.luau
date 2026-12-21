--!strict
-- Achievements, titles, nameplates and profile cards on the server (pass 9; Roblox runtime). Rules are
-- Shared/Logic/Achievements, data is Config.Achievements, saved state goes through SocialBridge.
--
--   * Completion: every few seconds each player's metrics are read from their save; an achievement that has just
--     been reached is marked `told` once, the client gets AchievementDone (one toast) and, where the achievement
--     names a badge that exists in Config.Badges with a real id, the Roblox badge is awarded.
--   * ClaimAchievement pays the tier's reward (coins as a share of the next gate) and unlocks its title.
--   * EquipTitle sets the Title player attribute; the nameplate above the player's head shows it in its rarity
--     colour, so everyone in the server sees what there is to earn.
--   * GetProfile: what one player may see of another who is in this server (title, best pets, index share, rebirths).
--   * reportCombo(player, n): for the combat owner, when a combo system exists (stats.bestCombo only ever rises).

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Config = require(Shared:WaitForChild("Config")) :: any
local Net = require(Contracts:WaitForChild("Net")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Analytics = require(Contracts:WaitForChild("Analytics")) :: any
local FeatureGate = require(Shared:WaitForChild("Logic"):WaitForChild("FeatureGate"))
local Logic = require(Shared:WaitForChild("Logic"):WaitForChild("Achievements"))

local Bridge = require(script.Parent.SocialBridge)

local AchievementService = {}

local A: any = Config.Achievements
local POLL_SECONDS = 5
local started = false

local byId: { [string]: any } = {}
for _, def in A.list do
	byId[def.id] = def
end
local titleById: { [string]: any } = {}
for _, t in A.titles do
	titleById[t.id] = t
end
AchievementService.titleById = titleById

local function analytics(): any?
	local ok, svc = pcall(function()
		return require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics"):WaitForChild("AnalyticsService"))
	end)
	return if ok then svc else nil
end

local function log(player: Player, name: string, value: number, fields: { string })
	local svc = analytics()
	if svc and svc.custom then
		pcall(svc.custom, player, name, value, fields)
	end
end

local function fail(code: string): any
	return { ok = false, code = code }
end

local function minutesPlayed(d: any): number
	local s = if type(d.stats) == "table" and type(d.stats.playSeconds) == "number" then d.stats.playSeconds else 0
	return math.floor(s / 6 + 0.5) / 10
end

------------------------------------------------------------------------ titles and nameplates
-- The title a player may show: the saved one, if it is still a real title they own.
local function shownTitle(d: any): string
	local id = if type(d.title) == "string" then d.title else ""
	if id ~= "" and Logic.canEquip(A.list, titleById, d.achievements.claimed, id) == nil then
		return id
	end
	return ""
end
AchievementService.shownTitle = shownTitle

local function rarityColour(rarity: string): Color3
	local r = Config.RarityById[rarity]
	local hex: number = if r and type(r.colour) == "number" then r.colour else 0xFFFFFF
	return Color3.fromRGB((hex // 65536) % 256, (hex // 256) % 256, hex % 256)
end
AchievementService.rarityColour = rarityColour

-- The title plate: a small BillboardGui over the head, above Roblox's own name. Server-made, so every client
-- sees it with no extra code. No title, no plate.
local function drawNameplate(player: Player)
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not head or not head:IsA("BasePart") then
		return
	end
	local old = head:FindFirstChild("TitlePlate")
	local titleId = player:GetAttribute(World.PlayerAttributes.Title)
	local title = if type(titleId) == "string" then titleById[titleId] else nil
	if not title then
		if old then
			old:Destroy()
		end
		return
	end
	local gui = if old and old:IsA("BillboardGui") then old else Instance.new("BillboardGui")
	gui.Name = "TitlePlate"
	gui.Size = UDim2.fromOffset(200, 30)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	gui.MaxDistance = A.nameplateDistance
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	local label = gui:FindFirstChild("Title")
	if not label or not label:IsA("TextLabel") then
		local l = Instance.new("TextLabel")
		l.Name = "Title"
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(1, 1)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.Color = Color3.fromRGB(27, 29, 66)
		stroke.Parent = l
		l.Parent = gui
		label = l
	end
	local text = label :: TextLabel
	text.Text = title.name
	text.TextColor3 = rarityColour(title.rarity)
	gui.Adornee = head
	gui.Parent = head
end

local function publishTitle(player: Player)
	local d = Bridge.data(player)
	local id = if d then shownTitle(d) else ""
	if player:GetAttribute(World.PlayerAttributes.Title) ~= id then
		player:SetAttribute(World.PlayerAttributes.Title, id)
	end
	drawNameplate(player)
end

------------------------------------------------------------------------ completion
local function awardBadge(player: Player, badgeKey: string)
	local badge = Config.BadgeById[badgeKey]
	local id = if badge then badge.robloxId else 0
	if type(id) ~= "number" or id <= 0 then
		return -- not created on the Creator Dashboard yet
	end
	task.spawn(function()
		local okHas, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, id)
		if okHas and has then
			return
		end
		pcall(BadgeService.AwardBadge, BadgeService, player.UserId, id)
	end)
end

local function check(player: Player)
	local d = Bridge.data(player)
	if not d then
		return
	end
	local fresh = Logic.newlyDone(A.list, Logic.metrics(d, 0), d.achievements.told, d.achievements.claimed)
	if #fresh == 0 then
		return
	end
	local marked = Bridge.mutate(player, {}, function(data: any)
		local out: { string } = {}
		for _, id in fresh do
			if not data.achievements.told[id] then
				data.achievements.told[id] = true -- told is server bookkeeping: saved, never patched to the client
				table.insert(out, id)
			end
		end
		return out
	end)
	for i, id in marked or {} do
		local def = byId[id]
		-- a save that already earned a dozen (a v4 player's first load) gets two toasts, not a dozen: the rest are
		-- waiting in the panel with their rewards
		if i <= 2 then
			Net.fire("AchievementDone", player, id)
		end
		log(player, "AchievementDone", minutesPlayed(d), { id, def.tier })
		if def.badge then
			awardBadge(player, def.badge)
		end
	end
end

------------------------------------------------------------------------ remotes
local function onClaim(player: Player, achievementId: string): any
	local d = Bridge.data(player)
	if not d then
		return fail("NotReady")
	end
	if not FeatureGate.isUnlocked(d, "Achievements") then
		return fail("Locked") -- spawn11: hidden on the client, refused here
	end
	local why = Logic.canClaim(byId, achievementId, Logic.metrics(d, 0), d.achievements.claimed)
	if why then
		return fail(why)
	end
	local def = byId[achievementId]
	-- mark first, inside Data's transaction: a second call that races this one sees it claimed and pays nothing
	local first = Bridge.mutate(player, { "achievements" }, function(data: any)
		if data.achievements.claimed[def.id] then
			return false
		end
		data.achievements.claimed[def.id] = true
		data.achievements.told[def.id] = true
		return true
	end)
	if first ~= true then
		return fail(if first == false then "MaxLevel" else "NotReady")
	end
	local bundle = Logic.reward(A.rewards, def.tier, Bridge.nextGateCoins(player))
	local reward: { [string]: any } = { coins = bundle.coins, xp = bundle.xp }
	if bundle.points > 0 then
		reward.points = bundle.points
	end
	if bundle.luckMinutes > 0 then
		reward.luckMinutes = bundle.luckMinutes
	end
	Bridge.grantReward(player, reward, "Milestone")
	log(player, "AchievementClaimed", bundle.coins, { def.id, def.tier })
	return { ok = true, code = "Ok", data = {
		achievementId = def.id, coins = bundle.coins, xp = bundle.xp, points = bundle.points, luckMinutes = bundle.luckMinutes, title = def.title,
	} }
end

local function onEquip(player: Player, titleId: string): any
	local d = Bridge.data(player)
	if not d then
		return fail("NotReady")
	end
	local why = Logic.canEquip(A.list, titleById, d.achievements.claimed, titleId)
	if why then
		return fail(why)
	end
	local ok = Bridge.mutate(player, { "title" }, function(data: any)
		data.title = titleId
		return true
	end)
	if ok ~= true then
		return fail("NotReady")
	end
	publishTitle(player)
	log(player, "TitleEquipped", d.rebirths or 0, { titleId })
	return { ok = true, code = "Ok", data = { title = titleId } }
end

local rarityRank: { [string]: number } = Analytics.RarityRank

local function onProfile(_player: Player, userId: number): any
	local target = if type(userId) == "number" then Players:GetPlayerByUserId(math.floor(userId)) else nil
	if not target then
		return fail("Invalid")
	end
	local d = Bridge.data(target)
	if not d then
		return fail("NotReady")
	end
	local card: any = Logic.card(d, #Config.Creatures, A.profilePets, rarityRank)
	card.title = shownTitle(d)
	card.userId = target.UserId
	card.name = target.DisplayName
	return { ok = true, code = "Ok", data = card }
end

------------------------------------------------------------------------ for other roles
-- A combo of n was reached. Saved only when it beats the player's best. (No combo system on main at pass 9: the
-- combat owner calls this when there is one, and the three Combo achievements start to move.)
function AchievementService.reportCombo(player: Player, n: number)
	if type(n) ~= "number" or n ~= n or n < 1 then
		return
	end
	local d = Bridge.data(player)
	if not d or (d.stats.bestCombo or 0) >= n then
		return
	end
	Bridge.mutate(player, { "stats" }, function(data: any)
		data.stats.bestCombo = math.max(data.stats.bestCombo or 0, math.floor(math.min(n, 999999)))
		return true
	end)
end

function AchievementService.start()
	if started then
		return
	end
	started = true
	Net.onInvoke("ClaimAchievement", onClaim)
	Net.onInvoke("EquipTitle", onEquip)
	Net.onInvoke("GetProfile", onProfile)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			character:WaitForChild("Head", 10)
			drawNameplate(player)
		end)
		task.spawn(function()
			if not Bridge.waitForData(player) or player.Parent == nil then
				return
			end
			publishTitle(player)
			task.wait(8) -- the join moments (welcome back, daily) go first; then anything the save already earned
			while player.Parent ~= nil do
				local ok, err = pcall(check, player)
				if not ok then
					warn("Social: achievement check failed: " .. tostring(err))
				end
				task.wait(POLL_SECONDS)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return AchievementService
