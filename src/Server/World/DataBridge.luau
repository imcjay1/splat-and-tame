--!strict
-- The only place the World role talks to DataService. The v2 stage functions (getStageStatus,
-- markStageVisited, setCurrentStage, claimChest, getPetBuffs) are Economy's and may not be merged
-- yet, so every call is guarded: a missing function warns once and the rest of World keeps working.

local DataService = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("DataService"))

local DataBridge = {}

local warned: { [string]: boolean } = {}

local function fn(name: string): any?
	local f = (DataService :: any)[name]
	if type(f) == "function" then
		return f
	end
	if not warned[name] then
		warned[name] = true
		warn("World: DataService." .. name .. " is not there yet (Economy v2); skipping")
	end
	return nil
end

-- READ ONLY. nil until the profile has loaded.
function DataBridge.get(player: Player): any?
	return DataService.get(player)
end

function DataBridge.waitForData(player: Player): any?
	return DataService.waitForData(player)
end

-- Meadow_01 is always open (PlayerData keeps stages.Meadow_01 = true), but guard against old saves.
function DataBridge.isUnlocked(data: any, stageId: string): boolean
	return stageId == "Meadow_01" or (type(data.stages) == "table" and data.stages[stageId] == true)
end

function DataBridge.setCurrentStage(player: Player, stageId: string?)
	local f = fn("setCurrentStage")
	if f then
		local ok, err = pcall(f, player, stageId)
		if not ok then
			warn("World: setCurrentStage failed: " .. tostring(err))
		end
	end
end

-- { firstVisit: boolean, reward: ... }? ; nil when Economy is missing or the call failed.
function DataBridge.markStageVisited(player: Player, stageId: string): { firstVisit: boolean, reward: any? }?
	local f = fn("markStageVisited")
	if not f then
		return nil
	end
	local ok, res = pcall(f, player, stageId)
	if not ok then
		warn("World: markStageVisited failed: " .. tostring(res))
		return nil
	end
	return res
end

-- ActionResult; { ok = false, code = "Busy" } when Economy is missing.
function DataBridge.claimChest(player: Player, stageId: string, bonusKey: string?): any
	local f = fn(if bonusKey then "claimBonusChest" else "claimChest")
	if not f then
		return { ok = false, code = "Busy" }
	end
	local ok, res = pcall(f, player, stageId, bonusKey)
	if not ok then
		warn("World: claimChest failed: " .. tostring(res))
		return { ok = false, code = "Busy" }
	end
	return res
end

function DataBridge.getPetBuffs(player: Player): { [string]: number }
	local f = fn("getPetBuffs")
	if not f then
		return {}
	end
	local ok, res = pcall(f, player)
	if ok and type(res) == "table" then
		return res
	end
	return {}
end

return DataBridge
