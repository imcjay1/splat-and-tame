--!strict
-- Unlock cards for features that open after the flow (daily gift, pods, map, rush, Fusion, weekly, Make Shiny,
-- Make Gold, Rebirth). retention4's unlock moment (FeatureUnlocked) calls UnlockCards.show(featureId, onClose) after
-- its padlock-burst on the button, then sends UnlockSeen from onClose. A spring pop-in card through Notify.popup;
-- tapping anywhere closes it, and it closes by itself after a few seconds so it never holds play up.

local UI = script.Parent.Parent:WaitForChild("UI")
local Notify = require(UI:WaitForChild("Notify"))

local Copy = require(script.Parent.OnboardingCopy)
local Model = require(script.Parent.OnboardingModel)
local TapToClose = require(script.Parent.TapToClose)

local UnlockCards = {}

local ICONS = {
	DailyGift = "daily", EggShop = "pod", TravelMap = "island", RushQuests = "lightning", Fusion = "star",
	WeeklyQuests = "trophy", MakeShiny = "sparkle", MakeGold = "crown", Rebirth = "rebirth",
} :: { [string]: string }

-- Whether a feature has a card (the rest unlock with the button burst alone).
function UnlockCards.has(featureId: string): boolean
	return Model.unlockCard(Copy, featureId) ~= nil
end

-- Queues the card. Returns false when the feature has no card (call onClose yourself then).
function UnlockCards.show(featureId: string, onClose: (() -> ())?): boolean
	local c = Model.unlockCard(Copy, featureId)
	if not c then
		return false
	end
	local id = "unlock_" .. featureId
	Notify.popup({
		id = id,
		priority = Notify.priority.high,
		title = c.title,
		body = c.body,
		icon = ICONS[featureId] or "sparkle",
		accent = "good",
		button = { text = c.button },
		confetti = 28,
		sound = "goalDone",
		autoClose = Model.cardAutoClose,
		onShow = function()
			TapToClose.attach(id)
		end,
		onClose = onClose,
	})
	return true
end

return UnlockCards
