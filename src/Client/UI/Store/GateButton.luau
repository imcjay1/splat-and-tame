--!strict
-- The gate ticket's button: a second choice beside the gate card (UI/PromptUi) when everything about the gate is met but
-- the coins. The coin card stays first, whole and unchanged; this one is smaller, carries its live Robux price, and is
-- gone whenever GateOffer says there is nothing to offer. One at most: it belongs to the one card the dock shows, which
-- is the gate the player stands at. Tap it on a phone, G on a keyboard, D-pad up on a gamepad; Roblox then asks to
-- confirm. Never in the first stages (the wordless tutorial). UI/GateSigns starts it and looks twice a second.

local ContextActionService = game:GetService("ContextActionService")

local UI = script.Parent.Parent
local Audio = require(UI.Audio)
local Blocks7 = require(UI.Blocks7)
local FeatureGateClient = require(UI.FeatureGateClient)
local Motion = require(UI.Motion)
local PromptUi = require(UI.PromptUi)
local Theme7 = require(UI.Theme7)
local GateOffer = require(script.Parent.GateOffer)
local StoreModel = require(script.Parent.StoreModel)
local StoreState = require(script.Parent.StoreState)

local GateButton = {}

local ACTION = "SplatGateTicket"
local ARM_SECONDS = 0.6 -- a tap or key meant for the game buys nothing

type Shown = { stageId: string, key: string, holder: GuiObject, since: number, press: () -> () }
local shown: Shown? = nil
local logged: { [string]: boolean } = {}

local function hide()
	local s = shown
	if s ~= nil then
		shown = nil
		Motion.cancelAll(s.holder)
		s.holder:Destroy()
		ContextActionService:UnbindAction(ACTION)
	end
end

local function press()
	local s = shown
	if s ~= nil and os.clock() - s.since >= ARM_SECONDS then
		s.press()
	end
end

function GateButton.refresh()
	local dock = PromptUi.gateDock()
	local offer = if dock ~= nil and FeatureGateClient.tutorialDone() and not FeatureGateClient.wordless() then GateOffer.get(dock.stageId) else nil
	local text = StoreModel.gateText(offer)
	if dock == nil or offer == nil or text == nil then
		hide()
		return
	end
	local r = StoreModel.gateButton(dock.rect, dock.ctx, Theme7.touchSize(dock.ctx.scale))
	local key = table.concat({ dock.stageId, text, dock.input, r.x, r.y, r.w, r.h }, "|")
	local before = shown
	if before ~= nil and before.key == key and before.holder.Parent ~= nil then
		before.press = offer.press
		return
	end
	local since = if before ~= nil and before.stageId == dock.stageId then before.since else os.clock()
	hide()
	local holder = Blocks7.button(dock.root, { variant = if offer.saved then "primary" else "premium", text = text, robux = not offer.saved, token = "label", form = dock.ctx.form, Name = "GateTicket",
		Size = UDim2.fromOffset(r.w, r.h), Position = UDim2.fromOffset(r.x, r.y), ZIndex = 3, audio = Audio, onClick = press })
	if dock.input ~= "touch" then
		Blocks7.chip(holder, { text = if dock.input == "gamepad" then "^" else "G", form = dock.ctx.form, Position = UDim2.fromOffset(-6, -12), ZIndex = 9, Name = "Key" })
	end
	shown = { stageId = dock.stageId, key = key, holder = holder, since = since, press = offer.press }
	ContextActionService:BindAction(ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			press()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.G, Enum.KeyCode.DPadUp)
	if before == nil then
		Motion.pop(holder, { peak = 1.05 })
	end
	if not logged[dock.stageId] then
		logged[dock.stageId] = true
		StoreState.log("StoreItemSeen", offer.itemId, "gate", 0)
	end
end

function GateButton.init()
	PromptUi.onShowing(function()
		task.defer(GateButton.refresh) -- the card has just come or gone: do not wait for the next look
	end)
	GateOffer.onChanged(GateButton.refresh)
end

return GateButton
