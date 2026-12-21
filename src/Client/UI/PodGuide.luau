--!strict
-- The first-time pod walk (pass 10). Roblox runtime; the step machine is PodHelp (pure, Lune-tested).
-- The first time a player can afford a pod (or a free starter pod is already hatching in their nest): the gold arrow and
-- path to the Pod Shop (PodShopMarker, Targets key "PodShop"), then the buy button glows (ShopShelf asks wantsGlow),
-- then, while a pod hatches, the arrow to the Paint Nest, then "Ready! Tap to collect". One coach line per step
-- (Onboarding/Coach), a Skip pill beside it, never a card, so it stays inside the first-session pop-up budget.
-- Shown once: hatch.intros.podGuide is saved when it starts (HatchSeen "intro"), finished or skipped.
-- Waits for the onboarding flow and any panel, hatch or centre moment; one 1 s check, no per-frame work.

local Players = game:GetService("Players")

local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local HatchCopy = require(script.Parent.HatchCopy)
local Locks = require(script.Parent.Locks)
local NestModel = require(script.Parent.NestModel)
local PodHelp = require(script.Parent.PodHelp)
local PodShopMarker = require(script.Parent.PodShopMarker)
local Present = require(script.Parent.Present)
local Ui = require(script.Parent.UiKit)

local PodGuide = {}

local P = HatchCopy.pod
local STEP_NUMBER = { shop = 1, buy = 2, nest = 3, collect = 4 } :: { [string]: number }
local step: string? = nil
local startedThisSession = false
local skipGui: ScreenGui? = nil
local skipButton: GuiObject? = nil
local lastOpened = 0

local function onboarding(): any
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("OnboardingState"))
	end)
	return if ok then mod else nil
end

local function coach(): any
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("Coach"))
	end)
	return if ok then mod else nil
end

local function guidePath(): any
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("GuidePath"))
	end)
	return if ok then mod else nil
end

local function panels(): any
	return require(script.Parent.Panels)
end

local function slotsNow(): { NestModel.Slot }
	local st = ClientState.get()
	local cfg = Deps.Config.Retention and Deps.Config.Retention.nest
	if not st or not cfg then
		return {}
	end
	return NestModel.slots(st.nest, cfg, st.highestStage or 1, os.time())
end

local function nestState(): (boolean, boolean) -- (a pod is hatching or ready, one is ready)
	local busy, ready = false, false
	for _, s in slotsNow() do
		if s.status == "growing" or s.status == "ready" then
			busy = true
		end
		if s.status == "ready" then
			ready = true
		end
	end
	return busy, ready
end

local function seenFlag(): boolean
	local st = ClientState.get()
	local h = if st then st.hatch else nil
	return startedThisSession or (type(h) == "table" and type(h.intros) == "table" and h.intros[PodHelp.FLAG] == true)
end

local function event(outcome: string)
	local n = STEP_NUMBER[step or "shop"] or 1
	Deps.Net.send("ClientEvent", "PodGuide", ClientEvents.podGuide(n, outcome))
end

local function showSkip(show: boolean)
	if not show then
		if skipGui then
			skipGui:Destroy()
		end
		skipGui, skipButton = nil, nil
		return
	end
	if skipGui then
		return
	end
	local gui = Ui.make("ScreenGui", { Name = "PodGuideSkip", ResetOnSpawn = false, IgnoreGuiInset = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, DisplayOrder = 19, ZIndexBehavior = Enum.ZIndexBehavior.Sibling },
		Players.LocalPlayer:WaitForChild("PlayerGui")) :: ScreenGui
	local _, button = Blocks7.button(gui, { variant = "quiet", text = P.guideSkip, token = "label", form = "phone", Size = UDim2.fromOffset(92, 44),
		Position = UDim2.fromOffset(12, 80), ZIndex = 5, Name = "Skip", onClick = function()
			PodGuide.finish("skipped")
		end })
	skipGui, skipButton = gui, button
end

-- Keeps the Skip pill just above the coach line's right end (screen pixels, read from the coach).
local function placeSkip()
	local c = coach()
	local btn = skipButton
	local rect = if c then c.rect() else nil
	if btn and rect then
		btn.AnchorPoint = Vector2.new(1, 1)
		btn.Position = UDim2.fromOffset(rect.x + rect.w, rect.y - 8)
	end
end

local function clearArrows()
	local gp = guidePath()
	if gp then
		pcall(function()
			gp.clear()
		end)
	end
end

local function pointAt(target: Instance?)
	local gp = guidePath()
	if gp and target then
		gp.point(target, { hideWithin = 14, kind = "podGuide" })
	end
end

local function enter(nextStep: string)
	step = nextStep
	local c = coach()
	local line = if nextStep == "shop" then P.guideShop elseif nextStep == "buy" then P.guideBuy
		elseif nextStep == "nest" then P.guideNest else P.guideCollect
	if c then
		c.set(line, if nextStep == "collect" then "egg" else "star")
	end
	clearArrows()
	if nextStep == "shop" then
		pointAt(PodShopMarker.target())
	elseif nextStep == "nest" or nextStep == "collect" then
		local ok, Targets = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("Targets"))
		end)
		if ok then
			pointAt((Targets :: any).world("PaintNest"))
		end
	end
	showSkip(true)
	event("step")
end

-- Ends the walk: "done" or "skipped". The flag was saved when it started, so it never shows again.
function PodGuide.finish(outcome: string)
	if step == nil then
		return
	end
	event(outcome)
	step = nil
	clearArrows()
	showSkip(false)
	local c = coach()
	if c then
		c.set(nil)
		if outcome == "done" then
			task.defer(function()
				c.set(P.guideDone, "star")
				task.delay(4, function()
					if step == nil then
						c.set(nil)
					end
				end)
			end)
		end
	end
end

-- ShopShelf asks this for each pod's buy button: glow the best one (else the first) while the walk is on the buy step.
function PodGuide.wantsGlow(best: boolean): boolean
	return step == "buy" and best
end

function PodGuide.active(): boolean
	return step ~= nil
end

local function tick()
	local P_ = panels()
	local current = step
	if current == nil then
		local ob = onboarding()
		local busy = (ob ~= nil and ob.isActive()) or Present.isBusy() or P_.isOpen()
		local st = ClientState.get()
		if not st or ((st.stats and st.stats.tames) or 0) < 1 then
			return
		end
		local slots = P_.eggShopSlots()
		local cheapest = math.huge
		for _, s in slots do
			if type(s) == "table" and type(s.price) == "number" and (s.stock or 1) > 0 then
				cheapest = math.min(cheapest, s.price)
			end
		end
		local nestBusy = nestState()
		if PodHelp.shouldStart(seenFlag(), not Locks.isLocked("eggs"), ClientState.coinsNow() >= cheapest, nestBusy, busy) then
			startedThisSession = true
			Deps.Net.send("HatchSeen", "intro", PodHelp.FLAG)
			event("shown")
			enter("shop")
			lastOpened = (st.hatch and st.hatch.opened) or 0
		end
		return
	end
	-- a running walk: follow the player's progress
	local st = ClientState.get()
	local opened = (st and st.hatch and st.hatch.opened) or 0
	local nestBusy, ready = nestState()
	local nextStep: string? = nil
	if current == "shop" and P_.current() == "eggs" then
		nextStep = PodHelp.advance(current, "shopOpened", nestBusy)
	elseif current == "buy" and opened > lastOpened then
		nextStep = PodHelp.advance(current, "bought", nestBusy)
	elseif current == "nest" and ready then
		nextStep = PodHelp.advance(current, "ready", nestBusy)
	elseif current == "collect" and not ready then
		nextStep = PodHelp.advance(current, "collected", nestBusy)
	end
	lastOpened = opened
	if nextStep == "done" then
		PodGuide.finish("done")
	elseif nextStep then
		enter(nextStep)
	else
		placeSkip()
	end
end

function PodGuide.start()
	task.spawn(function()
		ClientState.waitForReady()
		task.wait(20) -- let the first minutes breathe
		while true do
			pcall(tick)
			task.wait(1)
		end
	end)
end

return PodGuide
