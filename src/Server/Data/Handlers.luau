--!strict
-- Remote handlers for Economy: wires Net remotes to Engine through DataService.act. Thin on purpose;
-- every rule is in Engine. Every handler returns a Types.ActionResult.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local World = require(Contracts:WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config"))
local Gates = require(Shared:WaitForChild("Logic"):WaitForChild("Gates"))
local HomeStart = require(Shared:WaitForChild("Logic"):WaitForChild("HomeStart"))
local FeatureGate = require(Shared:WaitForChild("Logic"):WaitForChild("FeatureGate"))
local IslandPortal = require(Shared:WaitForChild("Logic"):WaitForChild("IslandPortal"))

local DataService = require(script.Parent.DataService)
local E = DataService.engine

local STAND_RANGE = World.StandBuyRadius + World.WalkUpServerSlack -- QA3: the WalkUp panel stays open to R + 6

local Handlers = {}

local warnedNoStands: { [string]: boolean } = {}

local function distanceToInstance(inst: Instance, pos: Vector3): number?
	local cf: CFrame, size: Vector3
	if inst:IsA("Model") then
		cf, size = inst:GetBoundingBox()
	elseif inst:IsA("BasePart") then
		cf, size = inst.CFrame, inst.Size
	else
		return nil
	end
	-- Distance to the box surface, so a big stand model is not judged from its centre (rule in Logic/Gates).
	local rel = cf:PointToObjectSpace(pos)
	local half = size / 2
	return Gates.distanceToBox({ x = rel.X, y = rel.Y, z = rel.Z }, { x = half.X, y = half.Y, z = half.Z })
end

local function rootPosition(player: Player): Vector3?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- True if the player is within `radius` studs of the tagged instance for that stage (StageGate or EggAltar,
-- attribute StageId). With NO such instance in the world at all (grey-box map, BuildStages not run yet) the
-- check is skipped with one warning per stage, like the upgrade stands; a stage that has instances but none
-- in range fails closed.
-- Studs from the player to their own plot's spawn pad (nil without a plot or character).
local function homeDistance(player: Player): number?
	local pos = rootPosition(player)
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = workspace:FindFirstChild(World.Folders.Plots)
	local plot = if type(idx) == "number" and plots then plots:FindFirstChild("Plot" .. idx) else nil
	local spawn = plot and plot:FindFirstChild(World.PlotParts.SpawnLocation, true)
	if pos == nil or not spawn or not spawn:IsA("BasePart") then
		return nil
	end
	local d = pos - spawn.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

local warnedNoTagged: { [string]: boolean } = {}
-- Pass 11 island11: an island's stage 1 opens from its island portal (the summit portal of the island before: tag
-- IslandPortal, attribute To) or from the hub's arch to that island (IslandGate, IslandId), so a player who finished an
-- island can buy the next one where they stand (its own gate is out of reach on the next island). Logic/IslandPortal.
local function nearIslandPortal(player: Player, stageId: string): boolean
	if not IslandPortal.isIslandGate(stageId) then
		return false
	end
	local pos = rootPosition(player)
	if pos == nil then
		return false
	end
	for _, inst in CollectionService:GetTagged(World.Tags.IslandPortal) do
		local to = inst:GetAttribute("To")
		if type(to) == "string" and IslandPortal.covers({ to = to }, stageId, distanceToInstance(inst, pos)) then
			return true
		end
	end
	for _, inst in CollectionService:GetTagged(World.Tags.IslandGate) do
		local isl = inst:GetAttribute("IslandId")
		if type(isl) == "string" and IslandPortal.covers({ islandId = isl }, stageId, distanceToInstance(inst, pos)) then
			return true
		end
	end
	return false
end

local function nearStageTagged(player: Player, tag: string, stageId: string, radius: number): boolean
	local pos = rootPosition(player)
	local any = false
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:GetAttribute(World.StageAttributes.StageId) == stageId then
			any = true
			if pos ~= nil and Gates.withinRange(distanceToInstance(inst, pos), radius) then
				return true
			end
		end
	end
	if not any then
		local key = tag .. ":" .. stageId
		if not warnedNoTagged[key] then
			warnedNoTagged[key] = true
			warn("Economy: no " .. tag .. " tagged for " .. stageId .. ", skipping the distance check")
		end
		return true
	end
	return false
end

-- Distance to the stand's own nearest part (box surface), not its whole model bounding box, so stray
-- decoration inside the model cannot stretch the reach.
local function distanceToOwnPart(inst: Instance, pos: Vector3): number?
	local best: number? = nil
	local function consider(part: BasePart)
		local rel = part.CFrame:PointToObjectSpace(pos)
		local half = part.Size / 2
		local d = Gates.distanceToBox({ x = rel.X, y = rel.Y, z = rel.Z }, { x = half.X, y = half.Y, z = half.Z })
		if best == nil or d < best then
			best = d
		end
	end
	if inst:IsA("BasePart") then
		consider(inst)
	else
		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "InteractAnchor" and d.Name ~= "StandAnchor" then
				consider(d)
			end
		end
	end
	return best
end

-- True if the player is within radius of any EggStand. Skipped (one warning) when none is tagged at all.
-- Any stand, not the bought slot's own: the hub has one pedestal per slot (up to 36 studs apart) and the Eggs
-- panel a pedestal opens lists and sells every slot, so a slot match refused three of the four buttons.
local warnedNoEggStand = false
local function nearEggStand(player: Player, _slot: number): boolean
	local pos = rootPosition(player)
	local any = false
	for _, inst in CollectionService:GetTagged(World.Tags.EggStand) do
		any = true
		if pos ~= nil then
			local d = distanceToOwnPart(inst, pos)
			if d ~= nil and d <= World.EggStandBuyRadius + World.WalkUpServerSlack then
				return true
			end
		end
	end
	if not any then
		if not warnedNoEggStand then
			warnedNoEggStand = true
			warn("Economy: no EggStand tagged, skipping the BuyEgg distance check")
		end
		return true
	end
	return false
end

-- True if the player may use the stand for upgradeId. Any plot's stand counts. With no stand for
-- that upgrade in the world at all, the check is skipped (grey-box maps) with a single warning.
local function nearStand(player: Player, upgradeId: string): boolean
	local any = false
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	for _, stand in CollectionService:GetTagged(World.Tags.UpgradeStand) do
		if stand:GetAttribute("UpgradeId") == upgradeId then
			any = true
			if root and root:IsA("BasePart") then
				local d = distanceToOwnPart(stand, root.Position)
				if d ~= nil and d <= STAND_RANGE then
					return true
				end
			end
		end
	end
	if not any then
		if not warnedNoStands[upgradeId] then
			warnedNoStands[upgradeId] = true
			warn("Economy: no UpgradeStand tagged for " .. upgradeId .. ", skipping the distance check")
		end
		return true
	end
	return false
end

local function withTameAnnounce(player: Player, tame: { [string]: any })
	DataService.announceTame(player, tame)
end

-- spawn11: what the client hides (FeatureGate) the server refuses too. nil = open; else the refusal to answer with.
local function gate(player: Player, featureId: string): { [string]: any }?
	local data = DataService.get(player)
	if data == nil then
		return { ok = false, code = "NotReady" }
	end
	if not FeatureGate.isUnlocked(data, featureId) then
		return { ok = false, code = "Locked", data = { featureId = featureId } }
	end
	return nil
end

function Handlers.start()
	Net.onInvoke("BuyUpgrade", function(player: Player, upgradeId: string, count: number?)
		if count ~= nil and (count < 0 or count > 1000) then
			return { ok = false, code = "Invalid" }
		end
		if not nearStand(player, upgradeId) then
			return { ok = false, code = "Invalid" }
		end
		local res = DataService.act(player, function(s, ctx)
			return E.buyUpgrade(s, ctx, upgradeId, count)
		end)
		if type(res) == "table" and res.ok and type(res.data) == "table" then
			-- other players' clients draw this player's stand boards from this attribute (World.PlayerAttributes.UpgradeLevelPrefix)
			player:SetAttribute(World.PlayerAttributes.UpgradeLevelPrefix .. upgradeId, (res.data :: any).newLevel)
		end
		return res
	end)

	-- Retired: islands open through UnlockStage on their stage 1. Answers Invalid so an old client sees a clear no.
	Net.onInvoke("UnlockIsland", function(player: Player, islandId: string)
		return { ok = false, code = "Invalid" }
	end)

	Net.onInvoke("UnlockStage", function(player: Player, stageId: string)
		local data = DataService.get(player)
		if data == nil then
			return { ok = false, code = "NotReady" }
		end
		if Config.StageById[stageId] == nil or data.stages[stageId] == true then
			return { ok = false, code = "Invalid" }
		end
		-- pass 11 QA2: the tutorial gate opens from beside the player's own spawn pad (HomeStart), so the wordless
		-- tutorial never sends a new player ~200 studs to Clover Steps; every other gate still needs the player there
		local fromHome = HomeStart.gateFromHome((Config.FirstSession :: any).home, Config.StageById[stageId].order,
			FeatureGate.tutorialDone(data), homeDistance(player))
		if not fromHome and not nearIslandPortal(player, stageId)
			and not nearStageTagged(player, World.Tags.StageGate, stageId, Config.Economy.stage.gateRadius) then
			return { ok = false, code = "TooFar" }
		end
		return DataService.unlockStage(player, stageId)
	end)

	Net.onInvoke("BuyStageEgg", function(player: Player, stageId: string)
		local shut = gate(player, "EggShop")
		if shut then
			return shut
		end
		local data = DataService.get(player)
		if data == nil then
			return { ok = false, code = "NotReady" }
		end
		local stage = Config.StageById[stageId]
		if stage == nil or stage.eggId == nil then
			return { ok = false, code = "Invalid" }
		end
		if data.stages[stageId] ~= true then
			return { ok = false, code = "Locked" }
		end
		if not nearStageTagged(player, World.Tags.EggAltar, stageId, Config.Eggs.StageShop.altarRadius + World.WalkUpServerSlack) then
			return { ok = false, code = "TooFar" }
		end
		local result = DataService.buyStageEgg(player, stageId)
		if result.ok then
			withTameAnnounce(player, result.data)
		end
		return result
	end)

	-- 16 Dec: Open 3 / Open Max / Auto at an altar. Same checks as BuyStageEgg; every tame is announced (the
	-- server-wide feed line for Legendary and better comes from withTameAnnounce).
	Net.onInvoke("BuyStageEggs", function(player: Player, stageId: string, count: number)
		local shut = gate(player, "EggShop")
		if shut then
			return shut
		end
		local data = DataService.get(player)
		if data == nil then
			return { ok = false, code = "NotReady" }
		end
		local stage = Config.StageById[stageId]
		if stage == nil or stage.eggId == nil then
			return { ok = false, code = "Invalid" }
		end
		if data.stages[stageId] ~= true then
			return { ok = false, code = "Locked" }
		end
		if not nearStageTagged(player, World.Tags.EggAltar, stageId, Config.Eggs.StageShop.altarRadius + World.WalkUpServerSlack) then
			return { ok = false, code = "TooFar" }
		end
		local result = DataService.buyStageEggs(player, stageId, count)
		if result.ok then
			for _, tame in result.data.tames do
				withTameAnnounce(player, tame)
			end
		end
		return result
	end)

	Net.onInvoke("BuyEgg", function(player: Player, slot: number)
		local shut = gate(player, "EggShop")
		if shut then
			return shut
		end
		if not nearEggStand(player, slot) then
			return { ok = false, code = "TooFar" }
		end
		local result = DataService.act(player, function(s, ctx)
			return E.buyEgg(s, ctx, slot)
		end)
		if result.ok then
			withTameAnnounce(player, result.data)
		end
		return result
	end)

	-- Pass 9: several pods of one kind in one call (Open 3, Open all). Same stand check as BuyEgg; every tame is
	-- announced like a single buy.
	Net.onInvoke("BuyEggs", function(player: Player, slot: number, count: number)
		local shut = gate(player, "EggShop")
		if shut then
			return shut
		end
		if not nearEggStand(player, slot) then
			return { ok = false, code = "TooFar" }
		end
		local result = DataService.act(player, function(s, ctx)
			return E.buyEggs(s, ctx, slot, count)
		end)
		if result.ok then
			for _, tame in result.data.tames do
				withTameAnnounce(player, tame)
			end
		end
		return result
	end)

	Net.onInvoke("ReleaseCreature", function(player: Player, uid: string)
		return DataService.act(player, function(s, ctx)
			return E.release(s, ctx, uid)
		end)
	end)

	Net.onInvoke("ClaimDailyGift", function(player: Player)
		local shut = gate(player, "DailyGift")
		if shut then
			return shut
		end
		local result = DataService.act(player, function(s, ctx)
			return E.claimDaily(s, ctx)
		end)
		if result.ok and result.data.reward.tame then
			-- An egg reward is a real tame: give the client its cinematic like any other.
			Net.fire("TameResult", player, result.data.reward.tame)
			withTameAnnounce(player, result.data.reward.tame)
		end
		return result
	end)

	Net.onInvoke("ClaimOfflineEarnings", function(player: Player)
		return DataService.act(player, function(s, ctx)
			return E.claimOffline(s, ctx)
		end)
	end)

	Net.onInvoke("ClaimIndexReward", function(player: Player, islandId: string)
		local shut = gate(player, "Index")
		if shut then
			return shut
		end
		return DataService.act(player, function(s, ctx)
			return E.claimIndexReward(s, ctx, islandId)
		end)
	end)

	Net.onInvoke("Rebirth", function(player: Player, perkId: string?)
		local shut = gate(player, "Rebirth")
		if shut then
			return shut
		end
		return DataService.act(player, function(s, ctx)
			return E.rebirth(s, ctx, perkId)
		end)
	end)

	Net.onInvoke("ClaimQuest", function(player: Player, questId: string)
		local shut = gate(player, "Quests")
		if shut then
			return shut
		end
		return DataService.claimQuest(player, questId)
	end)

	Net.onInvoke("RequestSnapshot", function(player: Player)
		local cs = DataService.snapshot(player)
		if not cs then
			return { ok = false, code = "NotReady" }
		end
		return { ok = true, code = "Ok", data = cs }
	end)

	-- Pass 9 egg hatch: a NEW pet looked at, or a one-time intro shown (saved so they stay seen).
	Net.onEvent("HatchSeen", function(player: Player, kind: string, id: string)
		DataService.act(player, function(s)
			return E.hatchSeen(s, kind, id)
		end)
	end)

	-- Pass 9 Paint Nest (R9): buy a pod and nest it; collect it once its time is up. Same stand check as BuyEgg for
	-- the nesting buy; collecting happens at the nest (anywhere: the timer is the only gate, nothing can skip it).
	Net.onInvoke("NestPod", function(player: Player, slot: number, tierId: string)
		local shut = gate(player, "EggShop")
		if shut then
			return shut
		end
		if not nearEggStand(player, slot) then
			return { ok = false, code = "TooFar" }
		end
		return DataService.act(player, function(s, ctx)
			return E.nestPod(s, ctx, slot, tierId)
		end)
	end)

	Net.onInvoke("CollectNest", function(player: Player, nestSlot: number)
		local result = DataService.act(player, function(s, ctx)
			return E.collectNest(s, ctx, nestSlot)
		end)
		if result.ok then
			withTameAnnounce(player, result.data)
		end
		return result
	end)

	Net.onEvent("SetSetting", function(player: Player, key: string, value: boolean)
		DataService.act(player, function(s)
			E.setSetting(s, key, value)
		end)
	end)

	Net.onEvent("SetVolume", function(player: Player, key: string, value: number)
		DataService.act(player, function(s)
			E.setVolume(s, key, value)
		end)
	end)
end

return Handlers
