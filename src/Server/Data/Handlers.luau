--!strict
-- Remote handlers for Economy: wires Net remotes to Engine through DataService.act. Thin on purpose;
-- every rule is in Engine. Every handler returns a Types.ActionResult.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local World = require(Contracts:WaitForChild("World"))

local DataService = require(script.Parent.DataService)
local E = DataService.engine

local STAND_RANGE = 14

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
	-- Distance to the box surface, so a big stand model is not judged from its centre.
	local rel = cf:PointToObjectSpace(pos)
	local half = size / 2
	local outside = Vector3.new(math.max(math.abs(rel.X) - half.X, 0), math.max(math.abs(rel.Y) - half.Y, 0), math.max(math.abs(rel.Z) - half.Z, 0))
	return outside.Magnitude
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
				local d = distanceToInstance(stand, root.Position)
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

function Handlers.start()
	Net.onInvoke("BuyUpgrade", function(player: Player, upgradeId: string)
		if not nearStand(player, upgradeId) then
			return { ok = false, code = "Invalid" }
		end
		return DataService.act(player, function(s, ctx)
			return E.buyUpgrade(s, ctx, upgradeId)
		end)
	end)

	Net.onInvoke("UnlockIsland", function(player: Player, islandId: string)
		return DataService.act(player, function(s, ctx)
			return E.unlockIsland(s, ctx, islandId)
		end)
	end)

	Net.onInvoke("BuyEgg", function(player: Player, slot: number)
		local result = DataService.act(player, function(s, ctx)
			return E.buyEgg(s, ctx, slot)
		end)
		if result.ok then
			withTameAnnounce(player, result.data)
		end
		return result
	end)

	Net.onInvoke("ReleaseCreature", function(player: Player, uid: string)
		return DataService.act(player, function(s, ctx)
			return E.release(s, ctx, uid)
		end)
	end)

	Net.onInvoke("ClaimDailyGift", function(player: Player)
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
		return DataService.act(player, function(s, ctx)
			return E.claimIndexReward(s, ctx, islandId)
		end)
	end)

	Net.onInvoke("Rebirth", function(player: Player)
		return DataService.act(player, function(s, ctx)
			return E.rebirth(s, ctx)
		end)
	end)

	Net.onInvoke("RequestSnapshot", function(player: Player)
		local cs = DataService.snapshot(player)
		if not cs then
			return { ok = false, code = "NotReady" }
		end
		return { ok = true, code = "Ok", data = cs }
	end)

	Net.onEvent("SetSetting", function(player: Player, key: string, value: boolean)
		DataService.act(player, function(s)
			E.setSetting(s, key, value)
		end)
	end)
end

return Handlers
