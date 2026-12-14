--!strict
-- The three stage remotes the UI calls (UnlockStage, TravelToStage) wrapped with their toasts and celebration, so the
-- gate sign, the travel map and the HUD strip all behave the same. Roblox runtime.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local StageActions = {}

local Net = Deps.Net
local Config = Deps.Config
local busy: { [string]: boolean } = {}

-- "10 tames, Range level 4": the missing requirements of a Locked reply, in words.
function StageActions.needsText(missing: { any }): string
	local parts: { string } = {}
	for _, r in missing do
		if r.kind == "Tames" then
			table.insert(parts, Copy.render(Copy.stage.needTames, { n = r.count }))
		elseif r.kind == "IndexSpecies" then
			local isl = Config.IslandById[r.islandId or ""]
			table.insert(parts, Copy.render(Copy.stage.needIndex, { n = r.count, island = if isl then isl.displayName else "" }))
		elseif r.kind == "Rebirths" then
			table.insert(parts, Copy.render(Copy.stage.needRebirths, { n = r.count }))
		elseif r.kind == "Upgrade" then
			local u = Config.UpgradeById[r.upgradeId or ""]
			table.insert(parts, Copy.render(Copy.stage.needUpgrade, { upgrade = if u then u.displayName else "", n = r.level }))
		elseif r.kind == "Coins" then
			table.insert(parts, Copy.render(Copy.toast("GateNeedCoins").text, { cost = Format.coins(r.amount or 0) }))
		end
	end
	return table.concat(parts, Copy.stage.needJoin)
end

local function fraction(): Vector2
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = if pg then pg:FindFirstChild("SplatUI") else nil
	local a = if g and g:IsA("ScreenGui") then g.AbsoluteSize else Vector2.new(800, 600)
	return Vector2.new(a.X * 0.5, a.Y * 0.45)
end

-- Barrier splat-burst is World's; this is the screen side: flash, confetti in the island colours, sound and a toast.
local function celebrate(stage: any)
	local isl = Config.IslandById[stage.island]
	local p = if isl then isl.palette else { Theme.colours.button }
	Audio.play("gateFanfare", 0.9) -- the same key FeedbackFx plays from the barrier hook; its cap of one keeps them from doubling
	Motion.flash(Theme.grad.gold.top, 0.25, 0.35)
	Motion.confetti(fraction(), 36, { p[1] or 0xFFC93C, p[2] or 0xFFFFFF, Theme.grad.gold.top, 0xFFFFFF })
end

-- Toasts and celebrates an UnlockStage reply (World's gate prompt sends the call; UI reacts through Gates.onUnlockResult).
-- Returns true when the gate opened.
function StageActions.unlockResult(stageId: string, res: any): boolean
	local stage = Deps.stages.byId[stageId]
	if not stage or type(res) ~= "table" then
		return false
	end
	if res.ok then
		-- pass 7: the gate moment says it (one card with its beats); the fanfare stays, the toast and flash go
		Audio.play("gateFanfare", 0.9)
		local ok, StageBanner = pcall(require, script.Parent.StageBanner)
		if ok and type(StageBanner) == "table" and (StageBanner :: any).gateOpened then
			(StageBanner :: any).gateOpened(stageId)
		else
			celebrate(stage)
		end
		return true
	end
	if res.code == "Locked" and type(res.data) == "table" and type((res.data :: any).missing) == "table" then
		local text = StageActions.needsText((res.data :: any).missing)
		if text ~= "" then
			Toasts.show("GateNeeds", { needs = text })
			return false
		end
	end
	local key = (Copy.gateCodeToKey :: any)[res.code] or "Busy"
	local params: { [string]: any }? = nil
	if res.code == "NotEnoughCoins" then
		params = { cost = StageActions.coinCost(stage) }
	end
	Toasts.show(key, params)
	return false
end

-- Returns true when the gate opened. Used by the Unlock panel; the world prompt goes through unlockResult.
function StageActions.unlock(stageId: string): boolean
	if busy["unlock"] then
		return false
	end
	busy["unlock"] = true
	local res = Net.invoke("UnlockStage", stageId)
	busy["unlock"] = nil
	return StageActions.unlockResult(stageId, res)
end

function StageActions.coinCost(stage: any): number
	return Deps.StageModel.coinCost(stage)
end

-- stageId may be "Home". Returns true when the teleport was accepted.
function StageActions.travel(stageId: string): boolean
	if busy["travel"] then
		return false
	end
	busy["travel"] = true
	local res = Net.invoke("TravelToStage", stageId)
	task.delay(0.6, function()
		busy["travel"] = nil
	end)
	if res.ok then
		Audio.play("uiOpen", 0.6)
		return true
	end
	Toasts.show((Copy.travelCodeToKey :: any)[res.code] or "TravelBusy")
	return false
end

-- Continue: one tap to the highest stage reached. Reports false (with a toast) when the server refuses.
function StageActions.continue(): boolean
	local state = ClientState.get()
	if not state then
		return false
	end
	local target = Deps.StageModel.continueTarget(state, Deps.stages)
	if not target then
		return false
	end
	return StageActions.travel(target.id)
end

return StageActions
