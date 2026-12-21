--!strict
-- Unlock cards for features that open after the flow (daily gift, pods, map, rush, Fusion, weekly, Make Shiny,
-- Make Gold, Rebirth): the unlock beat of brand book section 8. The feature's colour, its 3D icon large, its name,
-- one line, then "Show me" (the HUD pointer lands on the feature's button, which plays its Locks unlock) and
-- "Got it". retention4's unlock moment calls UnlockCards.show(featureId, onClose) and sends UnlockSeen from onClose.
--
-- When a gate raised the unlock, the beat belongs inside the gate moment: it is handed to brief 2's
-- StageBanner.addBeat while a "gate:" item is on screen or waiting, so the player gets ONE card that walks through
-- its beats. Otherwise it is a Paintbox Card through Present.

local UI = script.Parent.Parent:WaitForChild("UI")
local Present = require(UI:WaitForChild("Present"))
local Announce = require(UI:WaitForChild("UnlockAnnounce"))
local FeatureGateClient = require(UI:WaitForChild("FeatureGateClient"))
local RevealCard = require(UI:WaitForChild("RevealCard"))

local Card = require(script.Parent.Card)
local Copy = require(script.Parent.OnboardingCopy)
local HudPointer = require(script.Parent.HudPointer)
local Model = require(script.Parent.OnboardingModel)
local PaintLayout = require(script.Parent.PaintLayout)
local Targets = require(script.Parent.Targets)

local UnlockCards = {}

local POINT_SECONDS = 6 -- how long "Show me" keeps the pointer on the button

-- Whether a feature has a card (the rest unlock with the button burst alone).
-- pass 11: every feature with a FeatureGate reveal has a card (the wordless RevealCard)
function UnlockCards.has(featureId: string): boolean
	return FeatureGateClient.FeatureGate.reveal(featureId) ~= nil or Model.unlockCard(Copy, featureId) ~= nil
end

-- Whether something other than a toast announces this feature: its unlock card, or an onboarding intro card (the
-- waitFeature steps). Locks never toasts such a feature (QA ui7d M2): the card is its one announcement, even when it
-- has to queue behind other cards for longer than a toast would wait.
local introFeatures: { [string]: boolean } = {}
for _, f in Model.waitFeature do
	introFeatures[f] = true
end
function UnlockCards.hasAnnouncer(featureId: string): boolean
	return introFeatures[featureId] == true or UnlockCards.has(featureId)
end

-- "Show me": the pointer lands on the feature's HUD button for a few seconds.
function UnlockCards.point(featureId: string)
	local look = PaintLayout.unlockCards[featureId]
	local hud = look and look.hud
	if not hud then
		return
	end
	HudPointer.show(function(): Targets.Rect?
		return Targets.hud(hud :: string)
	end)
	task.delay(POINT_SECONDS, HudPointer.hide)
end

-- StageBanner (lazily: it lives in UI and must not be required before it is ready).
local function stageBanner(): any
	local mod = UI:FindFirstChild("StageBanner")
	if not mod or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, SB = pcall(require, mod)
	return if ok and type(SB) == "table" then SB else nil
end

-- Did a gate's unlock beat already show this feature? Then nothing announces it again (QA ui7b N5).
function UnlockCards.shownByGate(featureId: string): boolean
	local SB = stageBanner()
	if SB and type(SB.shown) == "function" then
		local ok, res = pcall(SB.shown, featureId)
		return ok and res == true
	end
	return false
end

-- One announcement per unlock for the whole session (QA ui7c M4, ui7d M2): the UI's Announce registry, which every
-- card, gate beat, intro card and unlock toast asks. A gate beat that showed the feature counts too.
function UnlockCards.markAnnounced(featureId: string)
	Announce.strong(featureId, "intro")
end

-- Claim the announcement for a card about to show: true = show it, false = already announced this session.
function UnlockCards.claim(featureId: string, kind: string): boolean
	if UnlockCards.shownByGate(featureId) then
		Announce.strong(featureId, "beat")
		return false
	end
	return Announce.strong(featureId, kind)
end

function UnlockCards.announced(featureId: string): boolean
	return Announce.announced(featureId) or UnlockCards.shownByGate(featureId)
end

-- The feature's player-facing name (its card or beat title), for anyone that announces it.
function UnlockCards.nameOf(featureId: string): string?
	local c = Model.beatCopy(Copy, featureId)
	return if c then c.title else nil
end

local function gateBusy(): boolean
	local cur = Present.current()
	return cur ~= nil and string.sub(cur, 1, 5) == "gate:"
end

-- Queues the card (or the gate beat). Returns false when the feature has no card, or when it was already announced
-- this session (a gate beat, an intro card or a toast said it): call onClose yourself then.
function UnlockCards.show(featureId: string, onClose: (() -> ())?): boolean
	-- pass 11 (Cameron, 21 Dec): one wordless reveal card per unlock: big icon, a short demo, at most four words. It
	-- queues through Present, so it never shows during the tutorial and never stacks.
	local rv = FeatureGateClient.FeatureGate.reveal(featureId)
	if rv ~= nil then
		if not UnlockCards.claim(featureId, "card") then
			return false
		end
		-- a gate card on screen takes it as one more wordless beat instead of a card of its own (no card chains)
		if gateBusy() then
			local mod = UI:FindFirstChild("StageBanner")
			local okSB, SB = pcall(function(): any
				return if mod and mod:IsA("ModuleScript") then require(mod) else nil
			end)
			if okSB and type(SB) == "table" and type((SB :: any).addBeat) == "function" then
				local look = PaintLayout.unlockCards[featureId]
				local added = (SB :: any).addBeat({
					kind = "unlock", featureId = featureId, accent = if look then look.accent else "gold", icon = rv.icon,
					title = rv.words, body = nil, onDone = onClose,
				})
				if added ~= false then
					return true
				end
			end
		end
		return RevealCard.show(featureId, onClose)
	end
	local c = Model.unlockCard(Copy, featureId)
	if not c then
		return false
	end
	if not UnlockCards.claim(featureId, "card") then
		return false
	end
	local look = PaintLayout.unlockCards[featureId] or { accent = "blue", icon = "unlock", hud = nil }
	local canPoint = look.hud ~= nil
	-- inside a gate moment: one more beat in the same card frame
	if gateBusy() then
		local mod = UI:FindFirstChild("StageBanner")
		local ok, StageBanner = pcall(function()
			return if mod and mod:IsA("ModuleScript") then require(mod) else nil
		end)
		if ok and type(StageBanner) == "table" and type((StageBanner :: any).addBeat) == "function" then
			local added = (StageBanner :: any).addBeat({
				kind = "unlock", featureId = featureId, accent = look.accent, icon = look.icon,
				title = c.title, body = c.body, showMe = if canPoint then function()
					UnlockCards.point(featureId)
				end else nil,
				onDone = onClose,
			})
			if added ~= false then
				return true
			end
		end
	end
	Card.show({
		id = "unlock_" .. featureId,
		accent = look.accent,
		icon = look.icon,
		-- pass 11 summary11: a tile on the one unlock summary (the card is the fallback)
		summary = { { key = "feature:" .. featureId, kind = "feature", icon = look.icon, featureId = featureId } },
		title = c.title,
		body = c.body,
		button = if canPoint then Copy.showMe else c.button,
		secondary = if canPoint then c.button else nil,
		autoClose = Model.cardAutoClose,
		confetti = true,
		sound = "goalDone",
		onClose = function(how: Card.How)
			if how == "button" and canPoint then
				UnlockCards.point(featureId)
			end
			if onClose then
				onClose()
			end
		end,
		-- R1 first-session budget: in a first session's first ten minutes the unlock is its toast, not a card
		downgrade = function()
			local okT, Toasts = pcall(require, UI:WaitForChild("Toasts"))
			local okC, UICopy = pcall(require, UI:WaitForChild("Copy"))
			local okL, LockModel = pcall(require, UI:WaitForChild("LockModel"))
			if okT and okC and okL then
				-- the card's title may already say "unlocked" (QA pass 10, v150: "Pods unlocked unlocked")
				(Toasts :: any).showText("Unlocked:" .. featureId, (LockModel :: any).unlockedLine((UICopy :: any).locks.unlocked, c.title), "good", 3)
			end
		end,
	})
	return true
end

return UnlockCards
