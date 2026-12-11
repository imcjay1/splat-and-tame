--!strict
-- Server enforcement for locked stages and falls. Called by StageZones when a character is inside a
-- stage its owner has not unlocked, or has dropped below the floor. It moves them to a safe spot,
-- escalating (gate edge, then the highest unlocked stage's entry, then Home) if the player keeps
-- ending up in the wrong place, so nobody can be stuck or lost in the void. Roblox runtime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any

local ZoneMap = require(script.Parent.ZoneMap)
local StageZoneLogic = require(script.Parent.StageZoneLogic)
local GateLogic = require(script.Parent.GateLogic)
local DataBridge = require(script.Parent.DataBridge)
local Teleport = require(script.Parent.Teleport)
local WorldLookup = require(script.Parent.WorldLookup)

local GateEnforcer = {}

local strikes = GateLogic.newTracker()
local pending: { [Player]: boolean } = {}
local lastToast: { [Player]: number } = {}
local TOAST_EVERY = 3

function GateEnforcer.isBusy(player: Player): boolean
	return pending[player] == true
end

function GateEnforcer.forget(player: Player)
	strikes[player.UserId] = nil
	pending[player] = nil
	lastToast[player] = nil
end

local function unlockedFn(data: any): (string) -> boolean
	return function(id: string): boolean
		return DataBridge.isUnlocked(data, id)
	end
end

local function highestUnlocked(data: any): string
	for o = #ZoneMap.zones, 1, -1 do
		local z = ZoneMap.byOrder[o]
		if z and DataBridge.isUnlocked(data, z.id) then
			return z.id
		end
	end
	return "Meadow_01"
end

local function goTo(player: Player, tg: StageZoneLogic.Target)
	if tg.kind == "Home" then
		local x, y, z = WorldLookup.homePoint(player)
		Teleport.toPoint(player, x, y, z, nil)
	else
		Teleport.toPoint(player, tg.x, tg.y, tg.z, nil)
	end
end

local function run(player: Player, work: () -> ())
	pending[player] = true
	task.spawn(function()
		local ok, err = pcall(work)
		pending[player] = nil
		if not ok then
			warn("World: enforcement failed for " .. player.Name .. ": " .. tostring(err))
		end
	end)
end

-- `lockedId`: the stage the character is inside. Counts as a soft exploit (logged), not a ban.
function GateEnforcer.pushBack(player: Player, lockedId: string, data: any)
	if pending[player] then
		return
	end
	local count = GateLogic.strike(strikes, player.UserId, os.clock())
	local mode = GateLogic.escalation(count)
	warn(string.format("World: %s (%d) inside locked %s, pushed back (%s, strike %d)", player.Name, player.UserId, lockedId, mode, count))
	local unlocked = unlockedFn(data)
	local tg: StageZoneLogic.Target
	if mode == "Edge" then
		local g = WorldLookup.gatePosition(lockedId)
		tg = StageZoneLogic.pushbackTarget(ZoneMap, lockedId, unlocked, if g then { x = g.X, z = g.Z } else nil)
	elseif mode == "Entry" then
		tg = StageZoneLogic.rescueTarget(ZoneMap, highestUnlocked(data), unlocked)
	else
		local h = StageZoneLogic.hubCentre(ZoneMap)
		tg = { kind = "Home", stageId = nil, x = h.x, y = h.y, z = h.z }
	end
	-- Tell the player why (Copy.toasts.Locked), not every half second.
	local now = os.clock()
	if now - (lastToast[player] or -math.huge) >= TOAST_EVERY then
		lastToast[player] = now
		Net.fire("Notify", player, "Locked", { stageId = lockedId })
	end
	run(player, function()
		goTo(player, tg)
	end)
end

-- The character fell below the floor of `stageId` (or Home). Same escalation so a missing floor
-- cannot loop forever.
function GateEnforcer.rescue(player: Player, stageId: string, data: any)
	if pending[player] then
		return
	end
	local count = GateLogic.strike(strikes, player.UserId, os.clock())
	local mode = GateLogic.escalation(count)
	warn(string.format("World: %s (%d) fell below %s, rescuing (%s, strike %d)", player.Name, player.UserId, stageId, mode, count))
	local unlocked = unlockedFn(data)
	local tg: StageZoneLogic.Target
	if mode == "Home" or stageId == "Home" then
		local h = StageZoneLogic.hubCentre(ZoneMap)
		tg = { kind = "Home", stageId = nil, x = h.x, y = h.y, z = h.z }
	elseif mode == "Edge" then
		tg = StageZoneLogic.rescueTarget(ZoneMap, stageId, unlocked)
	else
		tg = StageZoneLogic.rescueTarget(ZoneMap, highestUnlocked(data), unlocked)
	end
	run(player, function()
		-- Prefer the stage's real Waypoint pad when it exists: it is known-good ground.
		if tg.kind == "Stage" and tg.stageId then
			local wp = WorldLookup.waypoint(tg.stageId)
			if wp then
				Teleport.toStand(player, Vector3.new(wp.Position.X, wp.Position.Y + wp.Size.Y / 2 + Teleport.STAND_HEIGHT, wp.Position.Z), nil)
				return
			end
		end
		goTo(player, tg)
	end)
end

return GateEnforcer
